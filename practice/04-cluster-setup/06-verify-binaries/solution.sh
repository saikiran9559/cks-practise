#!/usr/bin/env bash
set -euo pipefail
# Solution 06: find the tampered binary by checksum
#
# Thinking path:
# 1. The checksum list is in standard sha256sum format, so the whole
#    verification is ONE command run in the right directory:
#    sha256sum --check checksums.sha256
#    Output: "kubeadm: OK" per good file, "<name>: FAILED" for the bad
#    one.
# 2. Never run a suspect binary (even --version executes it); the hash
#    is the only trustworthy signal.
# 3. The grader wants only the bare filename in /root/tampered.txt.

cd /opt/binaries
sha256sum --check checksums.sha256 || true   # FAILED line expected; do not abort

BAD=$(sha256sum --check checksums.sha256 2>/dev/null | awk -F: '/FAILED/{print $1}' | head -1)
echo "tampered binary: $BAD"

printf '%s' "$BAD" > /root/tampered.txt

echo "done; run: bash lab.sh verify"
