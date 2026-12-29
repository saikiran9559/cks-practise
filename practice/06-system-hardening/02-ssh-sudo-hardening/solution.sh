#!/usr/bin/env bash
# Solution 02: harden sshd and reduce devuser sudo
#
# Diagnosis path:
#   sshd -T | grep -Ei 'permitrootlogin|passwordauthentication'
#     -> both 'yes': these are the EFFECTIVE values sshd runs with.
#   grep -r -iE 'permitrootlogin|passwordauthentication' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/
#     -> the values come from /etc/ssh/sshd_config.d/99-lab-relaxed.conf.
#        Ubuntu's sshd_config has 'Include /etc/ssh/sshd_config.d/*.conf'
#        on its FIRST lines, and sshd honors the FIRST occurrence of a
#        keyword: a drop-in beats anything you write lower in the main
#        file. Editing only /etc/ssh/sshd_config changes nothing here.
#   sudo -l -U devuser
#     -> (ALL) NOPASSWD: ALL, granted by /etc/sudoers.d/devuser.
set -euo pipefail

# 1. fix the drop-in itself (deleting it would also work, but being
#    explicit survives other drop-ins appearing later)
cat > /etc/ssh/sshd_config.d/99-lab-relaxed.conf <<'EOF'
PermitRootLogin no
PasswordAuthentication no
EOF
sshd -t                      # syntax check BEFORE restarting: a broken
                             # config kills sshd and locks you out
systemctl restart ssh 2>/dev/null || systemctl restart sshd
sshd -T | grep -Ei 'permitrootlogin|passwordauthentication'

# 2. reduce the sudo grant to the single command, passwordless
cat > /etc/sudoers.d/devuser <<'EOF'
devuser ALL=(root) NOPASSWD: /usr/bin/systemctl restart kubelet
EOF
chmod 440 /etc/sudoers.d/devuser
visudo -cf /etc/sudoers.d/devuser   # validate; a syntax error in any
                                    # sudoers file can break ALL sudo
sudo -l -U devuser

echo "done; run: bash lab.sh verify"
