#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# cluster-hardening/02-serviceaccount-lockdown - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 02: token-mounting web deployment..."

kubectl create ns web --dry-run=client -o yaml | kubectl apply -f -

# clean reruns: remove artifacts a previous attempt may have left
kubectl -n web delete deploy web-frontend --ignore-not-found
kubectl -n web delete sa frontend-sa --ignore-not-found
# reset the default SA automount flag if a previous run disabled it
kubectl -n web patch sa default --type=json \
  -p '[{"op":"remove","path":"/automountServiceAccountToken"}]' 2>/dev/null || true

kubectl apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web-frontend
  namespace: web
spec:
  replicas: 1
  selector:
    matchLabels:
      app: web-frontend
  template:
    metadata:
      labels:
        app: web-frontend
    spec:
      containers:
      - name: nginx
        image: nginx:1.27
        ports:
        - containerPort: 80
EOF

kubectl -n web rollout status deploy/web-frontend --timeout=120s

# prove the fault: the pod really has a token mounted
POD=$(kubectl -n web get pod -l app=web-frontend -o jsonpath='{.items[0].metadata.name}')
if ! kubectl -n web exec "$POD" -- test -f /var/run/secrets/kubernetes.io/serviceaccount/token 2>/dev/null; then
  echo "❌ ERROR: expected a mounted SA token in $POD and found none; cannot plant the fault."
  exit 1
fi

echo ""
echo "📋 Current state:"
kubectl -n web get deploy,pod,sa
echo ""
echo "✅ Environment ready. Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 02 ==="

check "SA frontend-sa exists"              "$(jp sa frontend-sa -n web -o jsonpath='{.metadata.name}')" "frontend-sa"
check "frontend-sa automount disabled"     "$(jp sa frontend-sa -n web -o jsonpath='{.automountServiceAccountToken}')" "false"
check "default SA automount disabled"      "$(jp sa default -n web -o jsonpath='{.automountServiceAccountToken}')" "false"
check "deployment runs as frontend-sa"     "$(jp deploy web-frontend -n web -o jsonpath='{.spec.template.spec.serviceAccountName}')" "frontend-sa"
check "pod spec automount disabled"        "$(jp deploy web-frontend -n web -o jsonpath='{.spec.template.spec.automountServiceAccountToken}')" "false"
check "still 1 replica"                    "$(jp deploy web-frontend -n web -o jsonpath='{.spec.replicas}')" "1"

if kubectl -n web rollout status deploy/web-frontend --timeout=90s >/dev/null 2>&1; then
  ok "rollout complete"
else
  bad "rollout not complete (kubectl -n web rollout status deploy/web-frontend)"
fi

POD=$(jp pod -n web -l app=web-frontend -o jsonpath='{.items[0].metadata.name}')
if [ -n "$POD" ] && kubectl -n web exec "$POD" -- sh -c 'test ! -e /var/run/secrets/kubernetes.io/serviceaccount/token' 2>/dev/null; then
  ok "running pod has no mounted SA token"
else
  bad "running pod still has /var/run/secrets/kubernetes.io/serviceaccount/token (pod: '${POD:-<none>}')"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 02..."
kubectl -n web delete deploy web-frontend --ignore-not-found 2>/dev/null || true
kubectl -n web delete sa frontend-sa --ignore-not-found 2>/dev/null || true
kubectl delete namespace web --ignore-not-found 2>/dev/null || true
echo "✅ Scenario 02 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
