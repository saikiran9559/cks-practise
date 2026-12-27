#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# supply-chain-security/05-kubesec-manifest-fix - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

NS=hardened
MF=/opt/labs/supply/insecure-pod.yaml
KUBESEC_VER=v2.14.2

install_kubesec() {
  command -v kubesec >/dev/null 2>&1 && return 0
  echo "📦 installing kubesec $KUBESEC_VER..."
  if curl -sfL -o /tmp/kubesec.tgz \
      "https://github.com/controlplaneio/kubesec/releases/download/${KUBESEC_VER}/kubesec_linux_amd64.tar.gz" \
      && sudo tar -xzf /tmp/kubesec.tgz -C /usr/local/bin kubesec 2>/dev/null; then
    rm -f /tmp/kubesec.tgz
  else
    echo "⚠️  binary download failed; installing HTTP-API fallback wrapper"
    sudo tee /usr/local/bin/kubesec >/dev/null <<'WRAP'
#!/bin/sh
# kubesec fallback: posts the manifest to the hosted scanner
[ "$1" = "scan" ] && shift
curl -sSX POST --data-binary @"$1" https://v2.kubesec.io/scan
WRAP
    sudo chmod +x /usr/local/bin/kubesec
  fi
  command -v kubesec >/dev/null 2>&1 || { echo "❌ kubesec unavailable"; exit 1; }
}

install_jq() {
  command -v jq >/dev/null 2>&1 && return 0
  sudo apt-get update -qq && sudo apt-get install -y -qq jq
}

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 05: kubesec manifest fix..."

install_kubesec
install_jq

kubectl create namespace $NS --dry-run=client -o yaml | kubectl apply -f -
kubectl -n $NS delete pod hardened-app --ignore-not-found --force --grace-period=0 2>/dev/null || true

sudo mkdir -p /opt/labs/supply
sudo tee "$MF" >/dev/null <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: hardened-app
  namespace: hardened
spec:
  hostPID: true
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh", "-c", "sleep 1d"]
    securityContext:
      privileged: true
YAML
sudo chmod 666 "$MF"

# prove the fault: the file must scan BELOW the pass bar right now
SCORE=$(kubesec scan "$MF" 2>/dev/null | jq -r '.[0].score // empty')
CRIT=$(kubesec scan "$MF" 2>/dev/null | jq -r '(.[0].scoring.critical // []) | length')
if [ -z "$SCORE" ]; then
  echo "❌ setup failed: kubesec produced no score; check network/binary"; exit 1
fi
if [ "${CRIT:-0}" -eq 0 ]; then
  echo "❌ setup failed: planted manifest has no critical findings"; exit 1
fi

echo ""
echo "📋 Starting point: score=$SCORE, critical findings=$CRIT"
echo ""
echo "✅ Environment ready. Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 05 ==="

if [ -f "$MF" ]; then
  OUT=$(kubesec scan "$MF" 2>/dev/null)
  SCORE=$(echo "$OUT" | jq -r '.[0].score // empty')
  CRIT=$(echo "$OUT" | jq -r '(.[0].scoring.critical // []) | length')
  if [ -n "$SCORE" ] && [ "$SCORE" -ge 5 ] 2>/dev/null; then
    ok "kubesec score >= 5 (got: $SCORE)"
  else
    bad "kubesec score >= 5 (got: '${SCORE:-<no output>}')"
  fi
  if [ "${CRIT:-1}" -eq 0 ]; then
    ok "zero critical findings"
  else
    bad "zero critical findings (got: $CRIT: $(echo "$OUT" | jq -rc '[.[0].scoring.critical[].selector] // []'))"
  fi
else
  bad "manifest still at $MF (file missing)"
fi

PHASE=$(jp pod hardened-app -n $NS -o jsonpath='{.status.phase}')
[ "$PHASE" = "Running" ] && ok "pod hardened-app Running in $NS" \
  || bad "pod hardened-app Running in $NS (got: '${PHASE:-<absent>}')"

IMG=$(jp pod hardened-app -n $NS -o jsonpath='{.spec.containers[0].image}')
[ "$IMG" = "busybox:1.36" ] && ok "image unchanged (busybox:1.36)" \
  || bad "image unchanged (got: '${IMG:-<absent>}')"

PRIV=$(jp pod hardened-app -n $NS -o jsonpath='{.spec.containers[0].securityContext.privileged}')
[ "$PRIV" != "true" ] && ok "pod not privileged" || bad "pod not privileged (privileged: true still set)"

HP=$(jp pod hardened-app -n $NS -o jsonpath='{.spec.hostPID}')
[ "$HP" != "true" ] && ok "hostPID removed" || bad "hostPID removed (still true)"

RNR=$(jp pod hardened-app -n $NS -o jsonpath='{.spec.containers[0].securityContext.runAsNonRoot}{.spec.securityContext.runAsNonRoot}')
echo "$RNR" | grep -q true && ok "runAsNonRoot true on the running pod" \
  || bad "runAsNonRoot true on the running pod (got: '${RNR:-<unset>}')"

ROFS=$(jp pod hardened-app -n $NS -o jsonpath='{.spec.containers[0].securityContext.readOnlyRootFilesystem}')
[ "$ROFS" = "true" ] && ok "readOnlyRootFilesystem true on the running pod" \
  || bad "readOnlyRootFilesystem true on the running pod (got: '${ROFS:-<unset>}')"

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 05..."
kubectl delete namespace $NS --ignore-not-found 2>/dev/null || true
sudo rm -rf /opt/labs/supply
echo "✅ Scenario 05 cleaned up (kubesec left installed)."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
