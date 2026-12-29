# Scenario 05: find the bindings that hand out the keys

**Domain:** cluster-hardening | **Difficulty:** Medium | **Time:** ~8 min

## Setup

```bash
bash lab.sh setup
```

Wait for: `✅ Environment ready. Start your timer!`

## Task

Security policy for this cluster states:

1. No ServiceAccount may be bound to the `cluster-admin` ClusterRole.
2. Access to Secrets must never be granted to the
   `system:authenticated` group.

Somebody broke both rules. Inspect all ClusterRoleBindings, plus the
RoleBindings in namespaces `prod-apps` and `batch`, then:

- Delete every binding that violates the policy (bindings only: do
  not delete Roles, ClusterRoles, or ServiceAccounts, and do not touch
  compliant bindings).
- Write the names of the bindings you deleted to
  `/root/dangerous-bindings.txt`, one name per line.

## Acceptance criteria

- [ ] Both policy-violating bindings are gone
- [ ] Compliant bindings in those namespaces are untouched
- [ ] No Role, ClusterRole, or ServiceAccount was deleted
- [ ] `/root/dangerous-bindings.txt` lists exactly the deleted
      binding names, one per line

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/concepts/security/rbac-good-practices/ (Ctrl+F "cluster-admin")
- https://kubernetes.io/docs/reference/access-authn-authz/rbac/ (Ctrl+F "system:authenticated")

## Hints

<details><summary>Hint 1: where to look</summary>
cluster-admin grants:
<code>kubectl get clusterrolebindings -o custom-columns='NAME:.metadata.name,ROLE:.roleRef.name,SUBJECTS:.subjects[*].name'</code>
and filter for roleRef cluster-admin with a ServiceAccount subject.
For the namespaces:
<code>kubectl -n prod-apps get rolebindings -o wide</code> and check
each binding's subjects and the rules of the Role it references.
</details>

<details><summary>Hint 2: the mechanism</summary>
A RoleBinding whose subject is <code>Group system:authenticated</code>
applies to EVERY authenticated identity, including all ServiceAccounts.
If the Role it references can get/list secrets, rule 2 is violated.
Confirm before and after with
<code>kubectl auth can-i get secrets -n prod-apps --as=jane --as-group=system:authenticated</code>.
</details>
