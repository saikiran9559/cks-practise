#!/usr/bin/env bash
set -euo pipefail
# Solution 01: RBAC least privilege
#
# Diagnosis path:
#   kubectl get clusterrolebindings -o wide | grep pipeline
#     -> pipeline-admin-binding binds ClusterRole pipeline-admin to the SA
#   kubectl describe clusterrole pipeline-admin
#     -> rules show *:* on * : god mode, must go
#   The fix is NOT editing the ClusterRole (other things could bind it);
#   the fix is removing the binding and granting a namespaced Role.

# 1. remove the over-broad grant (roleRef is immutable anyway; bindings
#    get deleted and recreated, never edited)
kubectl delete clusterrolebinding pipeline-admin-binding

# 2. minimal Role. Two rule blocks because the verbs differ per resource:
#    pods+pods/log get read verbs, configmaps only create.
#    Docs search term: "rbac" -> Role examples on the RBAC page.
kubectl apply -f - <<'EOF'
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: pipeline-min
  namespace: dev-team
rules:
- apiGroups: [""]
  resources: ["pods", "pods/log"]
  verbs: ["get", "list", "watch"]
- apiGroups: [""]
  resources: ["configmaps"]
  verbs: ["create"]
EOF

# 3. bind to the SA; --serviceaccount format is namespace:name
kubectl -n dev-team create rolebinding pipeline-min-rb \
  --role=pipeline-min --serviceaccount=dev-team:pipeline

# always self-check with can-i before moving on; it is free points
kubectl auth can-i get pods -n dev-team --as=system:serviceaccount:dev-team:pipeline
kubectl auth can-i delete nodes --as=system:serviceaccount:dev-team:pipeline || true

echo "done; run: bash lab.sh verify"
