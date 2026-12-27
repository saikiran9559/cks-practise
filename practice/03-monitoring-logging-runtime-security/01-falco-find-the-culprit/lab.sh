#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# monitoring-logging-runtime-security/01-falco-find-the-culprit - combined lab runner
# Usage: bash lab.sh setup    (plant the scenario, prove it, start your timer)
#        bash lab.sh verify   (grade your work; exit 0 = all green)
#        bash lab.sh cleanup  (full reset, removes everything setup created)

NS=team-purple
CULPRIT=beta-api            # the one that reads /etc/shadow
INNOCENT1=alpha-api
INNOCENT2=gamma-api
ANSWER_FILE=/opt/course/falco/culprit.txt

# Install falco from the official apt repo if missing, start the modern
# eBPF service, and record which unit we use. Idempotent.
ensure_falco() {
  if ! command -v falco >/dev/null 2>&1; then
    echo "📦 Installing Falco (official apt repo, 1-2 min)..."
    curl -fsSL https://falco.org/repo/falcosecurity-packages.asc \
      | gpg --dearmor --yes -o /usr/share/keyrings/falco-archive-keyring.gpg \
      || { echo "❌ could not fetch falco repo key; check network and rerun setup"; exit 1; }
    echo "deb [signed-by=/usr/share/keyrings/falco-archive-keyring.gpg] https://download.falco.org/packages/deb stable main" \
      > /etc/apt/sources.list.d/falcosecurity.list
    apt-get update -qq
    FALCO_FRONTEND=noninteractive DEBIAN_FRONTEND=noninteractive \
      apt-get install -y falco >/dev/null \
      || { echo "❌ falco package install failed; rerun setup"; exit 1; }
    touch /tmp/.cks03-falco-installed
  fi
  FALCO_UNIT=falco-modern-bpf.service
  systemctl list-unit-files 2>/dev/null | grep -q '^falco-modern-bpf' || FALCO_UNIT=falco.service
  if ! systemctl is-active --quiet "$FALCO_UNIT"; then
    systemctl enable --now "$FALCO_UNIT" 2>/dev/null || systemctl start "$FALCO_UNIT" || true
    touch /tmp/.cks03-falco-started
  fi
  for _ in $(seq 1 30); do
    systemctl is-active --quiet "$FALCO_UNIT" && break
    sleep 2
  done
  systemctl is-active --quiet "$FALCO_UNIT" \
    || { echo "❌ falco service failed to start; check: journalctl -u $FALCO_UNIT"; exit 1; }
  echo "$FALCO_UNIT" > /tmp/.cks03-falco-unit
}

falco_unit() { cat /tmp/.cks03-falco-unit 2>/dev/null || echo falco-modern-bpf.service; }

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 01: Falco culprit hunt..."

ensure_falco

# clean reruns
kubectl delete ns "$NS" --ignore-not-found --wait=true 2>/dev/null || true
rm -f "$ANSWER_FILE"
mkdir -p /opt/course/falco
kubectl create namespace "$NS"

# three lookalikes; only $CULPRIT reads /etc/shadow in a loop
for D in "$INNOCENT1" "$INNOCENT2"; do
kubectl -n "$NS" apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata: {name: $D, labels: {team: purple}}
spec:
  replicas: 1
  selector: {matchLabels: {app: $D}}
  template:
    metadata: {labels: {app: $D}}
    spec:
      containers:
      - name: api
        image: alpine:3.20
        command: ["sh", "-c", "while true; do date > /dev/null; sleep 5; done"]
EOF
done

kubectl -n "$NS" apply -f - <<EOF
apiVersion: apps/v1
kind: Deployment
metadata: {name: $CULPRIT, labels: {team: purple}}
spec:
  replicas: 1
  selector: {matchLabels: {app: $CULPRIT}}
  template:
    metadata: {labels: {app: $CULPRIT}}
    spec:
      containers:
      - name: api
        image: alpine:3.20
        command: ["sh", "-c", "while true; do cat /etc/shadow > /dev/null 2>&1; sleep 5; done"]
EOF

kubectl -n "$NS" rollout status deploy/"$INNOCENT1" --timeout=120s
kubectl -n "$NS" rollout status deploy/"$INNOCENT2" --timeout=120s
kubectl -n "$NS" rollout status deploy/"$CULPRIT" --timeout=120s

# prove the fault: falco must actually log the sensitive-file alert
echo "⏳ Waiting for Falco to flag the malicious pod (up to 120s)..."
SINCE=$(date -d '2 minutes ago' '+%Y-%m-%d %H:%M:%S' 2>/dev/null || echo "")
SEEN=""
for _ in $(seq 1 40); do
  if journalctl -u "$(falco_unit)" --since "${SINCE:-today}" --no-pager 2>/dev/null | grep -qi 'shadow'; then
    SEEN=yes; break
  fi
  sleep 3
done
if [ -z "$SEEN" ]; then
  echo "❌ ERROR: no Falco alert about /etc/shadow appeared within 120s."
  echo "   Check: journalctl -u $(falco_unit) | tail -30   then rerun setup."
  exit 1
fi

echo ""
echo "📋 Current state:"
kubectl -n "$NS" get deploy,pods
echo ""
echo "✅ Environment ready (Falco confirmed the malicious activity). Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }
jp(){ kubectl get "$@" 2>/dev/null; }

echo "=== Verifying scenario 01 ==="

GOT=$(tr -d '[:space:]' < "$ANSWER_FILE" 2>/dev/null)
check "culprit.txt names the offender"   "$GOT" "$NS/$CULPRIT"

check "$CULPRIT scaled to 0 (spec)"      "$(jp deploy "$CULPRIT" -n "$NS" -o jsonpath='{.spec.replicas}')" "0"
PODS=$(kubectl -n "$NS" get pods -l app="$CULPRIT" --no-headers 2>/dev/null | wc -l | tr -d ' ')
check "$CULPRIT has no pods left"        "$PODS" "0"

check "$INNOCENT1 still has 1 replica"   "$(jp deploy "$INNOCENT1" -n "$NS" -o jsonpath='{.spec.replicas}')" "1"
check "$INNOCENT1 still available"       "$(jp deploy "$INNOCENT1" -n "$NS" -o jsonpath='{.status.readyReplicas}')" "1"
check "$INNOCENT2 still has 1 replica"   "$(jp deploy "$INNOCENT2" -n "$NS" -o jsonpath='{.spec.replicas}')" "1"
check "$INNOCENT2 still available"       "$(jp deploy "$INNOCENT2" -n "$NS" -o jsonpath='{.status.readyReplicas}')" "1"

if systemctl is-active --quiet "$(falco_unit)"; then
  ok "falco service still active"
else
  bad "falco service not active (got: '$(systemctl is-active "$(falco_unit)" 2>/dev/null)', want: 'active')"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 01..."
kubectl delete ns "$NS" --ignore-not-found 2>/dev/null || true
rm -rf /opt/course/falco
# falco stays installed (scenario 02 reuses it) but stop it if we started it
if [ -f /tmp/.cks03-falco-started ]; then
  systemctl stop "$(falco_unit)" 2>/dev/null || true
  rm -f /tmp/.cks03-falco-started
fi
rm -f /tmp/.cks03-falco-unit
echo "✅ Scenario 01 cleaned up (falco left installed)."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
