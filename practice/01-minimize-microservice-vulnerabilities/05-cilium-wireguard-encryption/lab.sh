#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# 01-minimize-microservice-vulnerabilities/05-cilium-wireguard-encryption - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup
# REQUIRES a Cilium CNI cluster; setup refuses to run anywhere else.

cilium_exec() {
  # agent binary is cilium-dbg on current images, cilium on older ones
  kubectl -n kube-system exec ds/cilium -- cilium-dbg "$@" 2>/dev/null \
    || kubectl -n kube-system exec ds/cilium -- cilium "$@" 2>/dev/null
}

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 05: Cilium WireGuard..."

if ! kubectl -n kube-system get ds cilium >/dev/null 2>&1; then
  echo "❌ This cluster's CNI is not Cilium (no kube-system/cilium DaemonSet)."
  echo "   Run this scenario on a Cilium-based playground; skip it here."
  exit 1
fi

rm -f /root/cilium-encryption.txt

# rerun hygiene: if a previous run (or student) enabled wireguard, turn it off
CUR=$(kubectl -n kube-system get cm cilium-config -o jsonpath='{.data.enable-wireguard}' 2>/dev/null || true)
if [ "$CUR" = "true" ]; then
  echo "   disabling wireguard from a previous run..."
  kubectl -n kube-system patch cm cilium-config --type merge -p '{"data":{"enable-wireguard":"false"}}'
  kubectl -n kube-system rollout restart ds/cilium
  kubectl -n kube-system rollout status ds/cilium --timeout=180s
fi

# prove the planted state: encryption disabled
ENC=$(cilium_exec status 2>/dev/null | grep -i '^Encryption' || true)
echo "   current agent status: ${ENC:-<no encryption line>}"
if echo "$ENC" | grep -qi wireguard; then
  echo "❌ ERROR: encryption already reports WireGuard; setup failed to reset it."
  exit 1
fi

echo ""
echo "✅ Environment ready (Cilium present, encryption disabled). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }

echo "=== Verifying scenario 05 ==="

CFG=$(kubectl -n kube-system get cm cilium-config -o jsonpath='{.data.enable-wireguard}' 2>/dev/null)
if [ "$CFG" = "true" ]; then
  ok "cilium-config enable-wireguard=true"
else
  bad "cilium-config enable-wireguard=true (got: '${CFG:-<none>}')"
fi

DESIRED=$(kubectl -n kube-system get ds cilium -o jsonpath='{.status.desiredNumberScheduled}' 2>/dev/null)
READY=$(kubectl -n kube-system get ds cilium -o jsonpath='{.status.numberReady}' 2>/dev/null)
if [ -n "$DESIRED" ] && [ "$DESIRED" = "$READY" ]; then
  ok "cilium agents ready ($READY/$DESIRED)"
else
  bad "cilium agents ready (got: '${READY:-0}/${DESIRED:-?}')"
fi

ENC=$(cilium_exec status 2>/dev/null | grep -i '^Encryption' || true)
if echo "$ENC" | grep -qi wireguard; then
  ok "agent reports Encryption: Wireguard"
else
  bad "agent reports Encryption: Wireguard (got: '${ENC:-<none>}')"
fi

if [ -f /root/cilium-encryption.txt ] && grep -qi wireguard /root/cilium-encryption.txt; then
  ok "/root/cilium-encryption.txt holds the status line"
else
  bad "/root/cilium-encryption.txt holds the status line"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 05..."
if kubectl -n kube-system get cm cilium-config >/dev/null 2>&1; then
  kubectl -n kube-system patch cm cilium-config --type merge -p '{"data":{"enable-wireguard":"false"}}' 2>/dev/null || true
  kubectl -n kube-system rollout restart ds/cilium 2>/dev/null || true
fi
rm -f /root/cilium-encryption.txt
echo "✅ Scenario 05 cleaned up (wireguard disabled again)."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
