#!/usr/bin/env bash
set -euo pipefail
# Solution for scenario 04: audit logging + investigation
#
# Diagnosis path (Part A):
# 1. Docs: kubernetes.io, search "auditing"; the task page carries a
#    policy example and the exact flag names to copy.
# 2. Policy rules are FIRST MATCH WINS top to bottom, so the specific
#    rules (secrets, configmaps, kube-proxy) come before the catch-all.
# 3. Flags alone crashloop the apiserver: both directories must be
#    mounted into the pod. Policy dir readOnly, log dir writable.
# 4. After editing the manifest, kubelet restarts the apiserver; watch
#    crictl ps -a | grep apiserver until Running, then confirm
#    kubectl get --raw /healthz returns ok.
#
# Diagnosis path (Part B):
# 5. bash lab.sh incident, then:
#      grep '"verb":"delete"' /var/log/kubernetes/audit/audit.log | grep vault-token
#    the event's .user.username is the answer.

MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml
POLICY=/etc/kubernetes/audit/policy.yaml
LOG=/var/log/kubernetes/audit/audit.log

# ---- Part A: the completed policy (specific rules first, catch-all last)
cat > "$POLICY" <<'EOF'
apiVersion: audit.k8s.io/v1
kind: Policy
omitStages:
- "RequestReceived"
rules:
- level: None                      # kube-proxy chatter dropped entirely
  users: ["system:kube-proxy"]
- level: Metadata                  # secrets: never log request/response bodies
  resources:
  - group: ""
    resources: ["secrets"]
- level: RequestResponse           # configmap changes in audit-lab, full bodies
  namespaces: ["audit-lab"]
  resources:
  - group: ""
    resources: ["configmaps"]
- level: Metadata                  # catch-all LAST; an early broad rule would
                                   # shadow the specific ones above
EOF

mkdir -p /var/log/kubernetes/audit

# ---- wire the apiserver: flags + volumes + volumeMounts.
# sed anchors on kubeadm's fixed manifest layout; by hand you would
# just edit the file in vim.
cp "$MANIFEST" /tmp/kube-apiserver.yaml.worksafe

grep -q 'audit-policy-file' "$MANIFEST" || sed -i \
  '/- kube-apiserver/a\    - --audit-policy-file=/etc/kubernetes/audit/policy.yaml\n    - --audit-log-path=/var/log/kubernetes/audit/audit.log\n    - --audit-log-maxage=10\n    - --audit-log-maxbackup=5\n    - --audit-log-maxsize=100' \
  "$MANIFEST"

grep -q 'name: audit-policy' "$MANIFEST" || sed -i \
  '/^    volumeMounts:/a\    - mountPath: /etc/kubernetes/audit\n      name: audit-policy\n      readOnly: true\n    - mountPath: /var/log/kubernetes/audit\n      name: audit-log' \
  "$MANIFEST"

grep -q 'path: /etc/kubernetes/audit' "$MANIFEST" || sed -i \
  '/^  volumes:/a\  - hostPath:\n      path: /etc/kubernetes/audit\n      type: DirectoryOrCreate\n    name: audit-policy\n  - hostPath:\n      path: /var/log/kubernetes/audit\n      type: DirectoryOrCreate\n    name: audit-log' \
  "$MANIFEST"

echo "⏳ waiting for the apiserver to restart with auditing..."
sleep 10
for _ in $(seq 1 60); do
  [ "$(kubectl get --raw /healthz 2>/dev/null)" = "ok" ] && break
  sleep 3
done
[ "$(kubectl get --raw /healthz 2>/dev/null)" = "ok" ] || { echo "apiserver did not recover; crictl logs it"; exit 1; }
[ -s "$LOG" ] || sleep 5

# ---- Part B
bash "$(dirname "$0")/lab.sh" incident

DELETER=$(grep '"verb":"delete"' "$LOG" | grep vault-token | tail -1 \
  | grep -o '"username":"[^"]*"' | head -1 | cut -d'"' -f4)
echo "deleter: $DELETER"
mkdir -p /opt/course/audit
echo "$DELETER" > /opt/course/audit/deleter.txt

echo "done; run: bash lab.sh verify"
