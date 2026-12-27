#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# monitoring-logging-runtime-security/03-immutable-pod - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

NS=bastion
DEP=web-portal
IMG=nginxinc/nginx-unprivileged:1.27-alpine

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 03: immutable container..."

kubectl delete ns "$NS" --ignore-not-found --wait=true 2>/dev/null || true
kubectl create namespace "$NS"

kubectl -n "$NS" apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata:
  name: $DEP
spec:
  replicas: 1
  selector: {matchLabels: {app: $DEP}}
  template:
    metadata: {labels: {app: $DEP}}
    spec:
      containers:
      - name: portal
        image: $IMG
        ports:
        - containerPort: 8080
        securityContext:
          privileged: true
          allowPrivilegeEscalation: true
EOF

kubectl -n "$NS" rollout status deploy/"$DEP" --timeout=120s

# record the image so verify can prove it was not swapped
kubectl -n "$NS" get deploy "$DEP" -o jsonpath='{.spec.template.spec.containers[0].image}' > /tmp/.cks03-03-image

# prove the fault: the container is privileged and its root fs writable
PRIV=$(kubectl -n "$NS" get deploy "$DEP" -o jsonpath='{.spec.template.spec.containers[0].securityContext.privileged}')
if [ "$PRIV" != "true" ]; then
  echo "❌ ERROR: expected the planted deployment to be privileged; rerun setup."
  exit 1
fi
if ! kubectl -n "$NS" exec deploy/"$DEP" -- sh -c 'touch /probe-writable && rm -f /probe-writable' >/dev/null 2>&1; then
  echo "❌ ERROR: root filesystem is unexpectedly read-only already; rerun setup."
  exit 1
fi

echo ""
echo "📋 Current state:"
kubectl -n "$NS" get deploy,pods
echo ""
echo "✅ Environment ready. Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
SC='{.spec.template.spec.containers[0].securityContext'

echo "=== Verifying scenario 03 ==="

check "readOnlyRootFilesystem true"     "$(kubectl -n $NS get deploy $DEP -o jsonpath=$SC.readOnlyRootFilesystem} 2>/dev/null)" "true"
check "allowPrivilegeEscalation false"  "$(kubectl -n $NS get deploy $DEP -o jsonpath=$SC.allowPrivilegeEscalation} 2>/dev/null)" "false"
PRIV=$(kubectl -n "$NS" get deploy "$DEP" -o jsonpath="$SC.privileged}" 2>/dev/null)
case "$PRIV" in
  ""|false) ok "privileged removed or false" ;;
  *)        bad "privileged still '$PRIV'" ;;
esac
check "capabilities drop ALL"           "$(kubectl -n $NS get deploy $DEP -o jsonpath=$SC.capabilities.drop[0]} 2>/dev/null)" "ALL"
check "runAsNonRoot true"               "$(kubectl -n $NS get deploy $DEP -o jsonpath=$SC.runAsNonRoot} 2>/dev/null)" "true"
check "runAsUser 101"                   "$(kubectl -n $NS get deploy $DEP -o jsonpath=$SC.runAsUser} 2>/dev/null)" "101"

check "image unchanged"                 "$(kubectl -n $NS get deploy $DEP -o jsonpath='{.spec.template.spec.containers[0].image}' 2>/dev/null)" "$(cat /tmp/.cks03-03-image 2>/dev/null)"

# only emptyDir volumes allowed
NONEMPTY=$(kubectl -n "$NS" get deploy "$DEP" -o json 2>/dev/null \
  | grep -o '"hostPath"\|"persistentVolumeClaim"\|"nfs"\|"configMap"\|"secret"' | head -1)
if [ -z "$NONEMPTY" ]; then
  ok "scratch space uses emptyDir only"
else
  bad "found a non-emptyDir volume type: $NONEMPTY"
fi

check "pod Ready"                       "$(kubectl -n $NS get deploy $DEP -o jsonpath='{.status.readyReplicas}' 2>/dev/null)" "1"

if kubectl -n "$NS" exec deploy/"$DEP" -- sh -c 'touch /probe-writable' >/dev/null 2>&1; then
  bad "root filesystem still writable (touch / succeeded)"
  kubectl -n "$NS" exec deploy/"$DEP" -- rm -f /probe-writable >/dev/null 2>&1
else
  ok "root filesystem is read-only at runtime"
fi

UID_GOT=$(kubectl -n "$NS" exec deploy/"$DEP" -- id -u 2>/dev/null)
check "process runs as uid 101"         "$UID_GOT" "101"

HTTP=$(kubectl -n "$NS" exec deploy/"$DEP" -- wget -qO- --timeout=3 http://127.0.0.1:8080 2>/dev/null | grep -ci nginx || true)
if [ "${HTTP:-0}" -ge 1 ]; then
  ok "app still serves HTTP on 8080"
else
  bad "no HTTP response on 8080 inside the pod"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 03..."
kubectl delete ns "$NS" --ignore-not-found 2>/dev/null || true
rm -f /tmp/.cks03-03-image
echo "✅ Scenario 03 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
