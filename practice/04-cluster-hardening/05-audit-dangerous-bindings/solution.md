# Scenario 05 walkthrough: find the bindings that hand out the keys

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

An RBAC audit is a join across three objects: a binding names a
roleRef and subjects; the danger is the COMBINATION, not any object
alone. `cluster-admin` existing is normal (kubeadm ships it);
`cluster-admin` bound to a workload ServiceAccount is the violation,
because any pod running as that SA owns the cluster. Likewise a Role
that reads secrets is fine for a named SA, but bound to the group
`system:authenticated` it applies to EVERY logged-in identity,
including every ServiceAccount in every namespace. The remediation
unit is always the binding: deleting it revokes the power instantly,
while the Role, ClusterRole, and SA stay (unreferenced, they grant
nothing). Decoys exist precisely to punish pattern-matching on scary
names instead of reading roleRef + subjects.

## Step 1: sweep the ClusterRoleBindings for rule 1

```bash
kubectl get clusterrolebindings \
  -o custom-columns='NAME:.metadata.name,ROLE:.roleRef.name,KIND:.subjects[*].kind,WHO:.subjects[*].name' \
  | grep -E 'cluster-admin|NAME'
```

Expected: two cluster-admin rows. The kubeadm-owned `cluster-admin`
CRB binds the GROUP `system:masters`: expected system wiring, leave
it. `logging-agent-admin` binds a SERVICEACCOUNT
(`logging-agent`): that is rule 1 broken. Confirm the blast radius:

```bash
kubectl auth can-i '*' '*' --as=system:serviceaccount:prod-apps:logging-agent   # yes
```

## Step 2: inspect the namespaced bindings for rule 2

```bash
kubectl -n prod-apps get rolebindings -o wide
kubectl -n batch get rolebindings -o wide
```

Expected in `prod-apps`: `metrics-read` with subject
`Group/system:authenticated`. A group subject is the red flag; now
check what the referenced Role actually allows, because the binding
is only dangerous if the role touches secrets:

```bash
kubectl -n prod-apps describe role secret-reader   # get,list on secrets -> violation
```

In `batch`: `app-config-rb` grants `configmap-reader` to one SA.
Specific subject, no secrets: compliant, leave it. Same for the CRB
`node-viewer`: ClusterRole `view` is read-only and excludes secrets,
and the subject is a single SA. Decoy, not a violation.

## Step 3: delete only the two bindings

```bash
kubectl delete clusterrolebinding logging-agent-admin
kubectl -n prod-apps delete rolebinding metrics-read
```

Trap: the task says bindings ONLY. Deleting the Role `secret-reader`
or the SA `logging-agent` feels thorough but is graded as damage: the
Role grants nothing while unbound, and the SA is a workload identity
something may still run as.

## Step 4: write the answer file exactly as dictated

```bash
cat > /root/dangerous-bindings.txt <<'EOF'
logging-agent-admin
metrics-read
EOF
```

One name per line, nothing else: the verifier (like a real exam
grader) checks the exact path, the exact names, and that there are
exactly two non-empty lines. Record answers BEFORE moving on; the
evidence is easier to lose than to write down.

## Step 5: prove the power is revoked

```bash
kubectl auth can-i '*' '*' --as=system:serviceaccount:prod-apps:logging-agent              # no
kubectl auth can-i get secrets -n prod-apps --as=jane --as-group=system:authenticated      # no
```

The second command is the neat trick of this scenario:
`--as-group=system:authenticated` with any `--as` user simulates "a
random logged-in identity" and proves the group grant is gone.

## Step 6: prove it

```bash
bash lab.sh verify
```

All green proves: both violations revoked (by object absence AND by
can-i behavior), both decoys untouched, Role and SA intact, answer
file exact.

## What to remember for the exam

- Audit = read roleRef AND subjects together; names mean nothing.
  custom-columns on clusterrolebindings makes the join readable.
- `cluster-admin` to `system:masters` (group) is kubeadm-normal;
  cluster-admin to any ServiceAccount is an incident.
- A `Group system:authenticated` (or `system:serviceaccounts`)
  subject means EVERYONE; combined with secrets verbs it is a
  cluster-wide secrets leak.
- Revoke by deleting bindings; leave roles and SAs unless the task
  says otherwise.
- Simulate group membership with
  `kubectl auth can-i ... --as=<anyone> --as-group=<group>`.
