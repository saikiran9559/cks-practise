#!/usr/bin/env bash
[ "$(uname -s)" = "Linux" ] && command -v systemctl >/dev/null 2>&1 || { echo "❌ run this on the KillerCoda kubeadm playground (Linux + systemd), not your workstation."; exit 1; }
# 06-system-hardening/03-close-open-ports - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

U1=cks-reportd.service
U2=cks-scratchd.service
P1=1234
P2=5678

_mkunit() { # $1 unit path, $2 port
cat > "$1" <<EOS
[Unit]
Description=$(basename "$1" .service) internal report endpoint

[Service]
ExecStart=/usr/bin/python3 -m http.server $2 --directory /tmp
Restart=always

[Install]
WantedBy=multi-user.target
EOS
}

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 03: rogue listeners, firewall off..."

# reset any previous run
for U in "$U1" "$U2"; do
  systemctl stop "$U" 2>/dev/null || true
  systemctl disable "$U" 2>/dev/null || true
  rm -f "/usr/lib/systemd/system/$U" "/etc/systemd/system/$U"
done
systemctl daemon-reload
pkill -f "http.server $P1" 2>/dev/null || true
pkill -f "http.server $P2" 2>/dev/null || true

command -v ufw >/dev/null 2>&1 || { apt-get update -qq && apt-get install -y -qq ufw; }
ufw --force disable >/dev/null

_mkunit "/usr/lib/systemd/system/$U1" "$P1"
_mkunit "/usr/lib/systemd/system/$U2" "$P2"
systemctl daemon-reload
systemctl enable --now "$U1" "$U2" >/dev/null 2>&1
sleep 2

# prove both listeners are actually up
for P in "$P1" "$P2"; do
  if ! ss -ltn "sport = :$P" 2>/dev/null | grep -q LISTEN; then
    echo "❌ ERROR: nothing listening on tcp/$P; setup failed. Rerun setup."
    exit 1
  fi
done

echo ""
echo "✅ Environment ready (both listeners confirmed). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }

echo "=== Verifying scenario 03 ==="

for P in "$P1" "$P2"; do
  if ss -ltn "sport = :$P" 2>/dev/null | grep -q LISTEN; then
    bad "nothing listens on tcp/$P (something still does)"
  else
    ok "nothing listens on tcp/$P"
  fi
done

for U in "$U1" "$U2"; do
  A=$(systemctl is-active "$U" 2>/dev/null)
  [ "$A" = "active" ] && bad "$U stopped (got: 'active')" || ok "$U stopped ($A)"
  E=$(systemctl is-enabled "$U" 2>/dev/null)
  [ "$E" = "enabled" ] && bad "$U not enabled (got: 'enabled')" || ok "$U not enabled (${E:-removed})"
done

UFWV=$(ufw status verbose 2>/dev/null)
echo "$UFWV" | grep -q '^Status: active' && ok "ufw is active" || bad "ufw is active (got: '$(echo "$UFWV" | head -1)')"
echo "$UFWV" | grep -q 'deny (incoming)'  && ok "default deny incoming"  || bad "default deny incoming not set"
echo "$UFWV" | grep -q 'allow (outgoing)' && ok "default allow outgoing" || bad "default allow outgoing not set"
for P in 22 6443 10250; do
  if ufw status 2>/dev/null | grep -Eq "^${P}/tcp[[:space:]]+ALLOW"; then
    ok "ufw allows ${P}/tcp"
  else
    bad "ufw allows ${P}/tcp (rule missing)"
  fi
done

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 03..."
ufw --force disable >/dev/null 2>&1 || true
ufw --force reset >/dev/null 2>&1 || true
for U in "$U1" "$U2"; do
  systemctl stop "$U" 2>/dev/null || true
  systemctl disable "$U" 2>/dev/null || true
  rm -f "/usr/lib/systemd/system/$U" "/etc/systemd/system/$U" || true
done
systemctl daemon-reload || true
pkill -f "http.server $P1" 2>/dev/null || true
pkill -f "http.server $P2" 2>/dev/null || true
echo "✅ Scenario 03 cleaned up (ufw disabled and reset)."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
