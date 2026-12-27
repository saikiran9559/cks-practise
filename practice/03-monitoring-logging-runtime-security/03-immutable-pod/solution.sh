#!/usr/bin/env bash
set -euo pipefail
# Solution for scenario 03: immutable container
#
# Diagnosis path:
# 1. Inspect the current spec:
#      kubectl -n bastion get deploy web-portal -o yaml
#    privileged: true, no read-only root, runs fine but anything that
#    compromises it can write tools anywhere.
# 2. Apply the dictated securityContext. First attempt with ONLY the
#    securityContext (no emptyDir) crashloops; the logs name the path:
#      kubectl -n bastion logs deploy/web-portal
#    nginx-unprivileged keeps pid + cache under /tmp, so a single
#    emptyDir at /tmp unblocks it. If logs name another dir, add
#    another emptyDir; the loop "apply -> logs -> add mount" IS the
#    exam technique.
# 3. Docs YAML: kubernetes.io, search "security context" (task page).

kubectl -n bastion apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: web-portal
  namespace: bastion
spec:
  replicas: 1
  selector: {matchLabels: {app: web-portal}}
  template:
    metadata: {labels: {app: web-portal}}
    spec:
      containers:
      - name: portal
        image: nginxinc/nginx-unprivileged:1.27-alpine   # unchanged, as dictated
        ports:
        - containerPort: 8080
        securityContext:
          readOnlyRootFilesystem: true
          allowPrivilegeEscalation: false   # privileged removed entirely
          runAsNonRoot: true
          runAsUser: 101                    # uid of the nginx user in this image
          capabilities:
            drop: ["ALL"]
        volumeMounts:
        - name: tmp
          mountPath: /tmp                   # pid file + cache live here in the unprivileged image
      volumes:
      - name: tmp
        emptyDir: {}
EOF

kubectl -n bastion rollout status deploy/web-portal --timeout=120s

echo "done; run: bash lab.sh verify"
