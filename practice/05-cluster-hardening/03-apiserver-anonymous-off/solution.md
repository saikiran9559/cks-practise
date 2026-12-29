# Scenario 03 walkthrough: anyone can talk to this apiserver without credentials

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

Every API request passes authentication, then authorization, then
admission. `--anonymous-auth=true` means a request with no credential
is not rejected at the first gate; it becomes user
`system:anonymous` in group `system:unauthenticated`, and RBAC decides
what it may do (health endpoints are open to it by default). Setting
the flag to `false` slams the first gate: no credential = 401, RBAC
never even runs. NodeRestriction lives at the third gate: it is an
admission plugin that limits kubelet credentials to modifying only
their own Node and Pod objects. Both are flags on the apiserver
container, and the apiserver is a STATIC POD: the kubelet watches
`/etc/kubernetes/manifests/` and restarts the pod whenever the file
changes, which means every edit costs ~30-60 seconds of API downtime
and a typo costs a crashlooping control plane.

## Step 1: confirm the exposure

```bash
curl -ks -o /dev/null -w '%{http_code}\n' https://localhost:6443/livez
sudo grep -nE 'anonymous|enable-admission' /etc/kubernetes/manifests/kube-apiserver.yaml
```

Expected: the curl prints `200` with no credentials attached, and the
grep shows `--anonymous-auth=true` present while
`--enable-admission-plugins` is missing entirely. Two findings, two
flag edits in the same file.

## Step 2: fix the anonymous flag

```bash
sudo sed -i 's/--anonymous-auth=true/--anonymous-auth=false/' /etc/kubernetes/manifests/kube-apiserver.yaml
```

Trap: do not just DELETE the flag. The default for
`--anonymous-auth` is `true`, so removing the line re-enables the
problem; the manifest must say `false` explicitly (and the verifier
greps for exactly that, which is also why restoring a pristine backup
cannot pass). Docs search term: "kube-apiserver", the flag reference
page.

## Step 3: re-add NodeRestriction

```bash
sudo sed -i '/- kube-apiserver$/a\    - --enable-admission-plugins=NodeRestriction' /etc/kubernetes/manifests/kube-apiserver.yaml
```

Or open the file in vim and add the line by hand next to the other
`- --` flags; indentation must match the sibling flags (4 spaces, a
list item under `command:`). NodeRestriction is the CIS-expected
baseline: without it, any kubelet credential can label or modify ANY
node, which is a lateral-movement path from one compromised node to
the whole cluster.

## Step 4: wait out the restart and watch for crashloops

```bash
watch crictl ps -a | grep apiserver     # or: crictl ps -a | grep apiserver, repeated
```

Expected: the running container disappears, a new one appears and
STAYS running. If it keeps exiting, you typo'd a flag; read the error
with `crictl logs <container-id>` or in
`/var/log/pods/kube-system_kube-apiserver-*/`. The kubelet rechecks
the manifest every few seconds, so fixing the typo heals it
automatically.

## Step 5: prove the gate is closed

```bash
curl -ks -o /dev/null -w '%{http_code}\n' https://localhost:6443/livez   # 401 now
kubectl get --raw='/livez'                                               # ok (authenticated)
kubectl get nodes                                                        # Ready
```

The 401 can only come from the NEW process (the old config answered
200), so this single number proves the restart happened AND the flag
took effect. The kubectl checks prove you locked out anonymous users
without locking out the control plane itself.

## Step 6: prove it

```bash
bash lab.sh verify
```

All green proves: both flags sit in the manifest, anonymous requests
die with 401, authenticated health is ok, and the node is Ready.

## What to remember for the exam

- Apiserver flags live in
  `/etc/kubernetes/manifests/kube-apiserver.yaml`; saving the file IS
  the restart. Budget a minute of downtime per edit.
- `--anonymous-auth` DEFAULTS to true; hardening means an explicit
  `=false`, not deleting the flag.
- NodeRestriction goes in `--enable-admission-plugins`; it stops
  kubelets from touching other nodes' objects.
- Debug a crashlooping apiserver from the node: `crictl ps -a`,
  `crictl logs`, or `/var/log/pods/kube-system_kube-apiserver-*/`.
  kubectl is dead while the apiserver is down.
- Quick anonymous probe:
  `curl -ks -o /dev/null -w '%{http_code}' https://localhost:6443/livez`
  (200 = open, 401 = closed).
