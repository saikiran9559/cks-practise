#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# 04-cluster-setup/01-default-deny - combined lab runner
# Usage: bash lab.sh setup    (plant the scenario, prove it, start your timer)
#        bash lab.sh verify   (grade your work; exit 0 = all green)
#        bash lab.sh cleanup  (full reset)

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 01: default deny in fortress..."

# clean reruns
kubectl delete ns fortress --ignore-not-found --wait=true 2>/dev/null || true

kubectl create namespace fortress
kubectl apply -n fortress -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: web
  labels: {app: web}
spec:
  containers:
  - name: web
    image: nginx:1.27
---
apiVersion: v1
kind: Service
metadata:
  name: web
spec:
  selector: {app: web}
  ports:
  - port: 80
    targetPort: 80
---
apiVersion: v1
kind: Pod
metadata:
  name: client
  labels: {app: client}
spec:
  containers:
  - name: client
    image: busybox:1.36
    command: ["sh", "-c", "sleep 86400"]
EOF

kubectl -n fortress wait --for=condition=Ready pod/web pod/client --timeout=120s

# prove the baseline: open traffic works, else the playground is broken
if ! kubectl -n fortress exec client -- wget -qO- -T 5 http://web.fortress.svc.cluster.local >/dev/null 2>&1; then
  echo "❌ ERROR: client cannot reach web BEFORE any policy exists."
  echo "   The CNI may not be ready; wait a minute and rerun setup."
  exit 1
fi

echo ""
echo "📋 Current state:"
kubectl -n fortress get pods,svc,netpol
echo ""
echo "✅ Environment ready (client->web confirmed open). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 01 ==="

check "netpol deny-all exists"            "$(jp netpol deny-all -n fortress -o jsonpath='{.metadata.name}')" "deny-all"
check "deny-all selects all pods"         "$(jp netpol deny-all -n fortress -o jsonpath='{.spec.podSelector}')" "{}"
TYPES=$(jp netpol deny-all -n fortress -o jsonpath='{.spec.policyTypes[*]}')
case "$TYPES" in
  *Ingress*Egress*|*Egress*Ingress*) ok "deny-all covers Ingress and Egress" ;;
  *) bad "deny-all covers Ingress and Egress (got: '${TYPES:-<none>}')" ;;
esac

check "netpol allow-dns exists"           "$(jp netpol allow-dns -n fortress -o jsonpath='{.metadata.name}')" "allow-dns"
check "allow-dns selects all pods"        "$(jp netpol allow-dns -n fortress -o jsonpath='{.spec.podSelector}')" "{}"
DNSPORTS=$(jp netpol allow-dns -n fortress -o jsonpath='{range .spec.egress[*].ports[*]}{.protocol}:{.port} {end}')
case "$DNSPORTS" in
  *UDP:53*TCP:53*|*TCP:53*UDP:53*) ok "allow-dns allows 53 on UDP and TCP" ;;
  *) bad "allow-dns allows 53 on UDP and TCP (got: '${DNSPORTS:-<none>}')" ;;
esac

# behavior: HTTP blocked, DNS alive
if kubectl -n fortress exec client -- wget -qO- -T 4 http://web.fortress.svc.cluster.local >/dev/null 2>&1; then
  bad "client -> web HTTP is blocked (still reachable)"
else
  ok "client -> web HTTP is blocked"
fi
if kubectl -n fortress exec client -- nslookup kubernetes.default.svc.cluster.local >/dev/null 2>&1; then
  ok "client can still resolve DNS"
else
  bad "client can still resolve DNS (lookup failed; is port 53 UDP+TCP allowed?)"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 01..."
kubectl delete ns fortress --ignore-not-found 2>/dev/null || true
echo "✅ Scenario 01 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
