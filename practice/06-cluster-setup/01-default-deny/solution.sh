#!/usr/bin/env bash
set -euo pipefail
# Solution 01: default deny + DNS allowance
#
# Thinking path:
# 1. "Deny everything for all pods" = empty podSelector, both
#    policyTypes listed, and NO ingress/egress sections. On
#    kubernetes.io search "network policies", the page has this exact
#    manifest under "Default deny all ingress and all egress traffic".
# 2. With egress denied, every DNS lookup dies too, so a second policy
#    must open port 53. The trap: 53 must be listed TWICE, once for
#    UDP and once for TCP, and the policy needs Egress in policyTypes
#    or the egress section is ignored.

kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-all
  namespace: fortress
spec:
  podSelector: {}            # empty = every pod in the namespace
  policyTypes: ["Ingress", "Egress"]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-dns
  namespace: fortress
spec:
  podSelector: {}
  policyTypes: ["Egress"]
  egress:
  - ports:                   # no 'to:' = port 53 to ANY destination
    - protocol: UDP
      port: 53
    - protocol: TCP
      port: 53
EOF

echo "done; run: bash lab.sh verify"
