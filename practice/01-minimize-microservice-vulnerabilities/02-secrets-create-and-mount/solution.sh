#!/usr/bin/env bash
set -euo pipefail
# Diagnosis path:
#   kubectl -n dev get secret legacy-token -o yaml  -> data.token is base64
#   Everything in .data is ENCODED, not encrypted; base64 -d reveals it.
#   Steps 2 and 3 are pure building: imperative secret, then a pod
#   manifest with a secret volume + secretKeyRef env.

# Step 1: decode the existing token to the dictated path
kubectl -n dev get secret legacy-token -o jsonpath='{.data.token}' \
  | base64 -d > /root/decoded-token.txt

# Step 2: the new secret, exact keys and values
kubectl -n apps create secret generic app-creds \
  --from-literal=user=app-admin \
  --from-literal='pass=S3cure!pass'
# single quotes around pass=...: the ! would trigger history expansion
# in an interactive shell; quoting it is the safe habit.

# Step 3: pod with read-only volume mount + env var from one key
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: secret-pod
  namespace: apps
spec:
  containers:
  - name: app
    image: busybox:1.36
    command: ["sleep", "1d"]
    env:
    - name: APP_USER
      valueFrom:
        secretKeyRef:
          name: app-creds
          key: user
    volumeMounts:
    - name: creds
      mountPath: /etc/app-creds
      readOnly: true            # readOnly lives on the MOUNT, not the volume
  volumes:
  - name: creds
    secret:
      secretName: app-creds
EOF

kubectl -n apps wait --for=condition=Ready pod/secret-pod --timeout=60s

echo "done; run: bash lab.sh verify"
