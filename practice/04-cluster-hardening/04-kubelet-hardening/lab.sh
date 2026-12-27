#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# cluster-hardening/04-kubelet-hardening - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup
# Touches /var/lib/kubelet/config.yaml on the controlplane and restarts kubelet.

C=/var/lib/kubelet/config.yaml
B=/tmp/kubelet-config.yaml.cks04-04.orig

wait_port_10250() {
  local i code
  for i in $(seq 1 30); do
    code=$(curl -ks -o /dev/null -w '%{http_code}' --max-time 3 https://localhost:10250/pods 2>/dev/null || true)
    [ "$code" != "000" ] && [ -n "$code" ] && return 0
    sleep 2
  done
  return 1
}

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 04: wide-open kubelet..."
sudo test -f "$C" || { echo "❌ $C not found: run setup ON the controlplane node."; exit 1; }

# restore-first so reruns start pristine
if sudo test -f "$B"; then
  sudo cp "$B" "$C"
fi
sudo cp "$C" "$B"

# plant: anonymous on, AlwaysAllow, read-only port open
sudo sed -i '/anonymous:/,/enabled:/ s/enabled: false/enabled: true/' "$C"
sudo sed -i 's/^\(\s*mode:\s*\)Webhook/\1AlwaysAllow/' "$C"
if sudo grep -q '^readOnlyPort:' "$C"; then
  sudo sed -i 's/^readOnlyPort:.*/readOnlyPort: 10255/' "$C"
else
  echo 'readOnlyPort: 10255' | sudo tee -a "$C" >/dev/null
fi

sudo systemctl restart kubelet
echo "⏳ waiting for the kubelet to come back with the planted config..."
sleep 5
wait_port_10250 || { echo "❌ ERROR: kubelet port 10250 not answering; restoring backup."; sudo cp "$B" "$C"; sudo systemctl restart kubelet; exit 1; }

# prove both faults
RO=$(curl -s --max-time 3 http://localhost:10255/pods 2>/dev/null | head -c 20 || true)
if ! echo "$RO" | grep -q 'PodList'; then
  echo "❌ ERROR: read-only port 10255 not serving pods; fault did not land."
  exit 1
fi
CODE=$(curl -ks -o /dev/null -w '%{http_code}' --max-time 3 https://localhost:10250/pods || true)
if [ "$CODE" != "200" ]; then
  echo "❌ ERROR: expected anonymous 10250/pods to return 200, got '$CODE'."
  exit 1
fi

echo ""
echo "📋 Current state: 10255 serves pod specs with no auth, 10250 answers anonymous requests with $CODE."
echo ""
echo "✅ Environment ready. Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }

echo "=== Verifying scenario 04 ==="
echo "(waiting for the kubelet to settle first...)"
wait_port_10250 || true

ANON=$(sudo awk '/anonymous:/{f=1} f&&/enabled:/{print $2; exit}' "$C" 2>/dev/null || true)
check "authentication.anonymous.enabled false" "$ANON" "false"

MODE=$(sudo awk '/^authorization:/{f=1} f&&/mode:/{print $2; exit}' "$C" 2>/dev/null || true)
check "authorization.mode Webhook" "$MODE" "Webhook"

ROP=$(sudo awk '/^readOnlyPort:/{print $2}' "$C" 2>/dev/null || true)
if [ -z "$ROP" ] || [ "$ROP" = "0" ]; then
  ok "readOnlyPort disabled (value: '${ROP:-absent}')"
else
  bad "readOnlyPort still set (got: '$ROP', want: '0' or absent)"
fi

ROCODE=$(curl -s -o /dev/null -w '%{http_code}' --max-time 3 http://localhost:10255/pods 2>/dev/null || true)
check "port 10255 refuses connections" "$ROCODE" "000"

CODE=$(curl -ks -o /dev/null -w '%{http_code}' --max-time 5 https://localhost:10250/pods 2>/dev/null || true)
check "anonymous 10250/pods rejected with 401" "$CODE" "401"

NODE=$(kubectl get node "$(hostname)" -o jsonpath='{.status.conditions[?(@.type=="Ready")].status}' 2>/dev/null || true)
check "node Ready" "$NODE" "True"

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 04 (restoring kubelet config)..."
if sudo test -f "$B"; then
  sudo cp "$B" "$C"
  sudo rm -f "$B"
  sudo systemctl restart kubelet
  sleep 5
  wait_port_10250 || echo "⚠️  kubelet slow to return; check 'systemctl status kubelet'"
fi
echo "✅ Scenario 04 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
