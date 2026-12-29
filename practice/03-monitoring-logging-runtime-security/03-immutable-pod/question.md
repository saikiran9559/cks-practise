# Scenario 03: Make web-portal immutable at runtime

**Domain:** monitoring-logging-runtime-security | **Difficulty:** Medium | **Time:** ~12 min

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready. Start your timer!`

## Task

The deployment `web-portal` in namespace `bastion` runs with a
dangerously permissive container spec. Harden it so the container is
immutable at runtime, WITHOUT changing the image:

1. The container must run with:
   - `readOnlyRootFilesystem: true`
   - `allowPrivilegeEscalation: false`
   - `privileged: false` (or the field removed)
   - all capabilities dropped (`drop: ["ALL"]`)
   - `runAsNonRoot: true` and `runAsUser: 101`
2. The app must still serve traffic after the change. Give it writable
   scratch space ONLY where it actually needs it, using `emptyDir`
   volumes (the container logs tell you which paths fail).

Constraints:
- Do NOT change the image or add other volume types.
- Do NOT disable or remove the container's port or probes.

## Acceptance criteria

- [ ] Deployment `web-portal` has all five securityContext settings above
- [ ] Writable paths are provided via emptyDir volumes only
- [ ] The pod is Running and Ready and serves HTTP on port 8080
- [ ] Writing to `/` inside the container fails (root fs is read-only)
- [ ] The image is unchanged

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/tasks/configure-pod-container/security-context/ (Ctrl+F "capabilities")
- https://kubernetes.io/docs/tasks/configure-pod-container/security-context/ (Ctrl+F "runAsNonRoot")

## Hints

<details><summary>Hint 1: the crashloop is the teacher</summary>
Apply the securityContext first, then read
<code>kubectl -n bastion logs deploy/web-portal</code>. The error names
the exact directory nginx could not write; mount an emptyDir there and
repeat until it starts.
</details>

<details><summary>Hint 2: where the fields go</summary>
All five settings are CONTAINER-level
(<code>spec.template.spec.containers[0].securityContext</code>).
This nginx variant keeps its pid file and cache under /tmp, so one
emptyDir may be enough.
</details>
