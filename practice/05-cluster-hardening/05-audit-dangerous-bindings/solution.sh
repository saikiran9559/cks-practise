#!/usr/bin/env bash
set -euo pipefail
# Solution 05: audit and remove dangerous bindings
#
# Diagnosis path:
#   Rule 1 (cluster-admin to an SA): list CRBs with role and subjects:
#     kubectl get clusterrolebindings \
#       -o custom-columns='NAME:.metadata.name,ROLE:.roleRef.name,KIND:.subjects[*].kind,WHO:.subjects[*].name' \
#       | grep cluster-admin
#     -> logging-agent-admin binds cluster-admin to ServiceAccount
#        logging-agent; the kubeadm-owned 'cluster-admin' CRB binds a
#        GROUP (system:masters), which is expected, leave it alone.
#   Rule 2 (secrets to system:authenticated): inspect each RoleBinding's
#   subjects, then the referenced Role's rules:
#     kubectl -n prod-apps get rolebindings -o wide
#     kubectl -n prod-apps describe role secret-reader
#     -> metrics-read gives Role secret-reader (get,list secrets) to
#        Group system:authenticated = everyone logged in, including
#        every ServiceAccount. Violation.
#   Decoys that look scary but comply: node-viewer (ClusterRole 'view',
#   read-only, no secrets) and app-config-rb (configmaps to one SA).

# delete ONLY the bindings; the Role and SA stay (the task says so, and
# an unreferenced Role grants nothing)
kubectl delete clusterrolebinding logging-agent-admin
kubectl -n prod-apps delete rolebinding metrics-read

# record what was removed, one name per line, exactly where dictated
cat > /root/dangerous-bindings.txt <<'EOF'
logging-agent-admin
metrics-read
EOF

# prove both grants are dead before calling it done
kubectl auth can-i '*' '*' --as=system:serviceaccount:prod-apps:logging-agent || true
kubectl auth can-i get secrets -n prod-apps --as=jane --as-group=system:authenticated || true

echo "done; run: bash lab.sh verify"
