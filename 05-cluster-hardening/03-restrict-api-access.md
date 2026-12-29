# Restrict access to the Kubernetes API (apiserver + kubelet)

When it shows up: "disable anonymous access to the apiserver",
"harden the kubelet", "ensure NodeRestriction is enabled and prove
what it blocks". Docs: search "kube-apiserver" (flag reference),
"kubelet configuration" and "NodeRestriction" on kubernetes.io.

A request passes authentication -> authorization -> admission. Each
hardening flag below closes one of those doors.

## Apiserver flags (/etc/kubernetes/manifests/kube-apiserver.yaml)

```
--anonymous-auth=false                 # DEFAULT true (anonymous = system:anonymous,
                                       # group system:unauthenticated; RBAC-limited but on)
--authorization-mode=Node,RBAC         # NEVER AlwaysAllow
--enable-admission-plugins=NodeRestriction
--profiling=false                      # CIS extra
# legacy things that must NOT be present:
--token-auth-file=...                  # static tokens, remove if found
--insecure-port=8080                   # removed from k8s itself, flags linger in old manifests
```

Test anonymous before/after:

```bash
curl -ks https://<apiserver>:6443/version
# anonymous on: 200 JSON (version is RBAC-open) / 403 for other paths
# anonymous off: 401 Unauthorized
```

NEVER expose the apiserver with a LoadBalancer/NodePort service or
`kubectl proxy --address=0.0.0.0 --accept-hosts=.*`; a task may plant
exactly that for you to find and delete.

## NodeRestriction (what it actually does)

With `--enable-admission-plugins=NodeRestriction`, a kubelet
credential (group `system:nodes`) can only modify ITS OWN Node object
and pods bound to it, and cannot set labels in the
`node-restriction.kubernetes.io/` namespace on other nodes. Prove it
from a node:

```bash
export KUBECONFIG=/etc/kubernetes/kubelet.conf
kubectl label node other-node a=b        # Forbidden
kubectl label node $(hostname) node-restriction.kubernetes.io/x=y   # Forbidden
kubectl label node $(hostname) foo=bar   # allowed
```

## Kubelet hardening (/var/lib/kubelet/config.yaml)

```yaml
authentication:
  anonymous:
    enabled: false          # DEFAULT in kubeadm: false. Flag if true.
  webhook:
    enabled: true           # authenticate clients via the apiserver
authorization:
  mode: Webhook             # NEVER AlwaysAllow
readOnlyPort: 0             # 10255, unauthenticated; 0 = disabled
```

Apply: `systemctl restart kubelet`. Test from the node:

```bash
curl -sk https://localhost:10250/pods     # want 401/403, not a pod dump
curl -s  http://localhost:10255/pods      # want connection refused
```

Kubelet serves on 10250 (authenticated API used by the apiserver) and
historically 10255 (read-only, no auth): the second one is the
finding.

## Traps

- Kubelet config can come from the FILE or from flags in
  `/etc/systemd/system/kubelet.service.d/10-kubeadm.conf`; flags win.
  Check both when a setting "does not apply", then
  `systemctl daemon-reload && systemctl restart kubelet`.
- After apiserver manifest edits, wait for the static pod to come
  back (`crictl ps -a | grep apiserver`); a typo = crashloop, read
  `crictl logs`.
- `--anonymous-auth=false` breaks unauthenticated healthz probes some
  setups use; on the exam, do what the task says regardless.
