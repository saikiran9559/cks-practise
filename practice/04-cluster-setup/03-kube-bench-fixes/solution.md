# Scenario 03 walkthrough: read kube-bench, fix only what it names

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

kube-bench is not the thing you study; it is a report generator. Every
FAIL prints a remediation block that names the exact file and the
exact line to add or change, so the real skills are: run it against
the right TARGET (master = control plane static pods, node = kubelet),
find your check in the output, apply the named edit, and know which
component restarts itself (static pods) versus which needs systemctl
(kubelet). Equally important on the exam: fix ONLY the named checks. A
stock kubeadm cluster fails plenty of other checks and "fixing" them
can take the cluster down mid-exam.

## Step 1: run the master target and find the profiling check

```bash
kube-bench run --targets=master | grep -B1 -A1 profiling
```

Expected: a line like `[FAIL] 1.2.x Ensure that the --profiling
argument is set to false`. Careful: the controller-manager (1.3.x)
and scheduler (1.4.x) have profiling checks too; the task names the
API SERVER, so 1.2.x is yours. Scroll to the `== Remediations ==`
section: it says to edit
`/etc/kubernetes/manifests/kube-apiserver.yaml` and set
`--profiling=false`.

## Step 2: apply the apiserver fix

```bash
vim /etc/kubernetes/manifests/kube-apiserver.yaml
# change the planted line to:
#   - --profiling=false
```

The CIS check wants the flag EXPLICITLY false; just deleting the
planted `--profiling=true` line leaves the check failing, because an
absent flag defaults to true on the apiserver. This is the scenario's
core trap.

## Step 3: wait for the apiserver to come back

```bash
watch -n2 'kubectl get --raw=/readyz'
```

Expected: errors for ~20-30 seconds, then `ok`. Editing a static pod
manifest makes the kubelet kill and recreate the apiserver on its
own; no restart command exists or is needed. If it stays down for
minutes, you typoed the manifest: check
`crictl ps -a | grep apiserver` and `crictl logs <id>` on the node.

## Step 4: run the node target and find the authorization check

```bash
kube-bench run --targets=node | grep -A1 authorization-mode
```

Expected: `[FAIL] 4.2.x Ensure that the --authorization-mode argument
is not set to AlwaysAllow`. The remediation points at
`/var/lib/kubelet/config.yaml`: the `authorization.mode` field. With
AlwaysAllow, ANY request that reaches the kubelet API is authorized,
which is why CIS flags it.

## Step 5: fix the kubelet and restart it

```bash
vim /var/lib/kubelet/config.yaml
# authorization:
#   mode: Webhook
systemctl restart kubelet
```

Unlike the static pod, the kubelet is a systemd service: config edits
do nothing until the restart. Webhook mode makes the kubelet ask the
apiserver (SubjectAccessReview) whether each caller is allowed, which
is the hardened default kubeadm ships.

## Step 6: re-run both targets and grade

```bash
kube-bench run --targets=master | grep profiling
kube-bench run --targets=node | grep authorization-mode
bash lab.sh verify
```

Expected: both lines now `[PASS]`, and verify all green, which also
confirms /readyz is `ok`, the node is Ready, and the kubelet config
really says Webhook: the cluster survived the surgery.

## What to remember for the exam

- kube-bench targets: master for control plane manifests, node for
  kubelet; the remediation text IS the answer, read it.
- Check numbers shift between CIS versions; find your check by its
  flag text and component, not by memorized IDs.
- Static pod manifest edit = automatic restart, wait on /readyz;
  kubelet config edit = systemctl restart kubelet.
- --profiling must be explicitly false; removing the flag is not
  enough on the apiserver.
- Fix only the checks the task names; everything else failing is
  normal on kubeadm and out of scope.
