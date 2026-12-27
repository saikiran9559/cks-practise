#!/usr/bin/env bash
set -euo pipefail
# Solution 05: metadata deny + scoped allow
#
# Thinking path:
# 1. "Everything except one IP" is exactly what ipBlock.except is for:
#    cidr 0.0.0.0/0 with except [169.254.169.254/32]. On
#    kubernetes.io search "network policies"; the big example shows
#    the except syntax.
# 2. Default-deny semantics kick in the moment ANY egress policy
#    selects a pod, so DNS must be re-allowed explicitly or every
#    lookup dies (the verifier checks this).
# 3. The reader pod needs a SECOND policy: policies are additive, so
#    a narrow allow for role=metadata grants it the metadata IP while
#    everyone else only has the except-blocked route.

kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-metadata
  namespace: meta-lab
spec:
  podSelector: {}                   # every pod in the namespace
  policyTypes: ["Egress"]
  egress:
  - to:
    - ipBlock:
        cidr: 0.0.0.0/0
        except:
        - 169.254.169.254/32        # a /32: exactly one address
  - ports:                          # DNS stays open
    - protocol: UDP
      port: 53
    - protocol: TCP
      port: 53
---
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

echo "done; run: bash lab.sh verify"
