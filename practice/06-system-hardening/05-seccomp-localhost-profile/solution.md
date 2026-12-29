# Scenario 05 walkthrough: run pods under a custom seccomp profile

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

seccomp filters SYSCALLS (AppArmor filters resources; they compose).
Kubernetes knows three profile types: `Unconfined` (the default when
nothing is set, all syscalls allowed), `RuntimeDefault` (the container
runtime's built-in profile, the always-reasonable baseline), and
`Localhost` (a JSON file YOU place on the node). The Localhost half
has two rules that cause every failure in practice: the kubelet only
reads profiles from its seccomp root `/var/lib/kubelet/seccomp/`, and
`localhostProfile` is a path RELATIVE to that root. No kubelet restart
is involved; the file is read when the container starts. Like AppArmor
profiles, the file is per NODE: on multi-node clusters it must exist
everywhere the pod can schedule.

## Step 1: inspect the prepared profile

```bash
python3 -m json.tool /opt/course/05-05/custom.json | head -20
```

Expected: `"defaultAction": "SCMP_ACT_ERRNO"` with one big
`SCMP_ACT_ALLOW` rule listing allowed syscall names. Read the
defaultAction first; it tells you the failure mode. ERRNO means any
syscall missing from the list returns an error to the process, which
for a syscall the runtime needs at startup shows up as
CreateContainerError.

## Step 2: install it under the kubelet's seccomp root

```bash
mkdir -p /var/lib/kubelet/seccomp/profiles
cp /opt/course/05-05/custom.json /var/lib/kubelet/seccomp/profiles/custom.json
```

The dictated reference is `profiles/custom.json`, so the file must sit
at exactly `<seccomp-root>/profiles/custom.json`. Leaving it in
/opt/course and pointing localhostProfile at an absolute path does NOT
work; absolute paths are rejected. Docs: kubernetes.io, search
"seccomp" (tutorial "Restrict a Container's Syscalls with seccomp"),
which shows this exact layout.

## Step 3: create the pod that uses the Localhost profile

```bash
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: seccomp-pod
  namespace: seccomp
spec:
  securityContext:
    seccompProfile:
      type: Localhost
      localhostProfile: profiles/custom.json
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh", "-c", "sleep 1d"]
EOF
```

The securityContext sits at POD level as dictated (container-level
would win over pod-level if both existed; graders check the dictated
placement). `localhostProfile: profiles/custom.json` is relative to
the seccomp root from step 2; that pairing is the whole lesson.

## Step 4: create the RuntimeDefault pod

```bash
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: default-pod
  namespace: seccomp
spec:
  securityContext:
    seccompProfile:
      type: RuntimeDefault
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh", "-c", "sleep 1d"]
EOF
```

`RuntimeDefault` needs no file anywhere; the runtime ships the
profile. This is the one-line hardening you can add to ANY pod and
the baseline the restricted Pod Security Standard requires.

## Step 5: wait for both pods and read failures correctly

```bash
kubectl -n seccomp wait --for=condition=Ready pod/seccomp-pod pod/default-pod --timeout=120s
kubectl -n seccomp get pods
```

Expected: both Running. If seccomp-pod instead sits in
CreateContainerError with "operation not permitted", the allow list is
missing a syscall the runtime needs on this kernel: for DEBUGGING
(not for the graded answer), switch the profile's defaultAction to
`SCMP_ACT_LOG`, recreate the pod, and read the denied syscall names
from the audit lines in `journalctl` or `dmesg`, then add them to the
allow list. A "profile not found"-style event instead means step 2's
path is wrong.

## Step 6: prove it

```bash
bash lab.sh verify
```

All green proves the file sits at the exact path the kubelet reads,
both pods reference their profiles with the dictated types, and both
reached Running, meaning the allow list really covers what busybox
needs to start and sleep.

## What to remember for the exam

- Three types: Unconfined (default when unset), RuntimeDefault (no
  file needed, the safe baseline), Localhost (JSON on the NODE).
- Localhost profiles live under /var/lib/kubelet/seccomp and
  `localhostProfile` is RELATIVE to that root; absolute paths fail.
- No kubelet restart for profile changes; the file is read at
  container start, so recreate the pod to pick up edits.
- CreateContainerError + "operation not permitted" = profile blocks a
  startup syscall; debug with SCMP_ACT_LOG and the kernel audit log.
- Multi-node clusters need the profile file on every schedulable
  node, same as AppArmor.
