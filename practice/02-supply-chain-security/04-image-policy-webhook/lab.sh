#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# supply-chain-security/04-image-policy-webhook - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup
# NOTE: run on the CONTROLPLANE node; edits the apiserver static pod.

MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml
BACKUP=/tmp/kube-apiserver.yaml.orig
EPDIR=/etc/kubernetes/epconfig

wait_apiserver() {
  local DEADLINE=$((SECONDS + 180))
  echo -n "⏳ waiting for apiserver"
  while [ $SECONDS -lt $DEADLINE ]; do
    if kubectl get --raw /readyz >/dev/null 2>&1; then echo " ... up"; return 0; fi
    echo -n "."; sleep 5
  done
  echo " ... TIMED OUT"
  return 1
}

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 04: ImagePolicyWebhook..."

# idempotent rerun: restore the pristine manifest first if we broke it before
if [ -f "$BACKUP" ]; then
  sudo cp "$BACKUP" "$MANIFEST"
  wait_apiserver || { echo "❌ apiserver did not recover from restore"; exit 1; }
fi
sudo cp "$MANIFEST" "$BACKUP"

sudo mkdir -p "$EPDIR"
sudo rm -f "$EPDIR/admission_config.yaml"

# the provided half: kubeconfig pointing at a scanner that is OFFLINE
# on purpose (nothing listens on 127.0.0.1:12345), so defaultAllow
# decides everything
sudo tee "$EPDIR/kubeconfig.yaml" >/dev/null <<'KCFG'
apiVersion: v1
kind: Config
clusters:
- name: image-scanner
  cluster:
    server: https://127.0.0.1:12345/scan
    insecure-skip-tls-verify: true
contexts:
- name: scanner
  context:
    cluster: image-scanner
    user: apiserver
current-context: scanner
users:
- name: apiserver
  user: {}
KCFG

# prove the starting state: plugin not yet enabled, apiserver healthy
if sudo grep -q 'ImagePolicyWebhook' "$MANIFEST"; then
  echo "❌ setup failed: ImagePolicyWebhook already enabled; restore manifest and rerun"
  exit 1
fi
kubectl get --raw /readyz >/dev/null || { echo "❌ apiserver unhealthy before start"; exit 1; }

echo ""
echo "📋 Provided: $EPDIR/kubeconfig.yaml (do not modify)"
echo "📋 Backup:   $BACKUP (do not delete)"
echo ""
echo "✅ Environment ready. Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }

echo "=== Verifying scenario 04 ==="

CFG=$EPDIR/admission_config.yaml
if sudo test -f "$CFG"; then
  ok "admission_config.yaml exists"
  sudo grep -Eq 'defaultAllow:[[:space:]]*false' "$CFG" \
    && ok "defaultAllow is false" \
    || bad "defaultAllow is false (got: '$(sudo grep defaultAllow "$CFG" | head -1 | tr -d ' ')')"
  sudo grep -q "kubeConfigFile: $EPDIR/kubeconfig.yaml" "$CFG" \
    && ok "kubeConfigFile points at the provided kubeconfig" \
    || bad "kubeConfigFile points at the provided kubeconfig"
  sudo grep -q 'ImagePolicyWebhook' "$CFG" \
    && ok "config addresses the ImagePolicyWebhook plugin" \
    || bad "config addresses the ImagePolicyWebhook plugin (plugins[].name)"
else
  bad "admission_config.yaml exists"
  bad "defaultAllow is false (file missing)"
  bad "kubeConfigFile points at the provided kubeconfig (file missing)"
  bad "config addresses the ImagePolicyWebhook plugin (file missing)"
fi

sudo grep -E '^\s*-\s*--enable-admission-plugins=' "$MANIFEST" | grep -q 'ImagePolicyWebhook' \
  && ok "ImagePolicyWebhook in --enable-admission-plugins" \
  || bad "ImagePolicyWebhook in --enable-admission-plugins"

sudo grep -q 'admission-control-config-file' "$MANIFEST" \
  && ok "--admission-control-config-file flag present" \
  || bad "--admission-control-config-file flag present"

sudo grep -q "path: $EPDIR" "$MANIFEST" \
  && ok "hostPath volume for $EPDIR in the manifest" \
  || bad "hostPath volume for $EPDIR in the manifest"
sudo grep -q "mountPath: $EPDIR" "$MANIFEST" \
  && ok "volumeMount for $EPDIR in the manifest" \
  || bad "volumeMount for $EPDIR in the manifest"

if kubectl get --raw /readyz >/dev/null 2>&1; then
  ok "apiserver is healthy"
  # the behavioral check: pod creation must be DENIED (backend down + defaultAllow false)
  OUT=$(kubectl run ipw-test --image=nginx:1.27-alpine --restart=Never -n default 2>&1 || true)
  if kubectl get pod ipw-test -n default >/dev/null 2>&1; then
    bad "pod creation denied by image policy (pod was ADMITTED)"
    kubectl delete pod ipw-test -n default --ignore-not-found >/dev/null 2>&1
  elif echo "$OUT" | grep -qiE 'denied|image policy|webhook'; then
    ok "pod creation denied by image policy"
  else
    bad "pod creation denied by image policy (got: '$(echo "$OUT" | head -1)')"
  fi
else
  bad "apiserver is healthy (kubectl get --raw /readyz failed; check crictl ps -a and crictl logs)"
  bad "pod creation denied by image policy (apiserver down)"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 04..."
if [ -f "$BACKUP" ]; then
  sudo cp "$BACKUP" "$MANIFEST"
  wait_apiserver || echo "⚠️  apiserver slow to recover; check crictl ps -a"
  sudo rm -f "$BACKUP"
fi
sudo rm -rf "$EPDIR"
kubectl delete pod ipw-test -n default --ignore-not-found 2>/dev/null || true
echo "✅ Scenario 04 cleaned up (original apiserver manifest restored)."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
