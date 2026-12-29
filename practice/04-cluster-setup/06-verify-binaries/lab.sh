#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# 04-cluster-setup/06-verify-binaries - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

ANSWER_MARKER=/tmp/.cks06-06-answer
BIN_DIR=/opt/binaries

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 06: tampered binary hunt..."
[ "$(id -u)" = 0 ] || { echo "❌ run as root on the controlplane"; exit 1; }

rm -rf "$BIN_DIR" /root/tampered.txt "$ANSWER_MARKER"
mkdir -p "$BIN_DIR"

# use the node's own binaries as the "vendor originals": offline-safe
for b in kubeadm kubectl kubelet; do
  SRC=$(command -v "$b") || { echo "❌ $b not found on this node"; exit 1; }
  cp "$SRC" "$BIN_DIR/$b"
done

# vendor checksums are computed from the PRISTINE copies
( cd "$BIN_DIR" && sha256sum kubeadm kubectl kubelet > checksums.sha256 )

# pick the victim pseudo-randomly so answers are not memorizable
VICTIMS=(kubeadm kubectl kubelet)
VICTIM=${VICTIMS[$((RANDOM % 3))]}
printf '\x00' >> "$BIN_DIR/$VICTIM"
echo "$VICTIM" > "$ANSWER_MARKER"

# prove the fault: exactly one FAILED line
FAILED_COUNT=$(cd "$BIN_DIR" && sha256sum --check checksums.sha256 2>/dev/null | grep -c 'FAILED' || true)
if [ "$FAILED_COUNT" != "1" ]; then
  echo "❌ ERROR: expected exactly 1 checksum mismatch, found $FAILED_COUNT"; exit 1
fi

echo ""
echo "📋 Staged files:"
ls -l "$BIN_DIR"
echo ""
echo "✅ Environment ready (one binary confirmed tampered). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }

echo "=== Verifying scenario 06 ==="

WANT=$(cat "$ANSWER_MARKER" 2>/dev/null)
if [ -z "$WANT" ]; then
  bad "setup marker missing; rerun bash lab.sh setup"
else
  GOT=$(tr -d '[:space:]' < /root/tampered.txt 2>/dev/null)
  if [ "$GOT" = "$WANT" ]; then
    ok "/root/tampered.txt names the tampered binary ($WANT)"
  else
    bad "/root/tampered.txt names the tampered binary (got: '${GOT:-<none>}', want: '$WANT')"
  fi

  # the evidence must be intact: still exactly one mismatch, same file
  FAILED_FILE=$(cd "$BIN_DIR" 2>/dev/null && sha256sum --check checksums.sha256 2>/dev/null | awk -F: '/FAILED/{print $1}' | head -1)
  if [ "$FAILED_FILE" = "$WANT" ]; then
    ok "staged binaries unmodified (mismatch still present on $WANT)"
  else
    bad "staged binaries unmodified (mismatching file now: '${FAILED_FILE:-<none>}'; files were altered)"
  fi
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 06..."
rm -rf "$BIN_DIR" /root/tampered.txt "$ANSWER_MARKER" || true
echo "✅ Scenario 06 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
