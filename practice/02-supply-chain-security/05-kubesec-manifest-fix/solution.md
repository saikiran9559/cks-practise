# Scenario 05 walkthrough: clear the criticals, raise the kubesec score

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

kubesec risk-scores a single manifest: critical findings carry big
negative points (privileged, host namespaces), and each implemented
hardening from its advise list adds roughly one point. So the fix has
two distinct halves: REMOVE what is critical, then ADD enough advised
hardening to clear the score bar. The scenario's second trick is that
the grader also inspects the RUNNING pod: editing the file without
applying it, or applying something different from the file, both
fail. And because pod securityContext fields are immutable, a wrong
first apply means delete and re-apply, never `kubectl edit`.

## Step 1: scan and read the two lists

```bash
kubesec scan /opt/labs/supply/insecure-pod.yaml | jq .
```

Expected: a negative score, `scoring.critical` naming Privileged and
HostPID (the score-killers), and `scoring.advise` listing the points
menu: runAsNonRoot, a high runAsUser, readOnlyRootFilesystem,
dropping capabilities, resource limits, serviceAccountName. The
critical list is MANDATORY work; the advise list is where the +5
comes from.

## Step 2: remove the criticals

```bash
# in the manifest, delete:
#   hostPID: true
#   privileged: true
```

Nothing replaces them; they simply go. busybox running `sleep` never
needed host PIDs or privilege, which is typical: criticals are
usually copy-paste leftovers, not requirements.

## Step 3: add the advised hardening

```bash
vim /opt/labs/supply/insecure-pod.yaml
```

Target state (pod name, namespace, image, command unchanged):

```yaml
spec:
  serviceAccountName: default
  securityContext:
    runAsNonRoot: true
    runAsUser: 10001
    seccompProfile:
      type: RuntimeDefault
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh", "-c", "sleep 1d"]
    resources:
      requests: {cpu: 50m, memory: 32Mi}
      limits: {cpu: 100m, memory: 64Mi}
    securityContext:
      allowPrivilegeEscalation: false
      readOnlyRootFilesystem: true
      capabilities:
        drop: ["ALL"]
```

Each block maps to an advise entry, so each is worth points:
runAsNonRoot and runAsUser above 10000, RuntimeDefault seccomp,
limits and requests, no privilege escalation, read-only root, all
capabilities dropped. `sleep` writes nothing and needs no
capabilities, so none of this breaks the workload; with nginx you
would have needed emptyDir mounts for its cache paths.

## Step 4: rescan the FILE before applying

```bash
kubesec scan /opt/labs/supply/insecure-pod.yaml | jq '{score: .[0].score, critical: (.[0].scoring.critical // [])}'
```

Expected: `critical: []` and a score of 7 or more, comfortably over
the bar of 5. Iterating on the file is cheaper than iterating on live
pods; only apply once the scan is clean.

## Step 5: apply and wait for Running

```bash
kubectl apply -f /opt/labs/supply/insecure-pod.yaml
kubectl -n hardened wait --for=condition=Ready pod/hardened-app --timeout=60s
```

Expected: pod Ready. If it errors with "field is immutable", an older
hardened-app pod exists from a previous attempt:
`kubectl -n hardened delete pod hardened-app` and apply again. A
CreateContainerConfigError mentioning runAsNonRoot would mean the
image's default user is root and no runAsUser was set; here 10001 is
set, so it starts.

## Step 6: prove it

```bash
bash lab.sh verify
```

Expected: all green on both halves: the file scan (score >= 5, zero
critical) and the live pod's securityContext (not privileged, no
hostPID, runAsNonRoot, read-only root). That double check is why
cosmetic fixes fail: the file and the cluster must tell the same
story.

## What to remember for the exam

- kubesec output reads as two lists: critical = must remove,
  advise = points menu for raising the score.
- The usual criticals: privileged, hostPID/hostNetwork/hostIPC,
  dangerous capabilities, docker.sock mounts.
- The usual +1s: runAsNonRoot, runAsUser > 10000,
  readOnlyRootFilesystem, drop ALL capabilities, cpu/memory limits
  and requests, serviceAccountName, RuntimeDefault seccomp.
- Pod securityContext is immutable: fix the file, delete the old pod,
  re-apply; never kubectl edit.
- When a task grades both a file and the cluster, keep them in sync;
  apply exactly the file you fixed.
