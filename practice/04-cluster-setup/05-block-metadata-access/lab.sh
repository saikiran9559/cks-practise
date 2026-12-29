#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# 04-cluster-setup/05-block-metadata-access - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 05: metadata endpoint protection..."

kubectl delete ns meta-lab --ignore-not-found --wait=true 2>/dev/null || true
kubectl create namespace meta-lab

kubectl apply -n meta-lab -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: client
  labels: {role: app}
spec:
  containers:
  - name: c
    image: busybox:1.36
    command: ["sh", "-c", "sleep 86400"]
---
apiVersion: v1
kind: Pod
metadata:
  name: metadata-reader
  labels: {role: metadata}
spec:
  containers:
  - name: c
    image: busybox:1.36
    command: ["sh", "-c", "sleep 86400"]
EOF

kubectl -n meta-lab wait --for=condition=Ready pod/client pod/metadata-reader --timeout=120s

echo ""
echo "📋 Current state:"
kubectl -n meta-lab get pods --show-labels
kubectl -n meta-lab get netpol
echo ""
echo "✅ Environment ready. Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 05 ==="

# deny-metadata
check "netpol deny-metadata exists"      "$(jp netpol deny-metadata -n meta-lab -o jsonpath='{.metadata.name}')" "deny-metadata"
check "deny-metadata selects all pods"   "$(jp netpol deny-metadata -n meta-lab -o jsonpath='{.spec.podSelector}')" "{}"
TYPES=$(jp netpol deny-metadata -n meta-lab -o jsonpath='{.spec.policyTypes[*]}')
case "$TYPES" in
  *Egress*) ok "deny-metadata policyTypes include Egress" ;;
  *) bad "deny-metadata policyTypes include Egress (got: '${TYPES:-<none>}')" ;;
esac
CIDRS=$(jp netpol deny-metadata -n meta-lab -o jsonpath='{range .spec.egress[*].to[*].ipBlock}{.cidr} {end}')
case "$CIDRS" in
  *0.0.0.0/0*) ok "deny-metadata allows egress to 0.0.0.0/0" ;;
  *) bad "deny-metadata allows egress to 0.0.0.0/0 (got cidrs: '${CIDRS:-<none>}')" ;;
esac
EXCEPTS=$(jp netpol deny-metadata -n meta-lab -o jsonpath='{range .spec.egress[*].to[*].ipBlock}{.except[*]} {end}')
case "$EXCEPTS" in
  *169.254.169.254/32*) ok "deny-metadata excepts 169.254.169.254/32" ;;
  *) bad "deny-metadata excepts 169.254.169.254/32 (got excepts: '${EXCEPTS:-<none>}')" ;;
esac
DNSPORTS=$(jp netpol deny-metadata -n meta-lab -o jsonpath='{range .spec.egress[*].ports[*]}{.protocol}:{.port} {end}')
case "$DNSPORTS" in
  *UDP:53*TCP:53*|*TCP:53*UDP:53*) ok "deny-metadata allows DNS on UDP+TCP 53" ;;
  *) bad "deny-metadata allows DNS on UDP+TCP 53 (got: '${DNSPORTS:-<none>}')" ;;
esac

# allow-metadata-reader
check "netpol allow-metadata-reader exists" "$(jp netpol allow-metadata-reader -n meta-lab -o jsonpath='{.metadata.name}')" "allow-metadata-reader"
check "it selects role=metadata"         "$(jp netpol allow-metadata-reader -n meta-lab -o jsonpath='{.spec.podSelector.matchLabels.role}')" "metadata"
RCIDRS=$(jp netpol allow-metadata-reader -n meta-lab -o jsonpath='{range .spec.egress[*].to[*].ipBlock}{.cidr} {end}')
case "$RCIDRS" in
  *169.254.169.254/32*) ok "it allows egress to 169.254.169.254/32" ;;
  *) bad "it allows egress to 169.254.169.254/32 (got cidrs: '${RCIDRS:-<none>}')" ;;
esac

# behavior that CAN be tested offline: ordinary egress still works for client
if kubectl -n meta-lab exec client -- nslookup kubernetes.default.svc.cluster.local >/dev/null 2>&1; then
  ok "client still resolves DNS (egress not over-blocked)"
else
  bad "client still resolves DNS (lookup failed; DNS rule missing or policy too strict)"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 05..."
kubectl delete ns meta-lab --ignore-not-found 2>/dev/null || true
echo "✅ Scenario 05 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
