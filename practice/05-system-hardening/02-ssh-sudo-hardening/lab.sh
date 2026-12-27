#!/usr/bin/env bash
[ "$(uname -s)" = "Linux" ] && command -v systemctl >/dev/null 2>&1 || { echo "❌ run this on the KillerCoda kubeadm playground (Linux + systemd), not your workstation."; exit 1; }
# 05-system-hardening/02-ssh-sudo-hardening - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

BACKUP=/tmp/.cks-0502-ssh-backup.tgz
DROPIN=/etc/ssh/sshd_config.d/99-lab-relaxed.conf
SUDOFILE=/etc/sudoers.d/devuser

_restart_sshd() { systemctl restart ssh 2>/dev/null || systemctl restart sshd; }

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 02: relaxed ssh + sudo..."

# first run: snapshot pristine ssh config; reruns: restore it first
if [ -f "$BACKUP" ]; then
  tar xzf "$BACKUP" -C / 2>/dev/null || true
else
  tar czf "$BACKUP" /etc/ssh/sshd_config /etc/ssh/sshd_config.d 2>/dev/null
fi
rm -f "$DROPIN" "$SUDOFILE"

id -u devuser >/dev/null 2>&1 || useradd -m -s /bin/bash devuser

# the over-broad sudo grant to be reduced
echo 'devuser ALL=(ALL) NOPASSWD:ALL' > "$SUDOFILE"
chmod 440 "$SUDOFILE"

# relaxed sshd settings in a drop-in: Include sits at the TOP of
# sshd_config and sshd takes the FIRST value it sees, so this wins
mkdir -p /etc/ssh/sshd_config.d
cat > "$DROPIN" <<'EOS'
PermitRootLogin yes
PasswordAuthentication yes
EOS
_restart_sshd
sleep 1

# prove the fault: effective config must show the relaxed values
PRL=$(sshd -T 2>/dev/null | awk '$1=="permitrootlogin"{print $2}')
PWA=$(sshd -T 2>/dev/null | awk '$1=="passwordauthentication"{print $2}')
if [ "$PRL" != "yes" ] || [ "$PWA" != "yes" ]; then
  echo "❌ ERROR: effective sshd config is permitrootlogin=$PRL passwordauthentication=$PWA, expected yes/yes. Setup failed."
  exit 1
fi

echo ""
echo "✅ Environment ready (relaxed sshd config confirmed). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }

echo "=== Verifying scenario 02 ==="

check "effective permitrootlogin" \
  "$(sshd -T 2>/dev/null | awk '$1=="permitrootlogin"{print $2}')" "no"
check "effective passwordauthentication" \
  "$(sshd -T 2>/dev/null | awk '$1=="passwordauthentication"{print $2}')" "no"

SSHACT=$(systemctl is-active ssh 2>/dev/null); [ "$SSHACT" = "active" ] || SSHACT=$(systemctl is-active sshd 2>/dev/null)
check "ssh service active" "$SSHACT" "active"

SUDOOUT=$(sudo -l -U devuser 2>/dev/null)
if echo "$SUDOOUT" | grep -q 'systemctl restart kubelet'; then
  ok "devuser may run systemctl restart kubelet"
else
  bad "devuser may run systemctl restart kubelet (rule not found in 'sudo -l -U devuser')"
fi
if echo "$SUDOOUT" | grep -Eq 'ALL[[:space:]]*$'; then
  bad "devuser sudo restricted (a rule still ends in ALL: unrestricted)"
else
  ok "devuser sudo restricted (no ALL command rule)"
fi

SHELL_=$(getent passwd devuser | cut -d: -f7)
case "$SHELL_" in
  */nologin|*/false|"") bad "devuser keeps a login shell (got: '${SHELL_:-<none>}')" ;;
  *) ok "devuser keeps a login shell ($SHELL_)" ;;
esac

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 02..."
rm -f "$DROPIN" "$SUDOFILE" || true
if [ -f "$BACKUP" ]; then tar xzf "$BACKUP" -C / 2>/dev/null || true; rm -f "$BACKUP" || true; fi
_restart_sshd 2>/dev/null || true
pkill -u devuser 2>/dev/null || true
userdel -r devuser 2>/dev/null || true
echo "✅ Scenario 02 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
