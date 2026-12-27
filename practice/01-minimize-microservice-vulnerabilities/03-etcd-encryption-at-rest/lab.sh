#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# 01-minimize-microservice-vulnerabilities/03-etcd-encryption-at-rest - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup
# Runs on the CONTROLPLANE node (needs /etc/kubernetes/manifests and etcd certs).

APISERVER=/etc/kubernetes/manifests/kube-apiserver.yaml
BACKUP=/tmp/kube-apiserver.yaml.enc-orig
ENC_DIR=/etc/kubernetes/enc
PW="pw-etcd-plain-4821"

etcdctl_cmd() {
  ETCDCTL_API=3 etcdctl \
    --cacert /etc/kubernetes/pki/etcd/ca.crt \
    --cert /etc/kubernetes/pki/etcd/server.crt \
    --key /etc/kubernetes/pki/etcd/server.key "$@"
}

wait_apiserver() {
  local i
  for i in $(seq 1 60); do
    kubectl get --raw /readyz >/dev/null 2>&1 && return 0
    sleep 2
  done
  return 1
}

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 03: plaintext secrets in etcd..."

[ -f "$APISERVER" ] || { echo "❌ not a controlplane node ($APISERVER missing)"; exit 1; }

# tools: etcdctl + hexdump
if ! command -v etcdctl >/dev/null 2>&1; then
  echo "   installing etcd-client..."
  apt-get update -qq && apt-get install -y -qq etcd-client >/dev/null
fi
command -v hexdump >/dev/null 2>&1 || apt-get install -y -qq bsdmainutils >/dev/null 2>&1 || true

# rerun hygiene: restore pristine apiserver manifest if a previous run changed it
if [ -f "$BACKUP" ] && ! cmp -s "$BACKUP" "$APISERVER"; then
  echo "   restoring pristine apiserver manifest from previous run..."
  cp "$BACKUP" "$APISERVER"
  wait_apiserver || { echo "❌ apiserver did not come back after restore"; exit 1; }
fi
cp "$APISERVER" "$BACKUP"
rm -rf "$ENC_DIR"

kubectl create namespace vault --dry-run=client -o yaml | kubectl apply -f -
kubectl -n vault delete secret db-creds --ignore-not-found
kubectl -n vault create secret generic db-creds --from-literal=password="$PW"

# PROVE the fault: the password must be readable in the raw etcd bytes
if etcdctl_cmd get /registry/secrets/vault/db-creds 2>/dev/null | grep -q "$PW"; then
  echo ""
  echo "   proof (plaintext in etcd):"
  etcdctl_cmd get /registry/secrets/vault/db-creds | hexdump -C | grep -m1 -i "pw-etcd" || true
else
  echo "❌ ERROR: could not read db-creds plaintext from etcd."
  echo "   Either encryption is already on, or etcd certs are elsewhere. Rerun on a fresh playground."
  exit 1
fi

echo ""
echo "✅ Environment ready (db-creds stored PLAINTEXT in etcd). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }

echo "=== Verifying scenario 03 ==="

# 1. the config file
if [ -f "$ENC_DIR/enc.yaml" ]; then
  ok "$ENC_DIR/enc.yaml exists"
  FIRST=$(grep -E '^\s+- (aescbc|identity|aesgcm|secretbox|kms)' "$ENC_DIR/enc.yaml" | head -1 | tr -d ' -:')
  check "first provider is aescbc" "$FIRST" "aescbc"
  grep -qE '^\s+- identity: \{\}' "$ENC_DIR/enc.yaml" && ok "identity fallback present" || bad "identity fallback present"
  grep -qE '^\s+- secrets' "$ENC_DIR/enc.yaml" && ok "resources include secrets" || bad "resources include secrets"
else
  bad "$ENC_DIR/enc.yaml exists"
fi

# 2. apiserver flag + health
grep -q -- '--encryption-provider-config' "$APISERVER" \
  && ok "apiserver has --encryption-provider-config" \
  || bad "apiserver has --encryption-provider-config"
kubectl get --raw /readyz >/dev/null 2>&1 && ok "apiserver healthy" || bad "apiserver healthy"

# 3. existing secret re-encrypted
RAW=$(etcdctl_cmd get /registry/secrets/vault/db-creds 2>/dev/null | head -3)
if echo "$RAW" | grep -q 'k8s:enc:aescbc:v1:key1'; then
  ok "db-creds encrypted with aescbc key1"
elif echo "$RAW" | grep -q 'k8s:enc:aescbc'; then
  bad "db-creds encrypted with aescbc key1 (encrypted, but key name is not key1)"
elif echo "$RAW" | grep -q "$PW"; then
  bad "db-creds encrypted with aescbc key1 (still PLAINTEXT: existing secrets were not rewritten)"
else
  bad "db-creds encrypted with aescbc key1 (could not read it from etcd)"
fi

# 4. new secrets encrypted on write
kubectl -n vault delete secret enc-probe --ignore-not-found >/dev/null 2>&1
kubectl -n vault create secret generic enc-probe --from-literal=x=probe-123 >/dev/null 2>&1
if etcdctl_cmd get /registry/secrets/vault/enc-probe 2>/dev/null | grep -q 'k8s:enc:aescbc'; then
  ok "new secrets written encrypted"
else
  bad "new secrets written encrypted"
fi
kubectl -n vault delete secret enc-probe --ignore-not-found >/dev/null 2>&1

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 03..."

# Decrypt before unwiring: flip the student's enc.yaml to identity-first,
# bounce the apiserver, rewrite all secrets as plaintext, THEN restore
# the pristine manifest. Skipping this would leave etcd full of bytes
# the restored (flagless) apiserver cannot read.
if [ -f "$ENC_DIR/enc.yaml" ] && grep -q -- '--encryption-provider-config' "$APISERVER" 2>/dev/null; then
  KEY=$(grep -A2 'name: key1' "$ENC_DIR/enc.yaml" | grep 'secret:' | head -1 | awk '{print $2}')
  if [ -n "${KEY:-}" ]; then
    cat > "$ENC_DIR/enc.yaml" <<EOF
apiVersion: apiserver.config.k8s.io/v1
kind: EncryptionConfiguration
resources:
- resources: ["secrets"]
  providers:
  - identity: {}
  - aescbc:
      keys:
      - name: key1
        secret: $KEY
EOF
    crictl ps --name kube-apiserver -q 2>/dev/null | xargs -r crictl stop >/dev/null 2>&1 || true
    wait_apiserver || true
    kubectl get secrets -A -o json 2>/dev/null | kubectl replace -f - >/dev/null 2>&1 || true
  fi
fi

if [ -f "$BACKUP" ]; then
  cp "$BACKUP" "$APISERVER" || true
  wait_apiserver || echo "⚠️  apiserver slow to return; give it a minute"
fi
rm -rf "$ENC_DIR"
rm -f "$BACKUP"
kubectl delete ns vault --ignore-not-found 2>/dev/null || true
echo "✅ Scenario 03 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
