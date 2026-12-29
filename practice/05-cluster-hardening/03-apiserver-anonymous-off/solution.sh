#!/usr/bin/env bash
set -euo pipefail
# Solution 03: disable anonymous auth, enable NodeRestriction
#
# Diagnosis path:
#   curl -ks -o /dev/null -w '%{http_code}\n' https://localhost:6443/livez
#     -> 200 with no credentials: anonymous auth is accepting requests
#   sudo grep -E 'anonymous|admission' /etc/kubernetes/manifests/kube-apiserver.yaml
#     -> --anonymous-auth=true present, --enable-admission-plugins missing
#   Both are flags in the static pod manifest; editing it makes kubelet
#   restart the apiserver (expect ~30-60s of downtime).
#   Docs search term: "kube-apiserver" (the flag reference page).

M=/etc/kubernetes/manifests/kube-apiserver.yaml

# fix 1: flip anonymous auth off (must be explicit; removing the flag
# would fall back to the DEFAULT, which is true)
sudo sed -i 's/--anonymous-auth=true/--anonymous-auth=false/' "$M"

# fix 2: re-add the admission plugins flag with NodeRestriction
if ! sudo grep -q -- '--enable-admission-plugins' "$M"; then
  sudo sed -i '/- kube-apiserver$/a\    - --enable-admission-plugins=NodeRestriction' "$M"
fi

# wait until the restarted apiserver proves the fix: anonymous gets 401.
# 401 can only come from the NEW process; the old config returned 200.
echo "waiting for the apiserver to restart..."
for i in $(seq 1 60); do
  CODE=$(curl -ks -o /dev/null -w '%{http_code}' --max-time 3 https://localhost:6443/livez 2>/dev/null || true)
  [ "$CODE" = "401" ] && break
  sleep 3
done
echo "anonymous /livez now returns: $CODE"

kubectl get nodes

echo "done; run: bash lab.sh verify"
