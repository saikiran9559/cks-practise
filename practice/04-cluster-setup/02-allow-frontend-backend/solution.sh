#!/usr/bin/env bash
set -euo pipefail
# Solution 02: allow frontend -> backend on TCP 80
#
# Thinking path:
# 1. kubectl -n app-tier get netpol  -> deny-ingress selects {} with
#    policyTypes [Ingress]: all pods closed to incoming traffic.
# 2. Policies are ADDITIVE allow-lists; the fix is a second policy
#    that opens exactly one path. It attaches to the DESTINATION
#    (podSelector role=backend); the allowed CLIENT goes under
#    ingress.from.
# 3. Trap: a '- namespaceSelector' + '- podSelector' as TWO list items
#    would mean OR (any pod in the ns). The task wants same-namespace
#    pods, so a single podSelector entry is correct.

kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-frontend
  namespace: app-tier
spec:
  podSelector:
    matchLabels:
      role: backend          # policy attaches to the backend pods
  policyTypes: ["Ingress"]
  ingress:
  - from:
    - podSelector:
        matchLabels:
          role: frontend     # only this label gets in
    ports:
    - protocol: TCP
      port: 80
EOF

echo "done; run: bash lab.sh verify"
