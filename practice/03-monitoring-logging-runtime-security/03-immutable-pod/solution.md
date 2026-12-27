# Scenario 03 walkthrough: make web-portal immutable

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

An immutable container cannot be changed while running: no writes to
its filesystem, no privilege gains, nothing installed into it post
start. The enforcement is all container-level `securityContext`, and
the craft is in the aftermath: `readOnlyRootFilesystem: true` breaks
any app that writes ANYWHERE, so you re-grant exactly the paths it
needs as emptyDir mounts and nothing more. The crashloop you cause is
not a failure of the method, it IS the method: the logs name each
missing writable path.

## Step 1: see what you are starting from

```bash
kubectl -n bastion get deploy web-portal -o yaml | grep -A5 securityContext
```

Expected: `privileged: true`, `allowPrivilegeEscalation: true`, no
read-only root, no user set. Everything the task lists is missing, so
the edit touches one block in the pod template.

## Step 2: apply the dictated securityContext

```bash
kubectl -n bastion edit deploy web-portal
```

Set, on the CONTAINER (not the pod) securityContext:

```yaml
securityContext:
  readOnlyRootFilesystem: true
  allowPrivilegeEscalation: false
  runAsNonRoot: true
  runAsUser: 101
  capabilities:
    drop: ["ALL"]
```

Remove `privileged: true` entirely. The YAML shape comes from the
docs: kubernetes.io, search "security context" (the task page).
Trap at this step: deployments edit the POD TEMPLATE
(`spec.template.spec.containers[0]`); editing a running pod directly
is rejected for these fields.

## Step 3: read the crashloop

```bash
kubectl -n bastion get pods
kubectl -n bastion logs deploy/web-portal
```

Expected: the new pod crashloops and the log names the path it could
not write, for this image something under `/tmp` (the unprivileged
nginx keeps its pid file and cache there). That log line dictates the
next edit; never guess mounts, let the app tell you.

## Step 4: grant scratch space, exactly where named

```bash
kubectl -n bastion edit deploy web-portal
```

```yaml
        volumeMounts:
        - name: tmp
          mountPath: /tmp
      volumes:
      - name: tmp
        emptyDir: {}
```

emptyDir only, per the constraints: it lives and dies with the pod,
so the container stays immutable in the way that matters (nothing
persists, nothing is shared). Repeat step 3 if the logs name another
path; this image needs only /tmp.

## Step 5: confirm it runs and is actually locked down

```bash
kubectl -n bastion rollout status deploy/web-portal
kubectl -n bastion exec deploy/web-portal -- touch /x        # must FAIL
kubectl -n bastion exec deploy/web-portal -- id -u           # must print 101
kubectl -n bastion exec deploy/web-portal -- wget -qO- http://127.0.0.1:8080 | head -3
```

Expected: rollout complete, `touch` answers "Read-only file system",
uid 101, and nginx still serves. Checking behavior, not just YAML, is
the point: a securityContext on a pod that no longer serves traffic
would fail the task's "app must still work" half.

## Step 6: prove it

```bash
bash lab.sh verify
```

All green proves: all five fields set, image unchanged, only emptyDir
volumes added, pod Ready, root fs read-only at runtime, process non
root, HTTP still answering on 8080.

## What to remember for the exam

- The immutability bundle: readOnlyRootFilesystem, no privilege
  escalation, drop ALL capabilities, runAsNonRoot + numeric uid.
- Apply first, then let the crashloop logs name every writable path;
  add one emptyDir per named path and nothing speculative.
- Container-level securityContext in the pod TEMPLATE for
  deployments; wait for the rollout before judging.
- nginx variants: the unprivileged image writes under /tmp; stock
  nginx needs /var/cache/nginx and /var/run too.
- Verify with behavior: touch must fail, the app must still answer.
