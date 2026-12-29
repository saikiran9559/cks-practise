#!/usr/bin/env bash
set -euo pipefail
# Solution 04: kubelet hardening
#
# Diagnosis path:
#   curl -s http://localhost:10255/pods | head
#     -> full PodList with zero auth: the legacy read-only port is open
#   curl -ks https://localhost:10250/pods | head
#     -> also a PodList: anonymous requests are both authenticated
#        (anonymous.enabled=true) and authorized (mode=AlwaysAllow)
#   sudo grep -nA2 -E 'anonymous|authorization|readOnlyPort' /var/lib/kubelet/config.yaml
#     -> shows all three planted values.
#   Docs search term: "kubelet configuration file".

C=/var/lib/kubelet/config.yaml

# 1. anonymous off: the first 'enabled:' after 'anonymous:' is the one
#    (the webhook block below it has its own 'enabled: true' that must stay)
sudo sed -i '/anonymous:/,/enabled:/ s/enabled: true/enabled: false/' "$C"

# 2. authorization back to Webhook (every request checked via SubjectAccessReview)
sudo sed -i 's/^\(\s*mode:\s*\)AlwaysAllow/\1Webhook/' "$C"

# 3. read-only port off; 0 means disabled (also the kubelet DEFAULT)
sudo sed -i 's/^readOnlyPort:.*/readOnlyPort: 0/' "$C"

# config file changes do nothing until the kubelet restarts
sudo systemctl restart kubelet

# prove the fix: 10255 dead, 10250 answers 401 to anonymous
sleep 5
for i in $(seq 1 20); do
  CODE=$(curl -ks -o /dev/null -w '%{http_code}' --max-time 3 https://localhost:10250/pods 2>/dev/null || true)
  [ "$CODE" = "401" ] && break
  sleep 2
done
echo "anonymous 10250/pods now returns: $CODE (want 401)"
curl -s --max-time 3 http://localhost:10255/pods || echo "10255 refused (good)"

kubectl get node "$(hostname)"

echo "done; run: bash lab.sh verify"
