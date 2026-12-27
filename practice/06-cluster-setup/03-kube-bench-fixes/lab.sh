#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# 06-cluster-setup/03-kube-bench-fixes - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup
# Run as root on the controlplane node.

APISERVER_MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml
KUBELET_CONFIG=/var/lib/kubelet/config.yaml
API_BACKUP=/tmp/cks06-03-kube-apiserver.yaml.orig
KUBELET_BACKUP=/tmp/cks06-03-kubelet-config.yaml.orig

wait_apiserver() {
  for _ in $(seq 1 60); do
    [ "$(kubectl get --raw=/readyz 2>/dev/null)" = "ok" ] && return 0
    sleep 3
  done
  return 1
}

install_kube_bench() {
  command -v kube-bench >/dev/null 2>&1 && return 0
  echo "   installing kube-bench..."
  local ver
  ver=$(curl -fsSL https://api.github.com/repos/aquasecurity/kube-bench/releases/latest 2>/dev/null \
        | grep -oE '"tag_name": *"v[0-9.]+"' | grep -oE '[0-9.]+' | head -1)
  ver=${ver:-0.9.4}
  curl -fsSL -o /tmp/kube-bench.deb \
    "https://github.com/aquasecurity/kube-bench/releases/download/v${ver}/kube-bench_${ver}_linux_amd64.deb"
  dpkg -i /tmp/kube-bench.deb >/dev/null
}

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 03: planted CIS failures..."
[ "$(id -u)" = 0 ] || { echo "❌ run as root on the controlplane"; exit 1; }

install_kube_bench

# restore pristine state first so reruns reset cleanly
[ -f "$API_BACKUP" ] && cp "$API_BACKUP" "$APISERVER_MANIFEST" && sleep 5
[ -f "$KUBELET_BACKUP" ] && cp "$KUBELET_BACKUP" "$KUBELET_CONFIG" && systemctl restart kubelet
wait_apiserver || { echo "❌ apiserver did not come back after restore"; exit 1; }

cp "$APISERVER_MANIFEST" "$API_BACKUP"
cp "$KUBELET_CONFIG" "$KUBELET_BACKUP"

# plant 1: apiserver --profiling=true (and drop any existing profiling flag)
sed -i '/--profiling/d' "$APISERVER_MANIFEST"
sed -i '/- kube-apiserver/a\    - --profiling=true' "$APISERVER_MANIFEST"

# plant 2: kubelet authorization mode AlwaysAllow
sed -i 's/^\(\s*\)mode: Webhook/\1mode: AlwaysAllow/' "$KUBELET_CONFIG"
systemctl restart kubelet

echo "   waiting for apiserver to restart with the planted flag..."
sleep 10
wait_apiserver || { echo "❌ apiserver did not come back; check $APISERVER_MANIFEST"; exit 1; }

# prove both faults are visible to kube-bench
if ! kube-bench run --targets=master 2>/dev/null | grep -E '^\[FAIL\] 1\.2\.[0-9]+ .*--profiling' >/dev/null; then
  echo "❌ ERROR: kube-bench does not report the --profiling failure"; exit 1
fi
if ! kube-bench run --targets=node 2>/dev/null | grep -E '^\[FAIL\] 4\.2\.[0-9]+ .*--authorization-mode' >/dev/null; then
  echo "❌ ERROR: kube-bench does not report the --authorization-mode failure"; exit 1
fi

echo ""
echo "✅ Environment ready (both CIS failures confirmed by kube-bench). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }

echo "=== Verifying scenario 03 (runs kube-bench twice, ~20s) ==="

MASTER_OUT=$(kube-bench run --targets=master 2>/dev/null || true)
NODE_OUT=$(kube-bench run --targets=node 2>/dev/null || true)

if echo "$MASTER_OUT" | grep -E '^\[PASS\] 1\.2\.[0-9]+ .*--profiling' >/dev/null; then
  ok "apiserver --profiling check is PASS"
else
  GOT=$(echo "$MASTER_OUT" | grep -E '^\[....\] 1\.2\.[0-9]+ .*--profiling' | head -1)
  bad "apiserver --profiling check is PASS (got: '${GOT:-no line found}')"
fi

if echo "$NODE_OUT" | grep -E '^\[PASS\] 4\.2\.[0-9]+ .*--authorization-mode' >/dev/null; then
  ok "kubelet --authorization-mode check is PASS"
else
  GOT=$(echo "$NODE_OUT" | grep -E '^\[....\] 4\.2\.[0-9]+ .*--authorization-mode' | head -1)
  bad "kubelet --authorization-mode check is PASS (got: '${GOT:-no line found}')"
fi

grep -q 'mode: Webhook' "$KUBELET_CONFIG" \
  && ok "kubelet config uses Webhook authorization" \
  || bad "kubelet config uses Webhook authorization (got: '$(grep -E '^\s*mode:' "$KUBELET_CONFIG" | head -1 | tr -d ' ')')"

[ "$(kubectl get --raw=/readyz 2>/dev/null)" = "ok" ] \
  && ok "apiserver /readyz is ok" || bad "apiserver /readyz is ok (not responding)"

NODESTATE=$(kubectl get nodes --no-headers 2>/dev/null | awk '{print $2}' | sort -u | tr '\n' ' ')
case "$NODESTATE" in
  "Ready "*|"Ready") ok "all nodes Ready" ;;
  *) bad "all nodes Ready (got: '${NODESTATE:-<none>}')" ;;
esac

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 03..."
if [ -f "$API_BACKUP" ]; then
  cp "$API_BACKUP" "$APISERVER_MANIFEST" || true
  rm -f "$API_BACKUP" || true
fi
if [ -f "$KUBELET_BACKUP" ]; then
  cp "$KUBELET_BACKUP" "$KUBELET_CONFIG" || true
  rm -f "$KUBELET_BACKUP" || true
fi
systemctl restart kubelet 2>/dev/null || true
wait_apiserver || echo "⚠️  apiserver still restarting; give it a minute"
echo "✅ Scenario 03 cleaned up (original manifests restored)."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
