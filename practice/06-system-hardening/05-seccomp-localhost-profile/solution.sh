#!/usr/bin/env bash
# Solution 05: install a Localhost seccomp profile and use it from pods
#
# The moving parts:
#   - the kubelet only reads local profiles from its seccomp root,
#     /var/lib/kubelet/seccomp; anywhere else is invisible to it
#   - localhostProfile is RELATIVE to that root ("profiles/custom.json");
#     an absolute path is rejected
#   - no kubelet restart needed: the file is read when the container starts
#
# Docs: kubernetes.io, search "seccomp" (tutorial: Restrict a
# Container's Syscalls with seccomp).
#
# If seccomp-pod ever lands in CreateContainerError with "operation not
# permitted", the allow list is missing a syscall the runtime needs on
# that kernel; for debugging (NOT for the graded answer) switch
# defaultAction to SCMP_ACT_LOG, rerun, and read the denials from
# journalctl/dmesg audit lines to find the missing name.
set -euo pipefail

# 1. install the profile under the kubelet seccomp root
mkdir -p /var/lib/kubelet/seccomp/profiles
cp /opt/course/05-05/custom.json /var/lib/kubelet/seccomp/profiles/custom.json

# 2. pod with the Localhost profile (POD-level securityContext as dictated)
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: seccomp-pod
  namespace: seccomp
spec:
  securityContext:
    seccompProfile:
      type: Localhost
      localhostProfile: profiles/custom.json
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh", "-c", "sleep 1d"]
EOF

# 3. pod with the runtime's default profile
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: default-pod
  namespace: seccomp
spec:
  securityContext:
    seccompProfile:
      type: RuntimeDefault
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh", "-c", "sleep 1d"]
EOF

kubectl -n seccomp wait --for=condition=Ready pod/seccomp-pod pod/default-pod --timeout=120s
kubectl -n seccomp get pods

echo "done; run: bash lab.sh verify"
