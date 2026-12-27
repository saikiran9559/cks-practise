#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# 01-minimize-microservice-vulnerabilities/01-pod-security-restricted - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 01: restricted namespace..."

# clean reruns: drop any previous state including PSA labels
kubectl delete ns payroll --ignore-not-found --wait=true 2>/dev/null || true
kubectl create namespace payroll

kubectl apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: payslip-web
  namespace: payroll
spec:
  replicas: 1
  selector:
    matchLabels: {app: payslip-web}
  template:
    metadata:
      labels: {app: payslip-web}
    spec:
      containers:
      - name: web
        image: busybox:1.36
        command: ["sh", "-c", "sleep 1d"]
        securityContext:
          privileged: true
EOF

kubectl -n payroll rollout status deploy/payslip-web --timeout=90s

# prove the planted state: pod exists and is privileged
PRIV=$(kubectl -n payroll get pod -l app=payslip-web -o jsonpath='{.items[0].spec.containers[0].securityContext.privileged}')
if [ "$PRIV" != "true" ]; then
  echo "❌ ERROR: expected a privileged pod, got privileged='$PRIV'. Rerun setup."
  exit 1
fi

echo ""
kubectl -n payroll get deploy,pod
echo ""
echo "✅ Environment ready (payslip-web running privileged, namespace unlabeled). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 01 ==="

check "ns enforce=restricted" "$(jp ns payroll -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/enforce}')" "restricted"
check "ns warn=restricted"    "$(jp ns payroll -o jsonpath='{.metadata.labels.pod-security\.kubernetes\.io/warn}')" "restricted"
check "deployment has 1 ready replica" "$(jp deploy payslip-web -n payroll -o jsonpath='{.status.readyReplicas}')" "1"

POD=$(jp pod -n payroll -l app=payslip-web -o jsonpath='{.items[0].metadata.name}')
if [ -z "$POD" ]; then
  bad "no pod found for app=payslip-web"
else
  C='{.spec.containers[0].securityContext'
  check "pod runs as UID 10001"          "$(jp pod "$POD" -n payroll -o jsonpath="${C}.runAsUser}")" "10001"
  RNR_POD=$(jp pod "$POD" -n payroll -o jsonpath='{.spec.securityContext.runAsNonRoot}')
  RNR_CTR=$(jp pod "$POD" -n payroll -o jsonpath="${C}.runAsNonRoot}")
  if [ "$RNR_POD" = "true" ] || [ "$RNR_CTR" = "true" ]; then
    ok "runAsNonRoot is true"
  else
    bad "runAsNonRoot is true (got pod:'${RNR_POD:-<none>}' ctr:'${RNR_CTR:-<none>}', want: 'true')"
  fi
  PRIV=$(jp pod "$POD" -n payroll -o jsonpath="${C}.privileged}")
  if [ -z "$PRIV" ] || [ "$PRIV" = "false" ]; then
    ok "privileged removed"
  else
    bad "privileged removed (got: '$PRIV', want: unset or 'false')"
  fi
  check "allowPrivilegeEscalation=false" "$(jp pod "$POD" -n payroll -o jsonpath="${C}.allowPrivilegeEscalation}")" "false"
  check "capabilities drop ALL"          "$(jp pod "$POD" -n payroll -o jsonpath="${C}.capabilities.drop[0]}")" "ALL"
  SP_POD=$(jp pod "$POD" -n payroll -o jsonpath='{.spec.securityContext.seccompProfile.type}')
  SP_CTR=$(jp pod "$POD" -n payroll -o jsonpath="${C}.seccompProfile.type}")
  if [ "$SP_POD" = "RuntimeDefault" ] || [ "$SP_CTR" = "RuntimeDefault" ]; then
    ok "seccompProfile RuntimeDefault"
  else
    bad "seccompProfile RuntimeDefault (got pod:'${SP_POD:-<none>}' ctr:'${SP_CTR:-<none>}')"
  fi
  check "pod is Running"                 "$(jp pod "$POD" -n payroll -o jsonpath='{.status.phase}')" "Running"
  check "image unchanged"                "$(jp pod "$POD" -n payroll -o jsonpath='{.spec.containers[0].image}')" "busybox:1.36"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 01..."
kubectl delete ns payroll --ignore-not-found 2>/dev/null || true
echo "✅ Scenario 01 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
