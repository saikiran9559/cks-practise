# Scenario 04: Enable auditing, then catch the secret thief

**Domain:** monitoring-logging-runtime-security | **Difficulty:** Hard | **Time:** ~20 min
**Playground:** kubernetes-kubeadm-1node (edits the apiserver static pod on controlplane)

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready. Start your timer!`

## Task

### Part A: enable audit logging

A policy skeleton exists at `/etc/kubernetes/audit/policy.yaml`.
Complete it so that:

- the `RequestReceived` stage is omitted everywhere
- access to `secrets` (core group, cluster-wide) is logged at
  `Metadata` level
- changes to `configmaps` in the namespace `audit-lab` are logged at
  `RequestResponse` level
- requests by the user `system:kube-proxy` are not logged at all
- everything else is logged at `Metadata` level

Then wire the apiserver (static pod manifest) to use it:

- `--audit-policy-file=/etc/kubernetes/audit/policy.yaml`
- `--audit-log-path=/var/log/kubernetes/audit/audit.log`
- `--audit-log-maxage=10`, `--audit-log-maxbackup=5`,
  `--audit-log-maxsize=100`
- plus the hostPath volumes/volumeMounts both paths need

Wait until the apiserver is back and `/var/log/kubernetes/audit/audit.log`
is growing.

### Part B: investigate

Run:

```bash
bash lab.sh incident
```

Several service accounts in namespace `audit-lab` then access the
secret `vault-token`; one of them DELETES it. Using only the audit
log, find which user deleted it and write the full username (the
complete `system:serviceaccount:...` string) into
`/opt/course/audit/deleter.txt`.

Constraints:
- Do not look inside `lab.sh` for the culprit; the audit log is the
  point of the exercise.
- Do not recreate the secret.

## Acceptance criteria

- [ ] All five audit flags set on the apiserver, with the dictated values
- [ ] Policy file implements the four dictated rules plus catch-all
- [ ] Apiserver healthy and events landing in audit.log
- [ ] `/opt/course/audit/deleter.txt` names the deleting service account
- [ ] Secret `vault-token` is gone and not recreated

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/tasks/debug/debug-cluster/audit/ (Ctrl+F "audit-policy-file")
- https://kubernetes.io/docs/tasks/debug/debug-cluster/audit/ (Ctrl+F "omitStages")

## Hints

<details><summary>Hint 1: apiserver will not come back?</summary>
Every flag needs its file reachable INSIDE the pod: two hostPath
volumes (policy dir read-only, log dir writable) and two volumeMounts.
Debug with <code>crictl ps -a | grep apiserver</code> and
<code>crictl logs &lt;id&gt;</code> on the node.
</details>

<details><summary>Hint 2: finding the deleter</summary>
Audit events are one JSON object per line:
<code>grep '"verb":"delete"' audit.log | grep vault-token</code>, then
read <code>.user.username</code> (pipe through <code>jq</code> if
installed, or just read the line).
</details>
