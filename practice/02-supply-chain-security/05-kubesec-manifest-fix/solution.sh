#!/usr/bin/env bash
# Solution for 05-kubesec-manifest-fix
#
# Diagnosis path:
#   kubesec scan /opt/labs/supply/insecure-pod.yaml | jq .
#   -> scoring.critical names the score-killers:
#        Privileged (container runs privileged), HostPID
#   -> scoring.advise is the points menu: runAsNonRoot, high runAsUser,
#      readOnlyRootFilesystem, drop ALL caps, resource limits/requests,
#      serviceAccountName. Implement enough of them and the score
#      clears the bar (each is roughly +1).
#   busybox sleep needs no writes and no root, so every hardening
#   below is free.
set -euo pipefail

MF=/opt/labs/supply/insecure-pod.yaml
NS=hardened

sudo tee "$MF" >/dev/null <<'YAML'
apiVersion: v1
kind: Pod
metadata:
  name: hardened-app
  namespace: hardened
spec:
  serviceAccountName: default
  securityContext:
    runAsNonRoot: true
    runAsUser: 10001
    seccompProfile:
      type: RuntimeDefault
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh", "-c", "sleep 1d"]
    resources:
      requests:
        cpu: 50m
        memory: 32Mi
      limits:
        cpu: 100m
        memory: 64Mi
    securityContext:
      allowPrivilegeEscalation: false
      readOnlyRootFilesystem: true
      capabilities:
        drop: ["ALL"]
YAML

# confirm the file clears the bar BEFORE applying; iterating on the
# file is cheaper than iterating on live pods
kubesec scan "$MF" | jq '{score: .[0].score, critical: (.[0].scoring.critical // [])}'

kubectl apply -f "$MF"
# pods are immutable in these fields: a wrong first apply means
# kubectl delete pod and re-apply, not kubectl edit
kubectl -n $NS wait --for=condition=Ready pod/hardened-app --timeout=60s

echo "done; run: bash lab.sh verify"
