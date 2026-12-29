# RBAC: minimize exposure

When it shows up: "create a role that can only X", "this SA has too
many permissions, reduce them", "who can delete pods in ns Y". Docs:
search "rbac" on kubernetes.io
(`/docs/reference/access-authn-authz/rbac/`).

## The four objects, as a 2x2

- Role (namespaced rules) + RoleBinding = perms in ONE namespace.
- ClusterRole + ClusterRoleBinding = perms cluster-wide.
- ClusterRole + RoleBinding = reusable rule set, applied in one
  namespace (the trick combo tasks love).
- Bindings are immutable in their roleRef: to repoint a binding you
  delete and recreate it.

## Imperative (fastest in the exam)

```bash
kubectl create role dev --verb=get,list,watch --resource=pods -n apps
kubectl create rolebinding dev-rb --role=dev \
  --serviceaccount=apps:ci-sa -n apps
# users/groups instead: --user=jane / --group=devs

kubectl create clusterrole node-reader --verb=get,list --resource=nodes
kubectl create clusterrolebinding node-reader-crb \
  --clusterrole=node-reader --user=jane

# subresources and names
kubectl create role log-reader --verb=get --resource=pods/log -n apps
kubectl create role one-cm --verb=get --resource=configmaps \
  --resource-name=app-config -n apps
```

## Verify (always, it is free points)

```bash
kubectl auth can-i delete pods -n apps \
  --as=system:serviceaccount:apps:ci-sa          # yes/no
kubectl auth can-i --list -n apps --as=jane      # everything jane can do
```

## Reducing an over-privileged subject (the CKS-flavored task)

1. Find what binds to the subject:
   `kubectl get rolebindings,clusterrolebindings -A -o wide | grep ci-sa`
2. Read the role: `kubectl describe clusterrole <name>`.
3. Replace wildcards with the minimal set the task names, or create a
   new tight role + binding and delete the fat binding, exactly as
   dictated.

## Dangerous grants to recognize on sight

- `verbs: ["*"]` or `resources: ["*"]` anywhere.
- `escalate`/`bind` on roles: lets a subject grant MORE than it has.
- `impersonate` on users/groups: become anyone.
- `create` on pods + any secret mountable = read any secret in ns.
- `get` on `secrets` cluster-wide; also cluster-admin bound via CRB
  to a normal SA.

## Traps

- RoleBinding to a ClusterRole still only grants inside the
  binding's namespace; that is the intended pattern, not a bug.
- `--serviceaccount` format is `namespace:name`.
- Group `system:serviceaccounts:<ns>` targets every SA in a ns;
  `system:authenticated` matches all logged-in identities; both
  appear in "find the bad binding" audits.
