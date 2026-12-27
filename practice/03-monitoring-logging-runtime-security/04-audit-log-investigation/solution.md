# Scenario 04 walkthrough: enable auditing, catch the secret thief

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

Auditing is OFF by default: no policy flag, no log, no forensics.
Turning it on has two halves that fail independently: the POLICY
(which events, at what detail) and the WIRING (apiserver flags plus
the volumes that let a static pod reach both files). Policy rules
match FIRST HIT WINS top to bottom, so specific rules go above the
catch-all; levels order Metadata < Request < RequestResponse, and
secrets stop at Metadata so their values never land in a log file.
Once events flow, an investigation is just grep over one-JSON-per-line
events: filter by verb and object, read `.user.username`.

## Step 1: complete the policy

```bash
vim /etc/kubernetes/audit/policy.yaml
```

```yaml
apiVersion: audit.k8s.io/v1
kind: Policy
omitStages:
- "RequestReceived"
rules:
- level: None
  users: ["system:kube-proxy"]
- level: Metadata
  resources:
  - group: ""
    resources: ["secrets"]
- level: RequestResponse
  namespaces: ["audit-lab"]
  resources:
  - group: ""
    resources: ["configmaps"]
- level: Metadata
```

The skeleton and field names come from the docs: kubernetes.io,
search "auditing" (the task page has a copyable policy). Two traps
live here: the `None` and the two specific rules must sit ABOVE the
bare `level: Metadata` catch-all or they never match; and secrets get
Metadata deliberately, because RequestResponse would write secret
VALUES into the audit log.

## Step 2: wire the apiserver flags

```bash
vim /etc/kubernetes/manifests/kube-apiserver.yaml
```

Add to the command list:

```yaml
    - --audit-policy-file=/etc/kubernetes/audit/policy.yaml
    - --audit-log-path=/var/log/kubernetes/audit/audit.log
    - --audit-log-maxage=10
    - --audit-log-maxbackup=5
    - --audit-log-maxsize=100
```

Saving this file restarts the apiserver (kubelet watches the manifest
dir). It will CRASHLOOP at this point, which is expected and leads to
step 3.

## Step 3: mount both paths into the pod

Flags point at paths INSIDE the apiserver container; without mounts
neither file exists there. In the same manifest:

```yaml
    volumeMounts:
    - mountPath: /etc/kubernetes/audit
      name: audit-policy
      readOnly: true
    - mountPath: /var/log/kubernetes/audit
      name: audit-log
  volumes:
  - hostPath:
      path: /etc/kubernetes/audit
      type: DirectoryOrCreate
    name: audit-policy
  - hostPath:
      path: /var/log/kubernetes/audit
      type: DirectoryOrCreate
    name: audit-log
```

Policy dir read-only, log dir writable. Forgetting this step is THE
classic audit-task failure; the debug loop when the apiserver stays
down is on the node: `crictl ps -a | grep apiserver`, then
`crictl logs <id>` (the error names the missing file).

## Step 4: wait for health, confirm events flow

```bash
kubectl get --raw /healthz        # retry until: ok
tail -2 /var/log/kubernetes/audit/audit.log
```

Expected: healthz `ok` after ~30-60s, then JSON events with
`auditID` fields accumulating. Only move on when the log grows;
Part B depends on it.

## Step 5: generate the incident

```bash
bash lab.sh incident
```

This mode exists because the deletion must happen AFTER auditing is
live, or there is nothing to find. It refuses to run until the flags
and a non-empty log exist, then three service accounts touch the
secret `vault-token` (two read, one deletes) and it confirms the
delete event actually reached the log. If it reports the event
missing, your policy is eating secret events (rule order or an over
broad `None`); fix the policy and rerun this mode.

## Step 6: investigate

```bash
grep '"verb":"delete"' /var/log/kubernetes/audit/audit.log | grep vault-token
```

Expected: one event; its `user.username` field is the full
`system:serviceaccount:audit-lab:<name>` identity. With jq installed,
pipe through `jq .user.username`. The two read events (verb `get` or
`list`) are the decoys; filtering by VERB first is what separates the
thief from the auditors.

```bash
mkdir -p /opt/course/audit
echo "system:serviceaccount:audit-lab:<name>" > /opt/course/audit/deleter.txt
```

## Step 7: prove it

```bash
bash lab.sh verify
```

All green proves: all five flags with dictated values, both mounts,
apiserver healthy, policy implements all four rules plus catch-all,
events in the log, the answer file names the actual deleter, and the
secret stayed deleted.

## What to remember for the exam

- Audit wiring is always four pieces: policy file, flags, TWO
  hostPath volumes + mounts. The mounts are the step everyone forgets.
- Rule order is first match wins: specific above catch-all; secrets
  at Metadata so values never hit the log.
- Static pod edits self-restart; debug a dead apiserver with
  `crictl ps -a` and `crictl logs` on the node.
- Investigations: `grep '"verb":"delete"'` plus the object name, then
  read `.user.username`; service accounts look like
  `system:serviceaccount:<ns>:<name>`.
- Policy file changes are not hot-reloaded; bump the apiserver
  manifest to apply edits.
