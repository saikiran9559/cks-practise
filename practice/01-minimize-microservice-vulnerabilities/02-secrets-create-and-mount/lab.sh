#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# 01-minimize-microservice-vulnerabilities/02-secrets-create-and-mount - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

TOKEN_VALUE="tok-7f3a9c-prod-reader"

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 02: secrets..."

# clean reruns
kubectl delete pod secret-pod -n apps --ignore-not-found --force --grace-period=0 2>/dev/null || true
kubectl delete secret app-creds -n apps --ignore-not-found 2>/dev/null || true
kubectl delete secret legacy-token -n dev --ignore-not-found 2>/dev/null || true
rm -f /root/decoded-token.txt

kubectl create namespace dev --dry-run=client -o yaml | kubectl apply -f -
kubectl create namespace apps --dry-run=client -o yaml | kubectl apply -f -
kubectl -n dev create secret generic legacy-token --from-literal=token="$TOKEN_VALUE"

# prove the planted state
GOT=$(kubectl -n dev get secret legacy-token -o jsonpath='{.data.token}' | base64 -d)
if [ "$GOT" != "$TOKEN_VALUE" ]; then
  echo "❌ ERROR: legacy-token did not land correctly. Rerun setup."
  exit 1
fi

echo ""
kubectl -n dev get secret legacy-token
echo ""
echo "✅ Environment ready (legacy-token planted in ns dev). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 02 ==="

# 1. decoded file
if [ -f /root/decoded-token.txt ]; then
  FILE=$(tr -d '\n' < /root/decoded-token.txt)
  check "/root/decoded-token.txt holds decoded token" "$FILE" "$TOKEN_VALUE"
else
  bad "/root/decoded-token.txt exists"
fi

# 2. new secret
check "secret app-creds key user" "$(jp secret app-creds -n apps -o jsonpath='{.data.user}' | base64 -d)" "app-admin"
check "secret app-creds key pass" "$(jp secret app-creds -n apps -o jsonpath='{.data.pass}' | base64 -d)" "S3cure!pass"

# 3. pod wiring
check "pod secret-pod Running" "$(jp pod secret-pod -n apps -o jsonpath='{.status.phase}')" "Running"
check "mounted user file content" "$(kubectl -n apps exec secret-pod -- cat /etc/app-creds/user 2>/dev/null)" "app-admin"
if kubectl -n apps exec secret-pod -- sh -c 'echo x > /etc/app-creds/user' 2>/dev/null; then
  bad "mount at /etc/app-creds is read-only (a write succeeded)"
else
  ok "mount at /etc/app-creds is read-only"
fi
check "APP_USER env var" "$(kubectl -n apps exec secret-pod -- sh -c 'echo -n $APP_USER' 2>/dev/null)" "app-admin"

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 02..."
kubectl delete pod secret-pod -n apps --ignore-not-found --force --grace-period=0 2>/dev/null || true
kubectl delete secret app-creds -n apps --ignore-not-found 2>/dev/null || true
kubectl delete secret legacy-token -n dev --ignore-not-found 2>/dev/null || true
kubectl delete ns dev apps --ignore-not-found 2>/dev/null || true
rm -f /root/decoded-token.txt
echo "✅ Scenario 02 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
