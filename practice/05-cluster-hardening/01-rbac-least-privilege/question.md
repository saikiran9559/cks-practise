# Scenario 01: CI service account can delete the whole cluster

**Domain:** cluster-hardening | **Difficulty:** Easy | **Time:** ~8 min

## Setup

```bash
bash lab.sh setup
```

Wait for: `✅ Environment ready. Start your timer!`

## Task

A security review found that the CI pipeline's ServiceAccount
`pipeline` in namespace `dev-team` is bound to a ClusterRole that
grants every verb on every resource, cluster-wide.

Reduce it to least privilege:

1. Remove the over-broad grant: delete the ClusterRoleBinding
   `pipeline-admin-binding`. Do NOT delete the ServiceAccount.
2. Create a Role named `pipeline-min` in namespace `dev-team` that
   allows exactly:
   - `get`, `list`, `watch` on `pods` and `pods/log`
   - `create` on `configmaps`
3. Bind it with a RoleBinding named `pipeline-min-rb` in `dev-team`
   to the ServiceAccount `pipeline`.

Constraints: do not create any new ClusterRoles or
ClusterRoleBindings; the ServiceAccount must end up with no
permissions outside the `dev-team` namespace.

## Acceptance criteria

- [ ] ClusterRoleBinding `pipeline-admin-binding` no longer exists
- [ ] Role `pipeline-min` exists in `dev-team` and RoleBinding
      `pipeline-min-rb` binds it to the `pipeline` ServiceAccount
- [ ] SA can get/list/watch pods and read pod logs in `dev-team`
- [ ] SA can create configmaps in `dev-team`
- [ ] SA can NOT delete pods or read secrets in `dev-team`
- [ ] SA can NOT get pods in any other namespace

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/reference/access-authn-authz/rbac/ (Ctrl+F "Role examples")
- https://kubernetes.io/docs/reference/access-authn-authz/authorization/ (Ctrl+F "can-i")

## Hints

<details><summary>Hint 1: where to look</summary>
Find what binds the SA: <code>kubectl get clusterrolebindings -o wide | grep pipeline</code>.
The fix starts with deleting the binding, not editing the ClusterRole.
</details>

<details><summary>Hint 2: the mechanism</summary>
<code>kubectl create role</code> builds one rule set; pods/log is a
subresource you can list in <code>--resource=pods,pods/log</code>. The
configmaps create permission needs a second rule: add it with
<code>kubectl edit role</code> or write the Role as YAML. Check
yourself with
<code>kubectl auth can-i ... --as=system:serviceaccount:dev-team:pipeline</code>.
</details>
