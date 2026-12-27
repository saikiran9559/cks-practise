#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 && [ "$(uname -s)" = "Linux" ] || { echo "❌ run this on a Kubernetes playground (KillerCoda kubeadm), not your workstation."; exit 1; }
# 05-system-hardening/04-apparmor-deny-write - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

PROFILE_FILE=/etc/apparmor.d/k8s-deny-write
PROFILE=k8s-deny-write
NS=secured

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 04: AppArmor deny-write..."

command -v apparmor_parser >/dev/null 2>&1 || { apt-get update -qq && apt-get install -y -qq apparmor apparmor-utils; }

cat > "$PROFILE_FILE" <<'EOS'
#include <tunables/global>

profile k8s-deny-write flags=(attach_disconnected) {
  #include <abstractions/base>

  file,
  # readable world, unwritable world:
  deny /** w,
}
EOS

# reruns: make sure the profile starts UNLOADED (loading it is the task)
apparmor_parser -R "$PROFILE_FILE" 2>/dev/null || true

kubectl create namespace "$NS" --dry-run=client -o yaml | kubectl apply -f - >/dev/null
kubectl -n "$NS" delete deployment deny-write --ignore-not-found >/dev/null

kubectl apply -f - >/dev/null <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: deny-write
  namespace: secured
spec:
  replicas: 1
  selector:
    matchLabels:
      app: deny-write
  template:
    metadata:
      labels:
        app: deny-write
    spec:
      containers:
      - name: app
        image: busybox:1.36
        command: ["sh", "-c", "sleep 1d"]
EOF
kubectl -n "$NS" rollout status deployment/deny-write --timeout=120s >/dev/null

# prove the starting state: profile staged on disk but NOT in the kernel
if grep -q "^${PROFILE} " /sys/kernel/security/apparmor/profiles 2>/dev/null; then
  echo "❌ ERROR: profile already loaded; expected it unloaded. Rerun setup."
  exit 1
fi
[ -f "$PROFILE_FILE" ] || { echo "❌ ERROR: $PROFILE_FILE missing."; exit 1; }

echo ""
echo "✅ Environment ready (profile staged but NOT loaded). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 04 ==="

if grep -q "^${PROFILE} (enforce)" /sys/kernel/security/apparmor/profiles 2>/dev/null; then
  ok "profile $PROFILE loaded in enforce mode"
else
  bad "profile $PROFILE loaded in enforce mode (not found in kernel profile list)"
fi

check "deployment deny-write ready" \
  "$(jp deployment deny-write -n "$NS" -o jsonpath='{.status.readyReplicas}')" "1"

if jp pod -n "$NS" -l app=deny-write -o json | grep -q "$PROFILE"; then
  ok "pod references profile $PROFILE (securityContext)"
else
  bad "pod references profile $PROFILE (no reference found in pod spec)"
fi

WOUT=$(kubectl exec -n "$NS" deploy/deny-write -- sh -c 'echo x > /tmp/probe' 2>&1)
if [ $? -ne 0 ] && echo "$WOUT" | grep -qi 'permission denied'; then
  ok "write inside container blocked (Permission denied)"
else
  bad "write inside container blocked (write unexpectedly succeeded or wrong error: '$WOUT')"
fi

if kubectl exec -n "$NS" deploy/deny-write -- cat /etc/hostname >/dev/null 2>&1; then
  ok "read inside container still works"
else
  bad "read inside container still works (cat /etc/hostname failed)"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 04..."
kubectl -n "$NS" delete deployment deny-write --ignore-not-found 2>/dev/null || true
kubectl delete namespace "$NS" --ignore-not-found 2>/dev/null || true
apparmor_parser -R "$PROFILE_FILE" 2>/dev/null || true
rm -f "$PROFILE_FILE" || true
echo "✅ Scenario 04 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
