# Scenario 02 walkthrough: open exactly one path through a default deny

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

An allow policy attaches to the DESTINATION of the traffic, never the
source: `spec.podSelector` names who is being protected (backend),
and the permitted clients go under `ingress.from`. Because policies
are additive, you never edit the existing deny; you lay a narrow
allow next to it and the union of all policies decides. The grader
checks the deny is untouched for exactly this reason: deleting it
would "work" but bypass the lesson.

## Step 1: confirm the symptom and read the existing policy

```bash
kubectl -n app-tier get pods --show-labels
kubectl -n app-tier get netpol
kubectl -n app-tier describe netpol deny-ingress
```

Expected: three pods labeled role=frontend/backend/other, and
`deny-ingress` selecting all pods (empty PodSelector) with policy
type Ingress and no allow rules. So ALL inbound traffic to every pod
is dropped; nothing needs diagnosing beyond that, the fix is purely
additive.

## Step 2: prove the block from the frontend

```bash
kubectl -n app-tier exec frontend -- wget -qO- -T 4 http://backend-svc.app-tier.svc.cluster.local
```

Expected: timeout. Worth internalizing: the request still RESOLVES
(no egress policy exists, DNS is fine) and then hangs, which is the
NetworkPolicy drop signature.

## Step 3: write the allow policy

```bash
kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend
  namespace: app-tier
spec:
  podSelector:
    matchLabels:
      role: backend
  policyTypes: ["Ingress"]
  ingress:
  - from:
    - podSelector:
        matchLabels:
          role: frontend
    ports:
    - protocol: TCP
      port: 80
EOF
```

The skeleton comes from kubernetes.io, search "network policies",
first full example on the page; strip it to one from-entry and one
port. Two traps live right here:

- `podSelector` at spec level = backend (destination). Putting
  role=frontend there is the most common wrong answer; the policy
  would then guard the frontend instead.
- Under `from:`, a single list item containing only a `podSelector`
  means "pods with this label in THIS namespace". Adding a separate
  `- namespaceSelector:` line as a SECOND item would widen it to OR
  (any pod in matching namespaces), silently letting `other` traffic
  patterns in via other namespaces. One dash, one meaning.

## Step 4: test both directions of the requirement

```bash
kubectl -n app-tier exec frontend -- wget -qO- -T 4 http://backend-svc.app-tier.svc.cluster.local
kubectl -n app-tier exec other -- wget -qO- -T 4 http://backend-svc.app-tier.svc.cluster.local
```

Expected: frontend gets the nginx page, `other` still times out. Both
checks matter; an over-broad policy passes the first and fails the
second.

## Step 5: grade it

```bash
bash lab.sh verify
```

All green proves: `allow-frontend` exists and targets role=backend,
the original `deny-ingress` still exists with its empty selector, the
frontend path works live, and the `other` pod is still locked out.

## What to remember for the exam

- Allow policies attach to the destination; clients go in
  `ingress.from`.
- Never delete or loosen the planted deny; add alongside it.
- One `-` per from-entry: selectors inside the SAME item AND
  together, separate items OR together.
- Always test the negative case too (the pod that must stay blocked);
  exams grade it and so does this verifier.
