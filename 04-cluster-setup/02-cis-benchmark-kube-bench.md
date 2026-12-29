# CIS benchmark with kube-bench

When it shows up: "run kube-bench and fix the reported FAIL for the
apiserver/kubelet/etcd", "ensure check 1.2.x passes". Docs: kube-bench
is an Aqua tool; the output itself contains the remediation text,
which is what you follow.

kube-bench audits the cluster against the CIS Kubernetes Benchmark:
flag-by-flag checks on apiserver, controller-manager, scheduler, etcd
(targets `master`), kubelet and proxy (targets `node`).

## Run it

```bash
kube-bench run --targets master           # on the control plane node
kube-bench run --targets node             # on a worker
kube-bench run --targets master --check 1.2.20   # one specific check
# if not installed as a binary, the docs job manifest:
kubectl apply -f https://raw.githubusercontent.com/aquasecurity/kube-bench/main/job.yaml
kubectl logs job/kube-bench
```

Output per check: `[PASS]/[FAIL]/[WARN] <id> <title>`, and below, a
`== Remediations ==` section with the exact edit to make. Workflow:
grep the FAIL id, read its remediation, apply it, re-run the single
check.

## The fixes that actually come up

Apiserver (`/etc/kubernetes/manifests/kube-apiserver.yaml`):
- `--authorization-mode=Node,RBAC` (not AlwaysAllow)
- `--anonymous-auth=false`
- `--profiling=false`
- `--enable-admission-plugins` includes NodeRestriction
- audit flags set (see
  [../03-monitoring-logging-runtime-security/04-audit-logging.md](../03-monitoring-logging-runtime-security/04-audit-logging.md))

Etcd (same dir, etcd.yaml): `--client-cert-auth=true`,
`--peer-client-cert-auth=true`, no `--auto-tls`.

Kubelet (`/var/lib/kubelet/config.yaml`): anonymous auth false,
authorization mode Webhook, readOnlyPort 0,
`--protect-kernel-defaults=true` when asked (see
[../05-cluster-hardening/03-restrict-api-access.md](../05-cluster-hardening/03-restrict-api-access.md)).
Then `systemctl restart kubelet`.

Controller-manager / scheduler: `--profiling=false`,
controller-manager `--use-service-account-credentials=true`.

File permission checks: remediation names the exact chmod/chown,
e.g. `chmod 600 /etc/kubernetes/manifests/kube-apiserver.yaml`,
`chown root:root ...`; for etcd data dir
`chown etcd:etcd /var/lib/etcd` (user may not exist on kubeadm; the
remediation text governs).

## Traps

- Static pod manifest edits restart that component; wait for it to
  come back before re-running kube-bench or the check fails for a
  different reason (component down).
- Fix ONLY the checks the task names; other WARNs/FAILs are
  deliberately out of scope and some "fixes" break the exam cluster.
- kubelet checks: the config FILE is what kube-bench inspects, but a
  conflicting flag in the systemd drop-in wins at runtime; fix both.
