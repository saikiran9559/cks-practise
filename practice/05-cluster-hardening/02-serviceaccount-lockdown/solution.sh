#!/usr/bin/env bash
set -euo pipefail
# Solution 02: ServiceAccount lockdown
#
# Diagnosis path:
#   kubectl -n web get deploy web-frontend -o yaml | grep -i serviceaccount
#     -> no serviceAccountName set, so the pod runs as 'default'
#   kubectl -n web exec deploy/web-frontend -- ls /var/run/secrets/kubernetes.io/serviceaccount/
#     -> ca.crt, namespace, token: a live API credential inside the pod
#   Fix at three layers: a dedicated SA with automount off, the default
#   SA locked too, and the pod spec explicit (pod-level value wins).

# 1. dedicated SA with automount disabled on the SA object.
#    Docs search term: "configure service account" task page.
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: ServiceAccount
metadata:
  name: frontend-sa
  namespace: web
automountServiceAccountToken: false
EOF

# 2. lock the namespace's default SA so future pods do not inherit tokens
kubectl -n web patch sa default -p '{"automountServiceAccountToken": false}'

# 3. point the deployment at the SA and set the pod-level flag too.
#    Strategic-merge patch on the pod template triggers a new rollout.
kubectl -n web patch deploy web-frontend -p '{
  "spec": {"template": {"spec": {
    "serviceAccountName": "frontend-sa",
    "automountServiceAccountToken": false
  }}}}'

kubectl -n web rollout status deploy/web-frontend --timeout=120s

# 4. prove the token is gone in the NEW pod (old pod kept its mount;
#    automount changes never strip tokens from running pods)
POD=$(kubectl -n web get pod -l app=web-frontend -o jsonpath='{.items[0].metadata.name}')
kubectl -n web exec "$POD" -- sh -c 'ls /var/run/secrets/kubernetes.io/serviceaccount/ 2>&1 || echo "no token mounted"'

echo "done; run: bash lab.sh verify"
