#!/usr/bin/env bash
# Solution 01: Unknown listener on tcp/61337
#
# Diagnosis path:
#   ss -ltnp 'sport = :61337'
#     -> shows LISTEN on 127.0.0.1:61337 with users:(("python3",pid=NNN,...))
#        The process NAME (python3) is not the service name; follow the pid.
#   systemctl status NNN
#     -> systemd resolves a pid to its owning unit: kdevtmpfsi.service
#   systemctl cat kdevtmpfsi.service
#     -> the ExecStart line names the executable to delete:
#        /usr/local/bin/kdevtmpfsi
#
# Order matters: read ExecStart BEFORE masking/removing, and write the
# answer file BEFORE deleting evidence; graders read the file, not your
# shell history.
set -euo pipefail

PID=$(ss -ltnp 'sport = :61337' | grep -oE 'pid=[0-9]+' | head -1 | cut -d= -f2)
UNIT=$(systemctl status "$PID" 2>/dev/null | head -1 | awk '{print $2}')
echo "listener pid=$PID unit=$UNIT"

# record the answer first
mkdir -p /opt/course/05-01
echo "$UNIT" > /opt/course/05-01/unit.txt

# find the executable from the unit definition
EXE=$(systemctl cat "$UNIT" | awk -F= '/^ExecStart=/{print $2}' | awk '{print $1}')
echo "executable: $EXE"

# stop now, never on boot, never startable again
systemctl stop "$UNIT"
systemctl disable "$UNIT"
# mask works here because the unit file lives in /usr/lib/systemd/system;
# a unit file directly in /etc/systemd/system must be deleted before
# masking (mask places its /dev/null symlink in /etc/systemd/system)
systemctl mask "$UNIT"

rm -f "$EXE"

echo "done; run: bash lab.sh verify"
