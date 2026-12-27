# Scenario 05 walkthrough: fence off the metadata IP, except for one pod

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

Cloud instance metadata (169.254.169.254) can hand out the NODE's
cloud credentials; a pod that can curl it can often impersonate the
node to the cloud API. The containment pattern is "allow everything
except one address", which is exactly what `ipBlock.cidr` +
`except` expresses. The per-pod exception then falls out of policy
additivity: the reader pod is selected by BOTH the broad deny-ish
policy and its own narrow allow, and a pod's effective permissions
are the UNION of every policy selecting it.

## Step 1: look at the pods and their labels

```bash
kubectl -n meta-lab get pods --show-labels
```

Expected: `client` (role=app) and `metadata-reader` (role=metadata),
no policies yet. The labels are the levers: the broad policy will use
an empty selector, the exception keys on role=metadata.

## Step 2: write the everything-except-metadata policy

```bash
kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-metadata
  namespace: meta-lab
spec:
  podSelector: {}
  policyTypes: ["Egress"]
  egress:
  - to:
    - ipBlock:
        cidr: 0.0.0.0/0
        except:
        - 169.254.169.254/32
  - ports:
    - protocol: UDP
      port: 53
    - protocol: TCP
      port: 53
EOF
```

The ipBlock syntax is in the big example on kubernetes.io, search
"network policies". Three details carry the grade:

- `cidr: 0.0.0.0/0` with `except` is an ALLOW of everything minus the
  listed ranges; without the broad cidr there is nothing to subtract
  from.
- The except entry is `/32`: one address. A /24 would blackhole the
  whole link-local 169.254.169.x range, more than the task asked.
- The DNS rule rides along because this policy's existence flips the
  namespace into egress default-deny for everything NOT listed;
  without port 53 every lookup dies (the verifier tests this live).

## Step 3: write the narrow exception for the reader

```bash
kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-metadata-reader
  namespace: meta-lab
spec:
  podSelector:
    matchLabels:
      role: metadata
  policyTypes: ["Egress"]
  egress:
  - to:
    - ipBlock:
        cidr: 169.254.169.254/32
EOF
```

No except list here: this policy ADDS exactly one reachable address
for pods labeled role=metadata. Union with the first policy gives the
reader "everything including metadata"; every other pod only matches
the first policy and gets "everything except metadata".

## Step 4: sanity-check the only live-testable behavior

```bash
kubectl -n meta-lab exec client -- nslookup kubernetes.default.svc.cluster.local
```

Expected: success. This playground has no real metadata service, so
reachability of 169.254.169.254 itself cannot be probed (question.md
says the grading is structural for that part); but an over-strict
policy that forgot DNS shows up right here, and that IS graded live.

## Step 5: grade it

```bash
bash lab.sh verify
```

All green proves: both policies exist under their dictated names, the
selectors/policyTypes/cidr/except values are structurally exact, and
DNS still resolves from an ordinary pod.

## What to remember for the exam

- "Block one IP, allow the rest" = ipBlock cidr 0.0.0.0/0 + except
  with a /32; the except subtracts FROM the cidr.
- Per-pod exceptions are separate additive policies keyed on labels,
  never edits to the broad policy.
- Any policy with Egress in policyTypes default-denies all egress it
  does not list: DNS port 53 UDP+TCP almost always belongs in it.
- On real clouds the same policy is live-testable with
  `curl --max-time 2 http://169.254.169.254/`; expect a timeout from
  blocked pods.
