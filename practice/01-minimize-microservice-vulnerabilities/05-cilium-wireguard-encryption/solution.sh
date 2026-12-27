#!/usr/bin/env bash
set -euo pipefail
# Diagnosis path:
#   kubectl -n kube-system exec ds/cilium -- cilium-dbg status | grep -i encryption
#     -> "Encryption: Disabled". The setting lives in cilium's config
#   (helm values or the cilium-config ConfigMap); agents only read it
#   at startup, so a daemonset restart is mandatory.

# Path A (helm, when the release exists):
#   helm upgrade cilium cilium/cilium -n kube-system --reuse-values \
#     --set encryption.enabled=true --set encryption.type=wireguard
# Path B (works everywhere): flip the ConfigMap key directly.
kubectl -n kube-system patch cm cilium-config --type merge \
  -p '{"data":{"enable-wireguard":"true"}}'

# agents read config at startup only
kubectl -n kube-system rollout restart ds/cilium
kubectl -n kube-system rollout status ds/cilium --timeout=180s

# status line (binary is cilium-dbg on current images, cilium on old)
STATUS=$(kubectl -n kube-system exec ds/cilium -- cilium-dbg status 2>/dev/null | grep -i '^Encryption' \
  || kubectl -n kube-system exec ds/cilium -- cilium status 2>/dev/null | grep -i '^Encryption')
echo "$STATUS"
echo "$STATUS" > /root/cilium-encryption.txt

echo "done; run: bash lab.sh verify"
