#!/usr/bin/env bash
set -euo pipefail
# Solution 03: remediate the two planted CIS findings
#
# Diagnosis path:
# 1. kube-bench run --targets=master   -> [FAIL] 1.2.x "--profiling
#    argument is set to false". The remediation text under the summary
#    names the file (kube-apiserver.yaml) and the exact flag to add.
# 2. kube-bench run --targets=node     -> [FAIL] 4.2.x
#    "--authorization-mode is not set to AlwaysAllow"; remediation
#    points at /var/lib/kubelet/config.yaml authorization.mode.
# 3. Static pod edit restarts the apiserver by itself; the kubelet
#    needs an explicit systemctl restart.

APISERVER_MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml
KUBELET_CONFIG=/var/lib/kubelet/config.yaml

# fix 1: --profiling=false (replace the planted =true; CIS wants the
# flag EXPLICITLY false, simply deleting it stays a FAIL)
sed -i '/--profiling/d' "$APISERVER_MANIFEST"
sed -i '/- kube-apiserver/a\    - --profiling=false' "$APISERVER_MANIFEST"

# fix 2: kubelet authorization back to Webhook
sed -i 's/^\(\s*\)mode: AlwaysAllow/\1mode: Webhook/' "$KUBELET_CONFIG"
systemctl restart kubelet

# the manifest edit makes kubelet recreate the apiserver pod; wait for it
echo "waiting for apiserver to come back..."
for _ in $(seq 1 60); do
  [ "$(kubectl get --raw=/readyz 2>/dev/null)" = "ok" ] && break
  sleep 3
done
kubectl get --raw=/readyz && echo ""

echo "done; run: bash lab.sh verify"
