#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# 06-cluster-setup/02-allow-frontend-backend - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 02: frontend/backend segmentation..."

kubectl delete ns app-tier --ignore-not-found --wait=true 2>/dev/null || true
kubectl create namespace app-tier

kubectl apply -n app-tier -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: backend
  labels: {role: backend}
spec:
  containers:
  - name: web
    image: nginx:1.27
---
apiVersion: v1
kind: Service
metadata:
  name: backend-svc
spec:
  selector: {role: backend}
  ports:
  - port: 80
    targetPort: 80
---
apiVersion: v1
kind: Pod
metadata:
  name: frontend
  labels: {role: frontend}
spec:
  containers:
  - name: client
    image: busybox:1.36
    command: ["sh", "-c", "sleep 86400"]
---
apiVersion: v1
kind: Pod
metadata:
  name: other
  labels: {role: other}
spec:
  containers:
  - name: client
    image: busybox:1.36
    command: ["sh", "-c", "sleep 86400"]
EOF

kubectl -n app-tier wait --for=condition=Ready pod/backend pod/frontend pod/other --timeout=120s

# baseline must be open before the deny lands
if ! kubectl -n app-tier exec frontend -- wget -qO- -T 5 http://backend-svc.app-tier.svc.cluster.local >/dev/null 2>&1; then
  echo "❌ ERROR: frontend cannot reach backend before any policy exists; CNI not ready?"
  exit 1
fi

kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-ingress
  namespace: app-tier
spec:
  podSelector: {}
  policyTypes: ["Ingress"]
EOF

# prove the fault: deny-ingress must actually block the frontend now
sleep 2
if kubectl -n app-tier exec frontend -- wget -qO- -T 4 http://backend-svc.app-tier.svc.cluster.local >/dev/null 2>&1; then
  echo "❌ ERROR: deny-ingress applied but traffic still flows."
  echo "   This CNI does not enforce NetworkPolicy; use the standard kubeadm playground."
  exit 1
fi

echo ""
echo "📋 Current state:"
kubectl -n app-tier get pods,svc,netpol
echo ""
echo "✅ Environment ready (ingress confirmed denied). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 02 ==="

check "netpol allow-frontend exists"   "$(jp netpol allow-frontend -n app-tier -o jsonpath='{.metadata.name}')" "allow-frontend"
check "allow-frontend targets backend" "$(jp netpol allow-frontend -n app-tier -o jsonpath='{.spec.podSelector.matchLabels.role}')" "backend"

# deny-ingress untouched (the lesson must not be bypassed by deleting it)
check "deny-ingress still present"     "$(jp netpol deny-ingress -n app-tier -o jsonpath='{.metadata.name}')" "deny-ingress"
check "deny-ingress still selects all" "$(jp netpol deny-ingress -n app-tier -o jsonpath='{.spec.podSelector}')" "{}"

if kubectl -n app-tier exec frontend -- wget -qO- -T 4 http://backend-svc.app-tier.svc.cluster.local >/dev/null 2>&1; then
  ok "frontend -> backend works"
else
  bad "frontend -> backend works (request failed/timed out)"
fi
if kubectl -n app-tier exec other -- wget -qO- -T 4 http://backend-svc.app-tier.svc.cluster.local >/dev/null 2>&1; then
  bad "other -> backend is still blocked (it got through!)"
else
  ok "other -> backend is still blocked"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 02..."
kubectl delete ns app-tier --ignore-not-found 2>/dev/null || true
echo "✅ Scenario 02 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
