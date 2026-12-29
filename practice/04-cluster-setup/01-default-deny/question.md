# Scenario 01: Lock down the fortress namespace with default deny

**Domain:** cluster-setup | **Difficulty:** Easy | **Time:** ~10 min

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready`

## Task

The namespace `fortress` contains a pod `client` and an nginx pod
`web` exposed by service `web`. Right now every pod in the namespace
can talk to anything, in both directions.

1. Create a NetworkPolicy named exactly `deny-all` in namespace
   `fortress` that selects ALL pods and denies all ingress AND all
   egress traffic.
2. Create a second NetworkPolicy named exactly `allow-dns` in
   namespace `fortress` that allows ALL pods in the namespace to send
   DNS queries (port 53, both UDP and TCP) while everything else
   stays denied.

Do not modify or delete the pods or the service. Do not add any other
allow rules.

## Acceptance criteria

- [ ] NetworkPolicy `deny-all` exists, selects all pods (empty
      podSelector), policyTypes cover Ingress and Egress
- [ ] NetworkPolicy `allow-dns` exists, selects all pods, allows
      egress on port 53 UDP and TCP
- [ ] `client` can no longer reach `web` over HTTP (connection times
      out)
- [ ] `client` can still resolve
      `kubernetes.default.svc.cluster.local` via DNS

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/concepts/services-networking/network-policies/ (Ctrl+F "default deny all ingress and all egress")
- https://kubernetes.io/docs/concepts/services-networking/network-policies/ (Ctrl+F "allow all egress" for the ports-only egress rule shape)

## Hints

<details><summary>Hint 1: where to look</summary>
Search "network policies" on kubernetes.io; the page has a
default-deny-all example you can copy and a DNS/egress example right
below it.
</details>

<details><summary>Hint 2: the mechanism</summary>
An empty podSelector (`podSelector: {}`) selects every pod in the
namespace. A policy with `policyTypes: [Ingress, Egress]` and no
ingress/egress sections allows nothing. The DNS policy needs an
`egress` rule listing port 53 twice, once per protocol, and `Egress`
in its policyTypes.
</details>
