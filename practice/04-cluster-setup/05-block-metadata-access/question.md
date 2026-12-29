# Scenario 05: Block the cloud metadata endpoint for all but one pod

**Domain:** cluster-setup | **Difficulty:** Medium | **Time:** ~12 min

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready`

Note: this playground has no real cloud metadata service on
169.254.169.254, so grading checks the POLICY STRUCTURE (selectors,
CIDRs, except list), not live traffic to that IP. Write the policies
exactly as you would in the exam.

## Task

Namespace `meta-lab` runs pods `client` (label `role=app`) and
`metadata-reader` (label `role=metadata`). Your cloud provider's
instance metadata API lives at 169.254.169.254 and must be
unreachable from ordinary workloads.

1. Create a NetworkPolicy named exactly `deny-metadata` in
   `meta-lab`:
   - applies to ALL pods in the namespace
   - allows egress to every destination (`0.0.0.0/0`) EXCEPT
     `169.254.169.254/32`
   - additionally allows DNS egress on port 53 (UDP and TCP)
2. Create a NetworkPolicy named exactly `allow-metadata-reader` in
   `meta-lab`:
   - applies only to pods labeled `role=metadata`
   - allows egress to `169.254.169.254/32` only

Do not modify the pods or their labels.

## Acceptance criteria

- [ ] `deny-metadata` selects all pods, policyTypes include Egress
- [ ] `deny-metadata` egress uses ipBlock cidr `0.0.0.0/0` with
      except containing `169.254.169.254/32`
- [ ] `deny-metadata` also allows port 53 UDP and TCP
- [ ] `allow-metadata-reader` selects `role=metadata` and allows
      egress to ipBlock `169.254.169.254/32`

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/concepts/services-networking/network-policies/ (Ctrl+F "ipBlock" for the cidr + except syntax)
- https://kubernetes.io/docs/concepts/services-networking/network-policies/ (Ctrl+F "default deny all egress" for the base shape)

## Hints

<details><summary>Hint 1: where to look</summary>
Search "network policies" on kubernetes.io; the full example near the
top shows the ipBlock syntax including the except list.
</details>

<details><summary>Hint 2: the mechanism</summary>
Policies are additive: the metadata-reader pod is matched by BOTH
policies, so the deny's except plus the dedicated allow give it
access while every other pod only matches the deny. The except entry
is a /32, a single address, not a wider range.
</details>
