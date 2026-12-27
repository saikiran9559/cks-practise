#!/usr/bin/env bash
set -euo pipefail
# Diagnosis path:
#   kubectl get ns payroll --show-labels        -> no pod-security labels yet
#   After labeling, the OLD pod keeps running: enforcement only gates
#   pod CREATION. Editing the deployment creates a new ReplicaSet; its
#   pod gets rejected and the exact violations appear in:
#   kubectl -n payroll describe rs              -> "violates PodSecurity restricted:latest: ..."
#   Each named violation maps to one securityContext field below.

# Step 1: enforce + warn at restricted
kubectl label ns payroll \
  pod-security.kubernetes.io/enforce=restricted \
  pod-security.kubernetes.io/warn=restricted \
  --overwrite

# Step 2: patch the deployment so the new pod passes admission.
# Every field here is one restricted-profile requirement; privileged
# must be REMOVED (replacing the whole securityContext object does that).
kubectl -n payroll patch deploy payslip-web --type=json -p='[
  {"op":"replace","path":"/spec/template/spec/containers/0/securityContext","value":{
    "runAsNonRoot": true,
    "runAsUser": 10001,
    "allowPrivilegeEscalation": false,
    "capabilities": {"drop": ["ALL"]},
    "seccompProfile": {"type": "RuntimeDefault"}
  }}
]'

# busybox sleep does not need root, so UID 10001 just works; an nginx
# image would have failed to bind port 80 here, which is the usual
# follow-up trap in the real exam.
kubectl -n payroll rollout status deploy/payslip-web --timeout=90s

echo "done; run: bash lab.sh verify"
