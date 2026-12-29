#!/usr/bin/env bash
# Solution 03: stop rogue listeners, then raise the host firewall
#
# Diagnosis path:
#   ss -ltnp 'sport = :1234'   and   ss -ltnp 'sport = :5678'
#     -> each shows a python3 pid behind the port
#   systemctl status <pid>
#     -> resolves to cks-reportd.service / cks-scratchd.service
#
# Order of operations for the firewall part: write EVERY allow rule
# (especially 22/tcp) before 'ufw enable'. Enabling with default deny
# and no 22 rule kills a real ssh session instantly.
set -euo pipefail

for P in 1234 5678; do
  PID=$(ss -ltnp "sport = :$P" | grep -oE 'pid=[0-9]+' | head -1 | cut -d= -f2)
  UNIT=$(systemctl status "$PID" 2>/dev/null | head -1 | awk '{print $2}')
  echo "port $P -> pid $PID -> $UNIT"
  systemctl disable --now "$UNIT"      # stop + remove from boot in one step
done

# firewall: defaults first, then allows, THEN enable
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp          # ssh: rule must exist BEFORE enable
ufw allow 6443/tcp        # kube-apiserver
ufw allow 10250/tcp       # kubelet (apiserver -> kubelet traffic)
ufw --force enable        # --force skips the interactive y/N prompt

ufw status verbose

echo "done; run: bash lab.sh verify"
