# Scenario 01 walkthrough: CI service account can delete the whole cluster

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

RBAC is additive: a subject's power is the UNION of everything bound
to it. An over-privileged ServiceAccount is therefore never fixed by
adding a smaller role next to the big one; the big grant must be
REMOVED. And the unit of removal is the binding, not the role: a
ClusterRole is inert until something binds it, and `roleRef` on a
binding is immutable anyway, so bindings are always deleted and
recreated, never edited. The repair shape is: delete the fat binding,
grant back the minimum as a namespaced Role + RoleBinding, prove both
directions with `kubectl auth can-i`.

## Step 1: find what makes the SA powerful

```bash
kubectl get clusterrolebindings -o wide | grep pipeline
kubectl describe clusterrole pipeline-admin
```

Expected: `pipeline-admin-binding` binds ClusterRole `pipeline-admin`
to `dev-team/pipeline`, and the role's rules read `*` verbs on `*`
resources in `*` apiGroups: god mode. The subject is a ServiceAccount,
so any pod running as it holds this power through its token.

## Step 2: remove the grant at the binding

```bash
kubectl delete clusterrolebinding pipeline-admin-binding
```

Deleting the BINDING kills the power instantly; the ClusterRole can
stay (it grants nothing while unbound, and the constraints only
forbid creating new cluster-scoped objects). Deleting the
ServiceAccount instead would break the workload and is explicitly
forbidden.

## Step 3: grant back the minimum as a Role

```bash
kubectl apply -f - <<'EOF'
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pipeline-min
  namespace: dev-team
rules:
- apiGroups: [""]
  resources: ["pods", "pods/log"]
  verbs: ["get", "list", "watch"]
- apiGroups: [""]
  resources: ["configmaps"]
  verbs: ["create"]
EOF
```

Two rule blocks because the verb sets differ per resource: one
`kubectl create role` invocation can only express one verb list, so
either write the YAML (docs search term: "rbac", the Role example on
the RBAC page) or create the pods rule imperatively and add the
configmaps rule with `kubectl edit`. Trap: `pods/log` is a
subresource and must be named explicitly; `pods` alone does not grant
log reading. A Role (not ClusterRole) keeps everything scoped to
`dev-team`, which is what the "no permissions outside the namespace"
constraint demands.

## Step 4: bind it to the SA

```bash
kubectl -n dev-team create rolebinding pipeline-min-rb \
  --role=pipeline-min --serviceaccount=dev-team:pipeline
```

Trap: the `--serviceaccount` value is `namespace:name`, not just the
name. The binding lives in `dev-team`, so the grant cannot leak
anywhere else.

## Step 5: prove both directions with can-i

```bash
AS=--as=system:serviceaccount:dev-team:pipeline
kubectl auth can-i get pods -n dev-team $AS                    # yes
kubectl auth can-i get pods --subresource=log -n dev-team $AS  # yes
kubectl auth can-i create configmaps -n dev-team $AS           # yes
kubectl auth can-i delete pods -n dev-team $AS                 # no
kubectl auth can-i get pods -n default $AS                     # no
kubectl auth can-i delete nodes $AS                            # no
```

Checking only the allowed side is half a proof; least privilege is
graded on the DENIED side too. The `-n default` check is the one that
catches a sneaky ClusterRole+ClusterRoleBinding shortcut.

## Step 6: prove it

```bash
bash lab.sh verify
```

All green proves: the fat binding is gone, the named Role and
RoleBinding exist with the dictated names, the SA can do exactly the
four allowed things and nothing else, anywhere.

## What to remember for the exam

- Fix over-privilege by deleting the BINDING; roles grant nothing
  while unbound, and roleRef is immutable so bindings never get
  edited.
- Different verb sets per resource = multiple rule blocks in one
  Role.
- Subresources like `pods/log` must be granted by name; test them
  with `kubectl auth can-i get pods --subresource=log`.
- `--serviceaccount=namespace:name` format in create rolebinding.
- Always can-i both the allowed and the denied actions; graders do.
