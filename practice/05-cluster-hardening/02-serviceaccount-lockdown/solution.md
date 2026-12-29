# Scenario 02 walkthrough: web pods carry an API token nobody uses

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

Every pod runs as SOME ServiceAccount (`default` when unset), and by
default the kubelet projects that SA's token into the pod at
`/var/run/secrets/kubernetes.io/serviceaccount/`. A compromised
container can read that file and talk to the apiserver as the SA. The
switch that stops this, `automountServiceAccountToken`, exists in two
places: on the ServiceAccount (covers every pod using it) and on the
pod spec (wins over the SA, in both directions). Defense in depth
means setting it in both places AND locking the namespace's `default`
SA so future pods inherit nothing. One more rule drives the rollout
step: automount changes never strip tokens from RUNNING pods; only
newly created pods evaluate the setting.

## Step 1: confirm the exposure

```bash
kubectl -n web get deploy web-frontend -o yaml | grep -iA1 serviceaccount
kubectl -n web exec deploy/web-frontend -- ls /var/run/secrets/kubernetes.io/serviceaccount/
```

Expected: no `serviceAccountName` in the pod template (so it runs as
`default`), and the exec lists `ca.crt  namespace  token`: a live API
credential sitting inside an nginx container that never calls the
API.

## Step 2: create the dedicated locked-down SA

```bash
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: ServiceAccount
metadata:
  name: frontend-sa
  namespace: web
automountServiceAccountToken: false
EOF
```

Trap: `automountServiceAccountToken` is a TOP-LEVEL field on the
ServiceAccount, a sibling of `metadata`, not something under `spec`
(an SA has no spec). Docs search term: "configure service account",
the task page shows exactly this snippet.

## Step 3: lock the default SA of the namespace

```bash
kubectl -n web patch sa default -p '{"automountServiceAccountToken": false}'
```

This line is why the task says "no future pod inherits a token by
accident": any pod created in `web` without an explicit SA uses
`default`, and from now on `default` mounts nothing.

## Step 4: repoint the deployment and set the pod-level flag

```bash
kubectl -n web patch deploy web-frontend -p '{
  "spec": {"template": {"spec": {
    "serviceAccountName": "frontend-sa",
    "automountServiceAccountToken": false
  }}}}'
kubectl -n web rollout status deploy/web-frontend --timeout=120s
```

Both fields go into the pod TEMPLATE (`spec.template.spec`), not the
deployment's top level; putting them one level up is the classic
silent failure. Because the template changed, the deployment rolls
out a new ReplicaSet by itself; the rollout wait matters because the
OLD pod still carries its token until it is replaced.

## Step 5: prove the token is gone in the new pod

```bash
POD=$(kubectl -n web get pod -l app=web-frontend -o jsonpath='{.items[0].metadata.name}')
kubectl -n web exec "$POD" -- ls /var/run/secrets/kubernetes.io/serviceaccount/ || echo "no token mounted"
```

Expected: the ls fails with "No such file or directory". If it still
lists a token, you are exec-ing into the old pod (rollout not
finished) or the flags sit at the wrong nesting level.

## Step 6: prove it

```bash
bash lab.sh verify
```

All green proves: both SAs carry `automountServiceAccountToken:
false`, the pod template names `frontend-sa` with the pod-level flag
set, the rollout completed, and the running pod has no credential
directory.

## What to remember for the exam

- `automountServiceAccountToken` lives on BOTH the SA and the pod
  spec; the pod-level value wins. Set both when the task says lock
  down.
- It is a top-level SA field, and a pod-template field in
  deployments: `spec.template.spec.automountServiceAccountToken`.
- Running pods keep their token after any automount change; a new
  rollout is part of the fix, not an optional extra.
- Quick patch for the default SA:
  `kubectl -n <ns> patch sa default -p '{"automountServiceAccountToken": false}'`.
- Verify inside the pod: the mount path to check is
  `/var/run/secrets/kubernetes.io/serviceaccount/`.
