# Scenario 01 walkthrough: default deny with a DNS exception

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

NetworkPolicies are additive ALLOW lists, not firewall rule chains.
A pod with no policy selecting it accepts everything; the moment any
policy selects it, only traffic some policy allows gets through, per
direction listed in `policyTypes`. So "default deny" is simply a
policy that selects every pod (`podSelector: {}`), declares both
directions, and allows nothing. Exceptions are then separate, narrow
policies stacked on top. The classic casualty of deny-all egress is
DNS: every service lookup dies, so a port-53 allowance almost always
rides along.

## Step 1: see what is running and what is open

```bash
kubectl -n fortress get pods,svc,netpol
kubectl -n fortress exec client -- wget -qO- -T 5 http://web.fortress.svc.cluster.local
```

Expected: pods `client` and `web`, service `web`, zero policies, and
the wget returns the nginx welcome page. That proves the namespace is
wide open, which is exactly what the two policies must close.

## Step 2: apply the default-deny-all policy

```bash
kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-all
  namespace: fortress
spec:
  podSelector: {}
  policyTypes: ["Ingress", "Egress"]
EOF
```

This manifest is on kubernetes.io; search "network policies" and
Ctrl+F "default deny all ingress and all egress". The two load-bearing
details: `podSelector: {}` means EVERY pod in the namespace, and
listing a direction in `policyTypes` with no matching rules section
means that direction allows nothing. Omitting `Egress` from
policyTypes is the classic miss: the policy would then only deny
ingress and the task is half done.

## Step 3: watch DNS break, then fix it

```bash
kubectl -n fortress exec client -- nslookup kubernetes.default.svc.cluster.local
```

Expected: the lookup now FAILS (times out). The deny-all egress rule
blocks UDP 53 to CoreDNS like everything else. That failure is why
the second policy exists:

```bash
kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-dns
  namespace: fortress
spec:
  podSelector: {}
  policyTypes: ["Egress"]
  egress:
  - ports:
    - protocol: UDP
      port: 53
    - protocol: TCP
      port: 53
EOF
```

Port 53 appears TWICE, once per protocol: DNS is mostly UDP but falls
back to TCP for large answers, and the task dictates both. An egress
rule with `ports` but no `to` means "port 53 to ANY destination",
which keeps the policy short and still satisfies the task.

## Step 4: prove the split-brain is correct

```bash
kubectl -n fortress exec client -- nslookup kubernetes.default.svc.cluster.local
kubectl -n fortress exec client -- wget -qO- -T 4 http://web.fortress.svc.cluster.local
```

Expected: the lookup succeeds again, the wget TIMES OUT. A timeout
(not "connection refused") is the NetworkPolicy signature: packets
are dropped silently. Refused would mean the policy is not the thing
in the path.

## Step 5: grade it

```bash
bash lab.sh verify
```

All green proves: both policies exist with the dictated names, the
selectors and policyTypes are structurally right, HTTP between pods
is dead, and DNS still answers.

## What to remember for the exam

- Default deny = empty podSelector + both policyTypes + no rules
  sections. The manifest is copy-pasteable from the docs page.
- Any egress deny needs a DNS allowance or everything LOOKS broken;
  list port 53 for UDP and TCP.
- Blocked-by-policy traffic times out; refused means look elsewhere.
- A rules section is only consulted if its direction is in
  policyTypes; `egress:` without `Egress` listed does nothing.
