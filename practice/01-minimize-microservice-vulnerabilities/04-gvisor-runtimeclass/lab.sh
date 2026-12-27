#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# 01-minimize-microservice-vulnerabilities/04-gvisor-runtimeclass - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup
# setup installs gVisor (runsc) and wires the containerd handler. Needs internet + root.

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 04: gVisor runtime..."

# clean reruns
kubectl delete ns sandbox --ignore-not-found --wait=false 2>/dev/null || true
kubectl delete runtimeclass gvisor --ignore-not-found 2>/dev/null || true
rm -f /root/gvisor-dmesg.txt

# 1. install runsc if missing (official gVisor apt repo)
if ! command -v runsc >/dev/null 2>&1; then
  echo "   installing runsc from gvisor.dev apt repo..."
  if ! {
    apt-get update -qq &&
    apt-get install -y -qq apt-transport-https ca-certificates curl gnupg >/dev/null &&
    curl -fsSL https://gvisor.dev/archive.key | gpg --dearmor --yes -o /usr/share/keyrings/gvisor-archive-keyring.gpg &&
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/gvisor-archive-keyring.gpg] https://storage.googleapis.com/gvisor/releases release main" > /etc/apt/sources.list.d/gvisor.list &&
    apt-get update -qq &&
    apt-get install -y -qq runsc >/dev/null
  }; then
    echo "⚠️  runsc install failed (no internet or repo unreachable)."
    echo "   This scenario needs gVisor on the node; skip it on this playground."
    exit 1
  fi
fi

# 2. wire the containerd handler if missing
if ! grep -q 'containerd.runtimes.runsc' /etc/containerd/config.toml; then
  echo "   adding runsc handler to /etc/containerd/config.toml..."
  cat >> /etc/containerd/config.toml <<'EOF'

[plugins."io.containerd.grpc.v1.cri".containerd.runtimes.runsc]
  runtime_type = "io.containerd.runsc.v1"
EOF
  systemctl restart containerd
  sleep 3
fi

# prove the runtime is callable
runsc --version | head -1
systemctl is-active containerd >/dev/null || { echo "❌ containerd not running after restart"; exit 1; }

kubectl create namespace sandbox --dry-run=client -o yaml | kubectl apply -f -

echo ""
echo "✅ Environment ready (runsc installed, handler 'runsc' wired into containerd). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 04 ==="

check "RuntimeClass gvisor handler" "$(jp runtimeclass gvisor -o jsonpath='{.handler}')" "runsc"
check "deployment uses runtimeClassName gvisor" "$(jp deploy untrusted -n sandbox -o jsonpath='{.spec.template.spec.runtimeClassName}')" "gvisor"
check "deployment has 1 ready replica" "$(jp deploy untrusted -n sandbox -o jsonpath='{.status.readyReplicas}')" "1"

DMESG=$(kubectl -n sandbox exec deploy/untrusted -- dmesg 2>/dev/null | grep -im1 gvisor || true)
if [ -n "$DMESG" ]; then
  ok "dmesg inside pod mentions gVisor"
else
  bad "dmesg inside pod mentions gVisor (pod not sandboxed?)"
fi

if [ -f /root/gvisor-dmesg.txt ] && grep -qi gvisor /root/gvisor-dmesg.txt; then
  ok "/root/gvisor-dmesg.txt contains the gVisor proof"
else
  bad "/root/gvisor-dmesg.txt contains the gVisor proof"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 04..."
kubectl delete ns sandbox --ignore-not-found 2>/dev/null || true
kubectl delete runtimeclass gvisor --ignore-not-found 2>/dev/null || true
rm -f /root/gvisor-dmesg.txt
# runsc + containerd handler stay installed: harmless, and reinstalling
# per drill would waste playground minutes.
echo "✅ Scenario 04 cleaned up (runsc left installed on purpose)."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
