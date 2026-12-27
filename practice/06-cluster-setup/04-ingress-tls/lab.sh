#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# 06-cluster-setup/04-ingress-tls - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

INGRESS_NGINX_URL="https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.12.0/deploy/static/provider/baremetal/deploy.yaml"
TAINT_MARKER=/tmp/.cks06-04-untainted

https_nodeport() {
  kubectl -n ingress-nginx get svc ingress-nginx-controller \
    -o jsonpath='{.spec.ports[?(@.name=="https")].nodePort}' 2>/dev/null
}

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 04: ingress TLS..."
[ "$(id -u)" = 0 ] || { echo "❌ run as root on the controlplane"; exit 1; }

# single-node playgrounds are usually untainted; untaint defensively
NODE=$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}')
if kubectl get node "$NODE" -o jsonpath='{.spec.taints[*].key}' | grep -q control-plane; then
  kubectl taint node "$NODE" node-role.kubernetes.io/control-plane:NoSchedule- || true
  touch "$TAINT_MARKER"
fi

# ingress-nginx (idempotent: apply is safe to re-run)
if ! kubectl get ns ingress-nginx >/dev/null 2>&1; then
  echo "   installing ingress-nginx (takes ~2 min)..."
fi
kubectl apply -f "$INGRESS_NGINX_URL" >/dev/null
kubectl -n ingress-nginx rollout status deploy/ingress-nginx-controller --timeout=240s

# the app
kubectl delete ns web --ignore-not-found --wait=true 2>/dev/null || true
kubectl create namespace web
kubectl -n web create deployment web --image=nginx:1.27 --port=80
kubectl -n web expose deployment web --name=web-svc --port=80 --target-port=80
kubectl -n web rollout status deploy/web --timeout=120s

# the cert material the student must use
mkdir -p /root/tls
rm -f /root/tls/secure.crt /root/tls/secure.key
openssl req -x509 -newkey rsa:2048 -nodes -days 365 \
  -keyout /root/tls/secure.key -out /root/tls/secure.crt \
  -subj "/CN=secure.example.com" >/dev/null 2>&1

# prove the controller answers (fake cert, 404 is fine at this point)
NP=$(https_nodeport)
[ -n "$NP" ] || { echo "❌ ERROR: no https NodePort on ingress-nginx-controller"; exit 1; }
if ! curl -ks -o /dev/null --max-time 10 "https://127.0.0.1:${NP}/"; then
  echo "❌ ERROR: ingress controller not answering on NodePort ${NP}"; exit 1
fi

echo ""
echo "📋 Controller https NodePort: ${NP}"
kubectl -n web get all
echo ""
echo "✅ Environment ready (controller answering, cert material in /root/tls). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 04 ==="

check "secret web-tls exists and is TLS type" "$(jp secret web-tls -n web -o jsonpath='{.type}')" "kubernetes.io/tls"
check "ingress web-ing exists"           "$(jp ingress web-ing -n web -o jsonpath='{.metadata.name}')" "web-ing"
check "ingressClassName is nginx"        "$(jp ingress web-ing -n web -o jsonpath='{.spec.ingressClassName}')" "nginx"
check "rule host is secure.example.com"  "$(jp ingress web-ing -n web -o jsonpath='{.spec.rules[0].host}')" "secure.example.com"
check "backend is web-svc:80"            "$(jp ingress web-ing -n web -o jsonpath='{.spec.rules[0].http.paths[0].backend.service.name}:{.spec.rules[0].http.paths[0].backend.service.port.number}')" "web-svc:80"
check "tls block uses secret web-tls"    "$(jp ingress web-ing -n web -o jsonpath='{.spec.tls[0].secretName}')" "web-tls"
check "tls block covers the host"        "$(jp ingress web-ing -n web -o jsonpath='{.spec.tls[0].hosts[0]}')" "secure.example.com"

NP=$(https_nodeport)
if [ -z "$NP" ]; then
  bad "controller https NodePort found"
else
  sleep 3   # give the controller a moment to load the cert
  CODE=$(curl -ks -o /dev/null -w '%{http_code}' --max-time 10 \
    --resolve "secure.example.com:${NP}:127.0.0.1" "https://secure.example.com:${NP}/")
  check "HTTPS request returns 200" "$CODE" "200"

  SUBJ=$(echo | openssl s_client -connect "127.0.0.1:${NP}" \
    -servername secure.example.com 2>/dev/null | openssl x509 -noout -subject 2>/dev/null)
  case "$SUBJ" in
    *secure.example.com*) ok "served certificate is the provided one ($SUBJ)" ;;
    *) bad "served certificate is the provided one (got: '${SUBJ:-<none>}'; fake cert = tls block/secret wiring wrong)" ;;
  esac
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 04..."
kubectl delete ns web --ignore-not-found 2>/dev/null || true
kubectl delete -f "$INGRESS_NGINX_URL" --ignore-not-found 2>/dev/null || true
rm -rf /root/tls || true
if [ -f "$TAINT_MARKER" ]; then
  NODE=$(kubectl get nodes -o jsonpath='{.items[0].metadata.name}' 2>/dev/null)
  kubectl taint node "$NODE" node-role.kubernetes.io/control-plane:NoSchedule 2>/dev/null || true
  rm -f "$TAINT_MARKER" || true
fi
echo "✅ Scenario 04 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
