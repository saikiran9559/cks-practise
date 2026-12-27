#!/usr/bin/env bash
set -euo pipefail
# Diagnosis path:
#   etcdctl get /registry/secrets/vault/db-creds | hexdump -C
#     -> password readable: nothing encrypts etcd values by DEFAULT.
#   Docs page to open in the exam: search "encrypt data at rest" on
#   kubernetes.io; it has the EncryptionConfiguration, the apiserver
#   wiring and the verification etcdctl one-liner.

APISERVER=/etc/kubernetes/manifests/kube-apiserver.yaml

# Step 1: the EncryptionConfiguration. Provider ORDER is the lesson:
# aescbc FIRST (encrypts all new writes), identity second (lets the
# apiserver still read the old plaintext entries until we rewrite them).
mkdir -p /etc/kubernetes/enc
KEY=$(head -c 32 /dev/urandom | base64)
cat > /etc/kubernetes/enc/enc.yaml <<EOF
apiVersion: apiserver.config.k8s.io/v1
kind: EncryptionConfiguration
resources:
- resources: ["secrets"]
  providers:
  - aescbc:
      keys:
      - name: key1
        secret: $KEY
  - identity: {}
EOF

# Step 2: wire the flag + hostPath volume + mount into the static pod.
# Forgetting the volume/mount is the classic crashloop: the apiserver
# container cannot see /etc/kubernetes/enc without it.
python3 - <<'PYEOF'
import re
p = '/etc/kubernetes/manifests/kube-apiserver.yaml'
s = open(p).read()
if '--encryption-provider-config' not in s:
    s = s.replace('    - kube-apiserver\n',
                  '    - kube-apiserver\n    - --encryption-provider-config=/etc/kubernetes/enc/enc.yaml\n', 1)
if 'name: enc-config' not in s:
    s = s.replace('    volumeMounts:\n',
                  '    volumeMounts:\n    - mountPath: /etc/kubernetes/enc\n      name: enc-config\n      readOnly: true\n', 1)
    s = s.replace('  volumes:\n',
                  '  volumes:\n  - hostPath:\n      path: /etc/kubernetes/enc\n      type: DirectoryOrCreate\n    name: enc-config\n', 1)
open(p, 'w').write(s)
print('manifest patched')
PYEOF

# kubelet notices the manifest change and restarts the apiserver;
# wait until it answers again (30-60s).
echo "waiting for apiserver to restart..."
for i in $(seq 1 60); do
  kubectl get --raw /readyz >/dev/null 2>&1 && break
  sleep 2
done
kubectl get --raw /readyz >/dev/null

# Step 3: rewrite EVERY existing secret so it passes through the new
# encryption provider. Without this, old secrets stay plaintext.
kubectl get secrets -A -o json | kubectl replace -f - >/dev/null

# Proof, exactly like the docs:
ETCDCTL_API=3 etcdctl \
  --cacert /etc/kubernetes/pki/etcd/ca.crt \
  --cert /etc/kubernetes/pki/etcd/server.crt \
  --key /etc/kubernetes/pki/etcd/server.key \
  get /registry/secrets/vault/db-creds | hexdump -C | head -3
# first bytes now read k8s:enc:aescbc:v1:key1

echo "done; run: bash lab.sh verify"
