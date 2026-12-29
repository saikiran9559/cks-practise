#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# cluster-hardening/03-apiserver-anonymous-off - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup
# Touches /etc/kubernetes/manifests/kube-apiserver.yaml on the controlplane.

M=/etc/kubernetes/manifests/kube-apiserver.yaml
B=/tmp/kube-apiserver.yaml.cks04-03.orig

wait_apiserver() {
  # wait until the apiserver answers at all (any HTTP code) and kubectl works
  local i code
  for i in $(seq 1 60); do
    code=$(curl -ks -o /dev/null -w '%{http_code}' --max-time 3 https://localhost:6443/livez 2>/dev/null || true)
    if [ "$code" != "000" ] && [ -n "$code" ] && kubectl get --raw='/livez' >/dev/null 2>&1; then
      return 0
    fi
    sleep 3
  done
  return 1
}

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 03: anonymous-friendly apiserver..."
sudo test -f "$M" || { echo "❌ $M not found: run setup ON the controlplane node."; exit 1; }

# restore-first so reruns start from the pristine manifest
if sudo test -f "$B"; then
  sudo cp "$B" "$M"
  sleep 5
fi
sudo cp "$M" "$B"

# plant fault 1: anonymous auth explicitly on
if sudo grep -q -- '--anonymous-auth' "$M"; then
  sudo sed -i 's/--anonymous-auth=.*/--anonymous-auth=true/' "$M"
else
  sudo sed -i '/- kube-apiserver$/a\    - --anonymous-auth=true' "$M"
fi
# plant fault 2: NodeRestriction (the admission plugins flag) removed
sudo sed -i '/--enable-admission-plugins/d' "$M"

echo "⏳ waiting for the apiserver to restart with the planted config (up to 3 min)..."
sleep 15
if ! wait_apiserver; then
  echo "❌ ERROR: apiserver did not come back after planting; restoring backup."
  sudo cp "$B" "$M"
  exit 1
fi

# prove the fault: anonymous request is accepted (200 on /livez)
CODE=$(curl -ks -o /dev/null -w '%{http_code}' https://localhost:6443/livez || true)
if [ "$CODE" != "200" ]; then
  echo "❌ ERROR: expected anonymous /livez to return 200, got '$CODE'. Fault did not land."
  exit 1
fi
if sudo grep -q -- '--enable-admission-plugins' "$M"; then
  echo "❌ ERROR: admission plugins flag still present; fault 2 did not land."
  exit 1
fi

echo ""
echo "📋 Current state: anonymous /livez returns $CODE (should be rejected after your fix)"
echo ""
echo "✅ Environment ready. Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }

echo "=== Verifying scenario 03 ==="
echo "(waiting for the apiserver to settle first...)"
wait_apiserver || true

ANON=$(sudo grep -c -- '--anonymous-auth=false' "$M" 2>/dev/null || true)
check "manifest sets --anonymous-auth=false" "${ANON:-0}" "1"

NR=$(sudo grep -- '--enable-admission-plugins' "$M" 2>/dev/null | grep -c 'NodeRestriction' || true)
check "admission plugins include NodeRestriction" "${NR:-0}" "1"

CODE=$(curl -ks -o /dev/null -w '%{http_code}' --max-time 5 https://localhost:6443/livez 2>/dev/null || true)
check "anonymous /livez rejected with 401" "$CODE" "401"

LIVEZ=$(kubectl get --raw='/livez' 2>/dev/null || true)
check "authenticated /livez reports ok" "$LIVEZ" "ok"

NODE=$(kubectl get node "$(hostname)" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
check "controlplane node Ready" "$NODE" "True"

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 03 (restoring the original manifest)..."
if sudo test -f "$B"; then
  sudo cp "$B" "$M"
  sudo rm -f "$B"
  echo "⏳ waiting for the apiserver to come back..."
  sleep 10
  wait_apiserver || echo "⚠️  apiserver slow to return; check 'crictl ps -a | grep apiserver'"
fi
echo "✅ Scenario 03 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
