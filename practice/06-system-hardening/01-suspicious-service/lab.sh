#!/usr/bin/env bash
[ "$(uname -s)" = "Linux" ] && command -v systemctl >/dev/null 2>&1 || { echo "❌ run this on the KillerCoda kubeadm playground (Linux + systemd), not your workstation."; exit 1; }
# 06-system-hardening/01-suspicious-service - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

UNIT=kdevtmpfsi.service
BIN=/usr/local/bin/kdevtmpfsi
UNITFILE=/usr/lib/systemd/system/$UNIT
PORT=61337

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 01: suspicious service..."

# reset any previous run
systemctl unmask "$UNIT" 2>/dev/null || true
systemctl stop "$UNIT" 2>/dev/null || true
systemctl disable "$UNIT" 2>/dev/null || true
rm -f "$UNITFILE" "/etc/systemd/system/$UNIT" "$BIN"
systemctl daemon-reload
pkill -f "http.server $PORT" 2>/dev/null || true
rm -rf /opt/course/05-01
mkdir -p /opt/course/05-01

# harmless stand-in for a miner: serves an empty dir on localhost only
cat > "$BIN" <<'EOS'
#!/bin/bash
exec python3 -m http.server 61337 --bind 127.0.0.1 --directory /tmp
EOS
chmod +x "$BIN"

cat > "$UNITFILE" <<EOS
[Unit]
Description=kernel device tmpfs integrity service

[Service]
ExecStart=$BIN
Restart=always

[Install]
WantedBy=multi-user.target
EOS

systemctl daemon-reload
systemctl enable --now "$UNIT" >/dev/null 2>&1
sleep 2

# prove the planted listener is actually up before calling it ready
if ! ss -ltn "sport = :$PORT" 2>/dev/null | grep -q LISTEN; then
  echo "❌ ERROR: nothing is listening on tcp/$PORT; setup failed. Check 'systemctl status $UNIT' and rerun setup."
  exit 1
fi

echo ""
echo "✅ Environment ready (listener confirmed on tcp/$PORT). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }

echo "=== Verifying scenario 01 ==="

if ss -ltn "sport = :$PORT" 2>/dev/null | grep -q LISTEN; then
  bad "nothing listens on tcp/$PORT (something still does)"
else
  ok "nothing listens on tcp/$PORT"
fi

ACTIVE=$(systemctl is-active "$UNIT" 2>/dev/null)
if [ "$ACTIVE" = "active" ]; then
  bad "unit $UNIT stopped (got: 'active')"
else
  ok "unit $UNIT stopped ($ACTIVE)"
fi

check "unit $UNIT is masked" "$(systemctl is-enabled "$UNIT" 2>/dev/null)" "masked"

if [ -e "$BIN" ]; then
  bad "executable $BIN removed (still on disk)"
else
  ok "executable $BIN removed"
fi

check "unit name recorded in /opt/course/05-01/unit.txt" \
  "$(tr -d '[:space:]' < /opt/course/05-01/unit.txt 2>/dev/null)" "$UNIT"

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 01..."
systemctl unmask "$UNIT" 2>/dev/null || true
systemctl stop "$UNIT" 2>/dev/null || true
systemctl disable "$UNIT" 2>/dev/null || true
rm -f "$UNITFILE" "/etc/systemd/system/$UNIT" "$BIN" || true
systemctl daemon-reload || true
pkill -f "http.server $PORT" 2>/dev/null || true
rm -rf /opt/course/05-01 || true
echo "✅ Scenario 01 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
