# Service accounts: disable defaults, minimize tokens

When it shows up: "pods in ns X must not mount the default SA token",
"create a pod with no API access", "find pods using the default SA".
Docs: search "configure service account" on kubernetes.io
(`/docs/tasks/configure-pod-container/configure-service-account/`).

Every namespace has a `default` SA; DEFAULT behavior is that every
pod runs as it and gets its token auto-mounted at
`/var/run/secrets/kubernetes.io/serviceaccount/`. A compromised
container then has a credential to the apiserver. The default SA has
no RBAC permissions out of the box, but the token still
authenticates, and any permissions someone bound to it leak to all
pods in the namespace.

## Turn the automount off (two places)

On the SA (covers every pod using it):

```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: default
  namespace: apps
automountServiceAccountToken: false
```

On the pod (wins over the SA setting, in BOTH directions):

```yaml
spec:
  serviceAccountName: build-sa
  automountServiceAccountToken: false
```

Verify: `kubectl exec <pod> -- ls /var/run/secrets/kubernetes.io/serviceaccount`
fails / directory absent. Note: the pod field is immutable; existing
pods must be recreated to lose the mount.

## Minimal-permission SA for a workload

```bash
kubectl create sa ci-sa -n apps
kubectl create role pod-reader --verb=get,list --resource=pods -n apps
kubectl create rolebinding ci-rb --role=pod-reader \
  --serviceaccount=apps:ci-sa -n apps
kubectl set serviceaccount deploy/ci ci-sa -n apps   # or edit spec.serviceAccountName
```

## Tokens today (what replaced the secret-based ones)

Since v1.24 SAs get NO auto-created Secret token. Pods get a
short-lived PROJECTED token (bound to the pod, expiring, rotated by
kubelet). Need a token by hand:

```bash
kubectl create token ci-sa -n apps --duration=10m
```

Long-lived secret tokens can still be made manually
(`kubernetes.io/service-account-token` secret with the SA
annotation), but that is the thing to remove in a hardening task,
not to create.

## Audit: who uses the default SA

```bash
kubectl get pods -A -o jsonpath='{range .items[*]}{.metadata.namespace}{" "}{.metadata.name}{" "}{.spec.serviceAccountName}{"\n"}{end}' | awk '$3=="default"'
```

## Traps

- `serviceAccountName` matters even with automount off: the pod still
  RUNS as that identity for admission purposes; the task usually
  wants both a dedicated SA and no token mount.
- Setting `automountServiceAccountToken: false` on the SA does not
  strip tokens from RUNNING pods; recreate them.
