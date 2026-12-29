# Scenario 02: web pods carry an API token nobody uses

**Domain:** cluster-hardening | **Difficulty:** Easy | **Time:** ~8 min

## Setup

```bash
bash lab.sh setup
```

Wait for: `✅ Environment ready. Start your timer!`

## Task

The deployment `web-frontend` in namespace `web` runs as the `default`
ServiceAccount and auto-mounts an API token it never uses. Lock it
down:

1. Create a ServiceAccount `frontend-sa` in namespace `web` with
   `automountServiceAccountToken: false` set on the ServiceAccount
   itself.
2. Also set `automountServiceAccountToken: false` on the `default`
   ServiceAccount of namespace `web`, so no future pod inherits a
   token by accident.
3. Update deployment `web-frontend` to run as `frontend-sa` AND set
   `automountServiceAccountToken: false` in its pod spec.
4. Confirm the running pod has no token mounted under
   `/var/run/secrets/kubernetes.io/serviceaccount/`.

Constraints: keep the deployment name, namespace, image and replica
count; do not delete the namespace.

## Acceptance criteria

- [ ] SA `frontend-sa` exists in `web` with automount disabled
- [ ] SA `default` in `web` has automount disabled
- [ ] Deployment pod spec uses `frontend-sa` and sets
      `automountServiceAccountToken: false`
- [ ] Rollout is complete and the running pod has no
      `/var/run/secrets/kubernetes.io/serviceaccount/token`

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/tasks/configure-pod-container/configure-service-account/ (Ctrl+F "automountServiceAccountToken")

## Hints

<details><summary>Hint 1: where to look</summary>
Prove the problem first:
<code>kubectl -n web exec deploy/web-frontend -- ls /var/run/secrets/kubernetes.io/serviceaccount/</code>.
The ServiceAccount field and the automount field both live in the pod
TEMPLATE of the deployment.
</details>

<details><summary>Hint 2: the mechanism</summary>
<code>automountServiceAccountToken</code> exists on BOTH the
ServiceAccount object and the pod spec; the pod-level value wins.
Patch the default SA with
<code>kubectl -n web patch sa default -p '{"automountServiceAccountToken": false}'</code>,
then <code>kubectl -n web edit deploy web-frontend</code> for
serviceAccountName + the automount flag; the edit triggers a new
rollout automatically.
</details>
