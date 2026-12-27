# NetworkPolicies: restrict cluster-level access

When it shows up: "default deny all traffic in ns X", "allow only
frontend to reach backend on 8080", "pods may only resolve DNS and
reach namespace Y". Docs: search "network policies" on kubernetes.io
(`/docs/concepts/services-networking/network-policies/`); the page's
example manifest is the fastest starting skeleton.

Policies are ADDITIVE allow-lists. No policy selecting a pod = all
traffic allowed. Any policy selecting it = only what some policy
allows gets through (per direction listed in `policyTypes`).

## Default deny (write from memory)

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-all
  namespace: apps
spec:
  podSelector: {}            # empty = EVERY pod in the namespace
  policyTypes: ["Ingress", "Egress"]
```

No ingress/egress sections at all = nothing allowed. A deny-ingress-
only variant lists just `Ingress`.

## The selector grammar (where all the traps live)

```yaml
spec:
  podSelector:
    matchLabels: {app: backend}
  policyTypes: ["Ingress"]
  ingress:
  - from:
    - podSelector:               # same-namespace pods with this label
        matchLabels: {app: frontend}
    - namespaceSelector:         # OR: any pod in namespaces with this label
        matchLabels: {kubernetes.io/metadata.name: monitoring}
    - namespaceSelector:         # AND combo: this ns...
        matchLabels: {team: web}
      podSelector:               # ...and this pod label (ONE list item, no dash)
        matchLabels: {app: frontend}
    ports:
    - protocol: TCP
      port: 8080
```

- Separate `-` items under `from:` = OR.
- namespaceSelector and podSelector in the SAME item (one dash) =
  AND. The missing/extra dash is the classic wrong answer.
- Every namespace carries the label
  `kubernetes.io/metadata.name: <name>`, so you never need to label
  namespaces by hand to select them.
- `ipBlock: {cidr: 10.0.0.0/24, except: [10.0.0.1/32]}` for CIDRs.

## Egress + the DNS allowance everyone forgets

```yaml
  policyTypes: ["Egress"]
  egress:
  - to:
    - podSelector:
        matchLabels: {app: db}
    ports:
    - {protocol: TCP, port: 5432}
  - to: []                       # DNS to anywhere (or scope to kube-system)
    ports:
    - {protocol: UDP, port: 53}
    - {protocol: TCP, port: 53}
```

Default-deny egress without the port-53 rule = every lookup fails and
everything LOOKS broken; add DNS unless the task forbids it.

## Verify

```bash
kubectl -n apps exec frontend -- wget -qO- --timeout=2 http://backend:8080   # allowed path works
kubectl -n apps exec other -- wget -qO- --timeout=2 http://backend:8080     # times out (not "refused")
kubectl -n apps describe netpol <name>    # readable rule dump
```

## Traps

- Blocked traffic TIMES OUT; "connection refused" means the policy is
  not the problem (service/pod is).
- `policyTypes` must list a direction for its rules to matter; an
  `egress:` section without `Egress` in policyTypes does nothing.
- Policies only restrict pods they SELECT; the other side of the
  connection needs its own policy only if its namespace also has
  default deny.
- Enforcement needs a CNI that implements it (cilium/calico do;
  exam clusters do).
