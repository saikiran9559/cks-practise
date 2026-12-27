#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# supply-chain-security/03-trivy-find-vulnerable-images - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

NS=shipping
ANSWER=/opt/candidate/shipping-vulnerable.txt
MARKER=/tmp/.scs03-vuln      # names of CRITICAL-affected deploys (truth, from setup-time scan)
IMGMARK=/tmp/.scs03-images   # name=image pairs planted by setup

install_trivy() {
  command -v trivy >/dev/null 2>&1 && return 0
  echo "📦 installing trivy..."
  curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh \
    | sudo sh -s -- -b /usr/local/bin
  command -v trivy >/dev/null 2>&1 || { echo "❌ trivy install failed"; exit 1; }
}

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 03: vulnerable images in 'shipping'..."

install_trivy

kubectl create namespace $NS --dry-run=client -o yaml | kubectl apply -f -
kubectl -n $NS delete deploy web-old cache-old web-new tools --ignore-not-found
sudo mkdir -p /opt/candidate && sudo chmod 777 /opt/candidate
rm -f "$ANSWER" "$MARKER" "$IMGMARK"

kubectl -n $NS apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata: {name: web-old}
spec:
  replicas: 1
  selector: {matchLabels: {app: web-old}}
  template:
    metadata: {labels: {app: web-old}}
    spec:
      containers:
      - {name: nginx, image: "nginx:1.14.2-alpine"}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: cache-old}
spec:
  replicas: 1
  selector: {matchLabels: {app: cache-old}}
  template:
    metadata: {labels: {app: cache-old}}
    spec:
      containers:
      - {name: redis, image: "redis:4.0-alpine"}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: web-new}
spec:
  replicas: 1
  selector: {matchLabels: {app: web-new}}
  template:
    metadata: {labels: {app: web-new}}
    spec:
      containers:
      - {name: nginx, image: "nginx:1.27-alpine"}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: tools}
spec:
  replicas: 1
  selector: {matchLabels: {app: tools}}
  template:
    metadata: {labels: {app: tools}}
    spec:
      containers:
      - name: box
        image: "busybox:1.36"
        command: ["sh", "-c", "sleep 1d"]
EOF

# record planted images so verify can prove nothing was swapped
for D in cache-old tools web-new web-old; do
  IMG=$(kubectl -n $NS get deploy $D -o jsonpath='{.spec.template.spec.containers[0].image}')
  echo "$D=$IMG" >> "$IMGMARK"
done

# establish the TRUTH at setup time: scan each image now so grading
# matches what the student will see minutes later (CVE feeds move;
# never hardcode which image is "the bad one")
echo "🔍 pre-scanning images to compute the expected answer (1-2 min on first run)..."
: > "$MARKER"
while IFS='=' read -r D IMG; do
  if trivy image --severity CRITICAL --exit-code 1 -q --no-progress "$IMG" >/dev/null 2>&1; then
    echo "   $D ($IMG): clean"
  else
    echo "   $D ($IMG): CRITICAL findings"
    echo "$D" >> "$MARKER"
  fi
done < "$IMGMARK"
sort -o "$MARKER" "$MARKER"

# prove the scenario has teeth: at least one vulnerable and one clean
VULN=$(wc -l < "$MARKER")
if [ "$VULN" -eq 0 ]; then
  echo "❌ setup failed: no image shows CRITICAL findings; scenario pointless. Check trivy DB."
  exit 1
fi

kubectl -n $NS rollout status deploy/tools --timeout=90s >/dev/null || true

echo ""
echo "📋 Current state:"
kubectl -n $NS get deploy -o wide
echo ""
echo "✅ Environment ready ($VULN image(s) carry CRITICALs; which ones is YOUR job). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 03 ==="

if [ ! -f "$MARKER" ] || [ ! -f "$IMGMARK" ]; then
  bad "setup markers missing; rerun 'bash lab.sh setup' before grading"
  echo "=== $PASS passed, $FAIL failed ==="; return 1
fi

for D in cache-old tools web-new web-old; do
  if ! jp deploy "$D" -n $NS -o name >/dev/null; then
    bad "deployment $D still exists (deleted? task said scale, not delete)"
    continue
  fi
  IMG=$(jp deploy "$D" -n $NS -o jsonpath='{.spec.template.spec.containers[0].image}')
  WANT_IMG=$(grep "^$D=" "$IMGMARK" | cut -d= -f2-)
  [ "$IMG" = "$WANT_IMG" ] && ok "$D image unchanged ($IMG)" \
    || bad "$D image unchanged (got: '$IMG', want: '$WANT_IMG')"

  REPL=$(jp deploy "$D" -n $NS -o jsonpath='{.spec.replicas}')
  if grep -qx "$D" "$MARKER"; then
    [ "$REPL" = "0" ] && ok "$D (vulnerable) scaled to 0" \
      || bad "$D (vulnerable) scaled to 0 (got replicas: '$REPL')"
  else
    [ "$REPL" = "1" ] && ok "$D (clean) left at 1 replica" \
      || bad "$D (clean) left at 1 replica (got replicas: '$REPL')"
  fi
done

if [ -f "$ANSWER" ]; then
  GOT=$(grep -v '^$' "$ANSWER" | sort | tr '\n' ' ')
  WANT=$(tr '\n' ' ' < "$MARKER")
  if [ "$(grep -v '^$' "$ANSWER" | tr '\n' ' ')" = "$WANT" ]; then
    ok "answer file lists exactly the vulnerable deployments, sorted"
  elif [ "$GOT" = "$WANT" ]; then
    bad "answer file lists exactly the vulnerable deployments, sorted (right names, wrong order)"
  else
    bad "answer file lists exactly the vulnerable deployments, sorted (got: '$GOT', want: '$WANT')"
  fi
else
  bad "answer file $ANSWER exists"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 03..."
kubectl delete namespace $NS --ignore-not-found 2>/dev/null || true
rm -f "$ANSWER" "$MARKER" "$IMGMARK" 2>/dev/null || true
echo "✅ Scenario 03 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
