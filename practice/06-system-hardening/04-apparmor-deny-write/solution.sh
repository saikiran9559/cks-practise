#!/usr/bin/env bash
# Solution 04: load an AppArmor profile and attach it to a deployment
#
# Diagnosis path:
#   cat /etc/apparmor.d/k8s-deny-write
#     -> the 'profile k8s-deny-write ...' line carries the NAME pods
#        reference; the filename is irrelevant to Kubernetes.
#   aa-status | grep k8s-deny-write
#     -> empty: the profile is on disk but not in the kernel. A pod
#        referencing an unloaded profile gets stuck with
#        'apparmor profile not found' in its events.
#
# Docs: kubernetes.io, search "apparmor" (Restrict a Container's
# Access to Resources with AppArmor); the securityContext field is GA
# since v1.30, the old container.apparmor.security.beta.kubernetes.io
# annotation is the deprecated spelling of the same thing.
set -euo pipefail

# 1. load the profile into the kernel (enforce mode is the default)
apparmor_parser -q /etc/apparmor.d/k8s-deny-write
aa-status | grep k8s-deny-write

# 2. attach via the pod template; strategic merge patch targets the
#    container by name, the rollout replaces the pod automatically
kubectl -n secured patch deployment deny-write -p '{
  "spec": {"template": {"spec": {"containers": [{
    "name": "app",
    "securityContext": {"appArmorProfile": {
      "type": "Localhost",
      "localhostProfile": "k8s-deny-write"
    }}
  }]}}}}'
kubectl -n secured rollout status deployment/deny-write --timeout=120s

# 3. prove confinement: write fails, read works
kubectl -n secured exec deploy/deny-write -- sh -c 'echo x > /tmp/probe' || echo "write blocked as intended"
kubectl -n secured exec deploy/deny-write -- cat /etc/hostname

echo "done; run: bash lab.sh verify"
