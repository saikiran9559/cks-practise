#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# cluster-hardening/05-audit-dangerous-bindings - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

ANSWER_FILE=/root/dangerous-bindings.txt

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 05: planted RBAC policy violations..."

# clean reruns
sudo rm -f "$ANSWER_FILE" 2>/dev/null || rm -f "$ANSWER_FILE" 2>/dev/null || true
kubectl delete clusterrolebinding logging-agent-admin node-viewer --ignore-not-found
kubectl delete ns prod-apps batch --ignore-not-found --wait=true

kubectl create ns prod-apps
kubectl create ns batch
kubectl -n prod-apps create sa logging-agent
kubectl -n batch create sa reporter
kubectl -n batch create sa worker

# VIOLATION 1: cluster-admin to a ServiceAccount
kubectl create clusterrolebinding logging-agent-admin \
  --clusterrole=cluster-admin --serviceaccount=prod-apps:logging-agent

# VIOLATION 2: secrets access to system:authenticated
kubectl -n prod-apps create role secret-reader --verb=get,list --resource=secrets
kubectl -n prod-apps create rolebinding metrics-read \
  --role=secret-reader --group=system:authenticated

# DECOY 1: read-only 'view' to an SA, compliant
kubectl create clusterrolebinding node-viewer \
  --clusterrole=view --serviceaccount=batch:reporter

# DECOY 2: configmap access to a specific SA, compliant
kubectl -n batch create role configmap-reader --verb=get,list --resource=configmaps
kubectl -n batch create rolebinding app-config-rb \
  --role=configmap-reader --serviceaccount=batch:worker

# prove both violations are live
V1=$(kubectl auth can-i '*' '*' --as=system:serviceaccount:prod-apps:logging-agent 2>/dev/null || true)
V2=$(kubectl auth can-i get secrets -n prod-apps --as=jane --as-group=system:authenticated 2>/dev/null || true)
if [ "$V1" != "yes" ] || [ "$V2" != "yes" ]; then
  echo "❌ ERROR: planted violations not effective (cluster-admin: '$V1', secrets: '$V2')."
  exit 1
fi

echo ""
echo "📋 Current state:"
kubectl get clusterrolebindings logging-agent-admin node-viewer
kubectl -n prod-apps get rolebindings
kubectl -n batch get rolebindings
echo ""
echo "✅ Environment ready. Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 05 ==="

# violations removed
check "CRB logging-agent-admin deleted"     "$(jp clusterrolebinding logging-agent-admin -o name)" ""
check "RB metrics-read deleted"             "$(jp rolebinding metrics-read -n prod-apps -o name)" ""
check "cluster-admin power revoked"         "$(kubectl auth can-i '*' '*' --as=system:serviceaccount:prod-apps:logging-agent 2>/dev/null || true)" "no"
check "authenticated-group secrets revoked" "$(kubectl auth can-i get secrets -n prod-apps --as=jane --as-group=system:authenticated 2>/dev/null || true)" "no"

# nothing else harmed
check "decoy CRB node-viewer untouched"     "$(jp clusterrolebinding node-viewer -o jsonpath='{.metadata.name}')" "node-viewer"
check "decoy RB app-config-rb untouched"    "$(jp rolebinding app-config-rb -n batch -o jsonpath='{.metadata.name}')" "app-config-rb"
check "Role secret-reader NOT deleted"      "$(jp role secret-reader -n prod-apps -o jsonpath='{.metadata.name}')" "secret-reader"
check "SA logging-agent NOT deleted"        "$(jp sa logging-agent -n prod-apps -o jsonpath='{.metadata.name}')" "logging-agent"

# the answer file
if [ -f "$ANSWER_FILE" ]; then
  ok "$ANSWER_FILE exists"
  grep -q '^logging-agent-admin$' "$ANSWER_FILE" && ok "file lists logging-agent-admin" || bad "file missing line 'logging-agent-admin'"
  grep -q '^metrics-read$' "$ANSWER_FILE" && ok "file lists metrics-read" || bad "file missing line 'metrics-read'"
  LINES=$(grep -c -v '^\s*$' "$ANSWER_FILE")
  check "file has exactly 2 entries" "$LINES" "2"
else
  bad "$ANSWER_FILE not found"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 05..."
kubectl delete clusterrolebinding logging-agent-admin node-viewer --ignore-not-found 2>/dev/null || true
kubectl delete ns prod-apps batch --ignore-not-found 2>/dev/null || true
sudo rm -f "$ANSWER_FILE" 2>/dev/null || rm -f "$ANSWER_FILE" 2>/dev/null || true
echo "✅ Scenario 05 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
