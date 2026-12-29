#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# cluster-hardening/01-rbac-least-privilege - combined lab runner
# Usage: bash lab.sh setup    (plant the scenario, prove it, start your timer)
#        bash lab.sh verify   (grade your work; exit 0 = all green)
#        bash lab.sh cleanup  (full reset)

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 01: over-privileged pipeline ServiceAccount..."

# clean reruns
kubectl delete clusterrolebinding pipeline-admin-binding --ignore-not-found
kubectl delete clusterrole pipeline-admin --ignore-not-found
kubectl -n dev-team delete rolebinding pipeline-min-rb --ignore-not-found 2>/dev/null || true
kubectl -n dev-team delete role pipeline-min --ignore-not-found 2>/dev/null || true

kubectl create ns dev-team --dry-run=client -o yaml | kubectl apply -f -
kubectl -n dev-team create sa pipeline --dry-run=client -o yaml | kubectl apply -f -

kubectl apply -f - <<'EOF'
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: pipeline-admin
rules:
- apiGroups: ["*"]
  resources: ["*"]
  verbs: ["*"]
EOF

kubectl create clusterrolebinding pipeline-admin-binding \
  --clusterrole=pipeline-admin --serviceaccount=dev-team:pipeline

# prove the fault: the SA really is god-mode
ANSWER=$(kubectl auth can-i delete nodes --as=system:serviceaccount:dev-team:pipeline 2>/dev/null || true)
if [ "$ANSWER" != "yes" ]; then
  echo "❌ ERROR: expected the SA to be over-privileged (can-i delete nodes = yes), got '$ANSWER'."
  exit 1
fi

echo ""
echo "📋 Current state:"
kubectl get clusterrolebinding pipeline-admin-binding
kubectl -n dev-team get sa pipeline
echo ""
echo "✅ Environment ready. Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }
AS="--as=system:serviceaccount:dev-team:pipeline"
can(){ kubectl auth can-i "$@" $AS 2>/dev/null || true; }

echo "=== Verifying scenario 01 ==="

check "CRB pipeline-admin-binding deleted"  "$(jp clusterrolebinding pipeline-admin-binding -o name)" ""
check "SA pipeline still exists"            "$(jp sa pipeline -n dev-team -o jsonpath='{.metadata.name}')" "pipeline"
check "Role pipeline-min exists"            "$(jp role pipeline-min -n dev-team -o jsonpath='{.metadata.name}')" "pipeline-min"
check "RoleBinding pipeline-min-rb -> Role" "$(jp rolebinding pipeline-min-rb -n dev-team -o jsonpath='{.roleRef.name}')" "pipeline-min"
check "RoleBinding subject is the SA"       "$(jp rolebinding pipeline-min-rb -n dev-team -o jsonpath='{.subjects[0].kind}/{.subjects[0].name}')" "ServiceAccount/pipeline"

# allowed
check "can get pods in dev-team"            "$(can get pods -n dev-team)" "yes"
check "can watch pods in dev-team"          "$(can watch pods -n dev-team)" "yes"
check "can read pod logs in dev-team"       "$(can get pods --subresource=log -n dev-team)" "yes"
check "can create configmaps in dev-team"   "$(can create configmaps -n dev-team)" "yes"

# denied (least privilege held)
check "can NOT delete pods in dev-team"     "$(can delete pods -n dev-team)" "no"
check "can NOT get secrets in dev-team"     "$(can get secrets -n dev-team)" "no"
check "can NOT get pods in default ns"      "$(can get pods -n default)" "no"
check "can NOT delete nodes"                "$(can delete nodes)" "no"

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 01..."
kubectl delete clusterrolebinding pipeline-admin-binding --ignore-not-found 2>/dev/null || true
kubectl delete clusterrole pipeline-admin --ignore-not-found 2>/dev/null || true
kubectl delete namespace dev-team --ignore-not-found 2>/dev/null || true
echo "✅ Scenario 01 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
