#!/usr/bin/env bash
set -euo pipefail
# Solution 04: TLS secret + Ingress with tls block
#
# Thinking path:
# 1. "kubectl create secret tls" wants --cert and --key; the secret
#    type kubernetes.io/tls comes for free with this subcommand
#    (a generic secret here would FAIL the type check).
# 2. The Ingress YAML comes from kubernetes.io, search "ingress tls":
#    the tls: list sits NEXT TO rules:, and tls.hosts[0] must equal
#    rules[0].host exactly, or nginx serves its fake default cert.

kubectl -n web create secret tls web-tls \
  --cert=/root/tls/secure.crt --key=/root/tls/secure.key

kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: web-ing
  namespace: web
spec:
  ingressClassName: nginx
  tls:
  - hosts:
    - secure.example.com     # must match the rule host EXACTLY
    secretName: web-tls
  rules:
  - host: secure.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: web-svc
            port:
              number: 80
EOF

# quick self-check the way the exam would: ask the controller for the
# host and look at which cert comes back
NP=$(kubectl -n ingress-nginx get svc ingress-nginx-controller \
  -o jsonpath='{.spec.ports[?(@.name=="https")].nodePort}')
sleep 3
curl -ks -o /dev/null -w 'HTTP %{http_code}\n' \
  --resolve "secure.example.com:${NP}:127.0.0.1" "https://secure.example.com:${NP}/"

echo "done; run: bash lab.sh verify"
