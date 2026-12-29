# Scenario 03: anyone can talk to this apiserver without credentials

**Domain:** cluster-hardening | **Difficulty:** Medium | **Time:** ~10 min
**Node access:** edits the apiserver static pod manifest on the controlplane node.

## Setup

```bash
bash lab.sh setup
```

Wait for: `✅ Environment ready. Start your timer!`
(Setup restarts the apiserver; it can take a minute or two.)

## Task

An audit of this cluster's apiserver found two problems in
`/etc/kubernetes/manifests/kube-apiserver.yaml`:

1. Anonymous authentication is explicitly enabled. Disable it: the
   manifest must contain `--anonymous-auth=false`.
2. The `NodeRestriction` admission plugin is not enabled. Enable it
   via `--enable-admission-plugins`.

Wait for the apiserver to come back after your edits and confirm an
unauthenticated request is rejected:

```bash
curl -ks -o /dev/null -w '%{http_code}\n' https://localhost:6443/livez
```

must print `401`.

Constraints: fix the flags in place; do not replace the manifest with
a backup or re-init the cluster.

## Acceptance criteria

- [ ] Manifest contains `--anonymous-auth=false`
- [ ] `--enable-admission-plugins` includes `NodeRestriction`
- [ ] Anonymous `curl https://localhost:6443/livez` returns 401
- [ ] Apiserver is healthy and the node is Ready

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/reference/command-line-tools-reference/kube-apiserver/ (Ctrl+F "anonymous-auth")
- https://kubernetes.io/docs/reference/access-authn-authz/admission-controllers/ (Ctrl+F "NodeRestriction")

## Hints

<details><summary>Hint 1: where to look</summary>
Static pod manifests live in <code>/etc/kubernetes/manifests/</code>.
Editing the file makes kubelet restart the apiserver automatically;
watch it with <code>crictl ps -a | grep apiserver</code> while it
cycles.
</details>

<details><summary>Hint 2: the mechanism</summary>
Both settings are command flags in the container's
<code>command:</code> list. If the apiserver does not come back,
check for a typo with <code>crictl logs</code> on the exited
container, or look in
<code>/var/log/pods/kube-system_kube-apiserver-*/</code>.
</details>
