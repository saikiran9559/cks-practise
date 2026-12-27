# Scenario 01 walkthrough: enforce restricted and bring the app back

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

Pod Security Admission is a gate at pod CREATION time, configured
with namespace labels. Labeling a namespace `enforce=restricted` does
two things and does NOT do a third: new violating pods are rejected,
warnings appear for violating submissions, but pods ALREADY running
keep running untouched. So this scenario is always a two-move game:
set the labels, then force the workload through the gate again by
editing its pod template. The `restricted` profile is a checklist of
securityContext fields; the admission error message literally names
every missing one, so the error text is your todo list.

## Step 1: label the namespace

```bash
kubectl label ns payroll \
  pod-security.kubernetes.io/enforce=restricted \
  pod-security.kubernetes.io/warn=restricted \
  --overwrite
kubectl get ns payroll --show-labels
```

Expected: both labels present. Also expected: the old privileged pod
is STILL Running (`kubectl -n payroll get pods`). That is correct
behavior, not a failure; enforcement gates creation, it does not
evict. Docs search term: "pod security admission" on kubernetes.io.

## Step 2: trigger admission and read the rejection

```bash
kubectl -n payroll patch deploy payslip-web --type=json -p='[
  {"op":"replace","path":"/spec/template/spec/containers/0/securityContext","value":{}}]'
kubectl -n payroll describe rs | grep -A3 'FailedCreate'
```

Any edit to the pod template makes a new ReplicaSet whose pod must
pass the gate. Expected in the ReplicaSet events: a line like
`violates PodSecurity "restricted:latest"` followed by the exact
violation list (allowPrivilegeEscalation, capabilities, runAsNonRoot,
seccompProfile). The trap this drills: the Deployment itself shows no
error and `kubectl apply` succeeds; the rejection only surfaces on
the REPLICASET, so `describe rs` is where you look when a deployment
sits at 0 ready replicas under PSA.

## Step 3: fix every named violation in one patch

```bash
kubectl -n payroll patch deploy payslip-web --type=json -p='[
  {"op":"replace","path":"/spec/template/spec/containers/0/securityContext","value":{
    "runAsNonRoot": true,
    "runAsUser": 10001,
    "allowPrivilegeEscalation": false,
    "capabilities": {"drop": ["ALL"]},
    "seccompProfile": {"type": "RuntimeDefault"}
  }}
]'
```

Each field answers one line of the rejection: `runAsNonRoot: true`
plus the dictated UID 10001, `allowPrivilegeEscalation: false`,
`capabilities.drop: ["ALL"]`, `seccompProfile: RuntimeDefault`.
Replacing the whole securityContext object also deletes
`privileged: true`, which baseline already forbids. Two traps at this
step: the fields go in the POD TEMPLATE
(`spec.template.spec.containers[0]`), not the deployment's top level;
and busybox tolerates UID 10001, while an nginx image would now crash
failing to bind port 80, which is the usual follow-up twist.
Docs search term: "pod security standards", restricted table.

## Step 4: watch the rollout replace the old pod

```bash
kubectl -n payroll rollout status deploy/payslip-web --timeout=90s
kubectl -n payroll get pods
```

Expected: a new compliant pod Running, the old privileged one
terminated by the rollout. This is the moment the namespace actually
becomes clean; the labels alone never removed the running violator.

## Step 5: prove it

```bash
bash lab.sh verify
```

All green proves: both labels exact, one ready replica, the pod
carries every restricted-profile field, UID is 10001, and privileged
is gone. If `runAsNonRoot` fails, check whether you set it at the pod
level but verify reads the container level or vice versa; either
placement passes here, but a typo in the key name passes neither.

## What to remember for the exam

- PSA labels gate pod CREATION only; running pods survive labeling.
  Re-trigger admission by editing the pod template.
- A deployment stuck at 0 ready under PSA hides its error in
  `kubectl describe rs`, not on the deployment.
- The rejection message lists every violation by field name; fix
  exactly that list.
- restricted = runAsNonRoot + allowPrivilegeEscalation false +
  drop ALL capabilities + seccompProfile RuntimeDefault, on top of
  everything baseline forbids (privileged, host namespaces,
  hostPath).
- `enforce`, `warn`, `audit` are independent labels; set the modes
  the task names, nothing more.
