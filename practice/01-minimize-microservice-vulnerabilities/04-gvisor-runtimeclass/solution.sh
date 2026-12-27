#!/usr/bin/env bash
set -euo pipefail
# Diagnosis path:
#   This is a build task. The only two ways to get it wrong:
#   1. swapping handler (containerd name: runsc) with the
#      RuntimeClass name (gvisor) that pods reference;
#   2. forgetting runtimeClassName in the POD TEMPLATE of the
#      deployment (it goes under spec.template.spec).
#   Docs: search "runtimeclass" on kubernetes.io; the example YAML is
#   copy-paste ready.

# Step 1: the RuntimeClass (cluster-scoped, no namespace)
kubectl apply -f - <<'EOF'
apiVersion: node.k8s.io/v1
kind: RuntimeClass
metadata:
  name: gvisor
handler: runsc
EOF

# Step 2: deployment whose pod template opts into the sandbox
kubectl apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: untrusted
  namespace: sandbox
spec:
  replicas: 1
  selector:
    matchLabels: {app: untrusted}
  template:
    metadata:
      labels: {app: untrusted}
    spec:
      runtimeClassName: gvisor      # the RuntimeClass NAME, not the handler
      containers:
      - name: app
        image: busybox:1.36
        command: ["sleep", "1d"]
EOF

kubectl -n sandbox rollout status deploy/untrusted --timeout=120s

# Step 3: the proof. Inside gVisor, dmesg shows gVisor's own user-space
# kernel booting ("Starting gVisor..."), not the host kernel ring.
kubectl -n sandbox exec deploy/untrusted -- dmesg > /root/gvisor-dmesg.txt
grep -i gvisor /root/gvisor-dmesg.txt | head -2

echo "done; run: bash lab.sh verify"
