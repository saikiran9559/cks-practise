# Scenario 02: Only the frontend may talk to the backend

**Domain:** cluster-setup | **Difficulty:** Medium | **Time:** ~10 min

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready`

## Task

Namespace `app-tier` runs three pods: `frontend` (label
`role=frontend`), `backend` (label `role=backend`, an nginx server
behind service `backend-svc` on port 80) and `other` (label
`role=other`). A default-deny-ingress policy named `deny-ingress` is
already in place, so right now NOBODY can reach the backend.

Create a NetworkPolicy named exactly `allow-frontend` in namespace
`app-tier` so that:

- pods labeled `role=frontend` can reach pods labeled `role=backend`
  on TCP port 80
- no other pod gains access

Do not modify or delete the `deny-ingress` policy, the pods, or the
service.

## Acceptance criteria

- [ ] NetworkPolicy `allow-frontend` exists in `app-tier` and selects
      the backend pods via podSelector `role=backend`
- [ ] `frontend` can fetch `http://backend-svc` successfully
- [ ] `other` still cannot reach the backend (times out)
- [ ] `deny-ingress` is untouched

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/concepts/services-networking/network-policies/ (Ctrl+F "The NetworkPolicy resource" for the full example to strip down)
- https://kubernetes.io/docs/concepts/services-networking/network-policies/ (Ctrl+F "to and from selectors" for the AND vs OR dash semantics)

## Hints

<details><summary>Hint 1: where to look</summary>
Search "network policies" on kubernetes.io and copy the full example
policy near the top; it already shows podSelector + ingress.from +
ports. Strip it down to what the task needs.
</details>

<details><summary>Hint 2: the mechanism</summary>
The policy attaches to the DESTINATION: podSelector must match the
backend, and the frontend goes under ingress.from as a podSelector
entry. Policies are additive, so this allow combines with the
existing deny-ingress automatically.
</details>
