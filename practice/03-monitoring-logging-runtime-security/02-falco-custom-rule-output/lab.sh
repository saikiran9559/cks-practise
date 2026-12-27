#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# monitoring-logging-runtime-security/02-falco-custom-rule-output - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

NS=team-silver
POD=shell-target
ANSWER_FILE=/opt/course/falco/shell-alert.txt
LOCAL_RULES=/etc/falco/falco_rules.local.yaml
STOCK_RULES=/etc/falco/falco_rules.yaml
WANT_OUTPUT='FALCO_CKS time=%evt.time user=%user.name container_id=%container.id pod=%k8s.pod.name'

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
echo "🔧 Setting up scenario 02: custom Falco rule output..."

ensure_falco

# record the stock rules checksum so verify can prove it was not edited
sha256sum "$STOCK_RULES" | awk '{print $1}' > /tmp/.cks03-02-stock-sha

# reset the local rules file to a clean skeleton for reruns
cat > "$LOCAL_RULES" <<'EOF'
# Local Falco rules. Rules here OVERRIDE rules of the same name from
# /etc/falco/falco_rules.yaml. Put your customized rule below.
EOF
systemctl restart "$(falco_unit)"

kubectl delete ns "$NS" --ignore-not-found --wait=true 2>/dev/null || true
rm -f "$ANSWER_FILE"
mkdir -p /opt/course/falco
kubectl create namespace "$NS"
kubectl -n "$NS" run "$POD" --image=alpine:3.20 --command -- sh -c 'sleep 1d'
kubectl -n "$NS" wait --for=condition=Ready pod/"$POD" --timeout=120s

echo ""
echo "📋 Falco unit: $(falco_unit); target pod:"
kubectl -n "$NS" get pod "$POD"
echo ""
echo "✅ Environment ready. Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }

echo "=== Verifying scenario 02 ==="

if grep -q 'rule: Terminal shell in container' "$LOCAL_RULES" 2>/dev/null; then
  ok "local rules file overrides 'Terminal shell in container'"
else
  bad "no 'Terminal shell in container' rule in $LOCAL_RULES"
fi

# the dictated output string, tolerant of YAML folding/indentation:
# all four tokens plus the prefix must appear in the local rules file
RULESTEXT=$(tr -s ' \n' ' ' < "$LOCAL_RULES" 2>/dev/null)
for TOKEN in 'FALCO_CKS' 'time=%evt.time' 'user=%user.name' 'container_id=%container.id' 'pod=%k8s.pod.name'; do
  if echo "$RULESTEXT" | grep -qF "$TOKEN"; then
    ok "output contains '$TOKEN'"
  else
    bad "output missing '$TOKEN' in $LOCAL_RULES"
  fi
done

WANT_SHA=$(cat /tmp/.cks03-02-stock-sha 2>/dev/null)
GOT_SHA=$(sha256sum "$STOCK_RULES" 2>/dev/null | awk '{print $1}')
check "stock falco_rules.yaml untouched" "$GOT_SHA" "${WANT_SHA:-unknown}"

if systemctl is-active --quiet "$(falco_unit)"; then
  ok "falco service active"
else
  bad "falco service not active"
fi

# falco must have restarted AFTER the local rules file was written,
# otherwise the override is not loaded
RULES_T=$(stat -c %Y "$LOCAL_RULES" 2>/dev/null || echo 0)
FALCO_T=$(date -d "$(systemctl show "$(falco_unit)" -p ActiveEnterTimestamp --value 2>/dev/null)" +%s 2>/dev/null || echo 0)
if [ "$FALCO_T" -ge "$RULES_T" ] && [ "$FALCO_T" != 0 ]; then
  ok "falco restarted after the rules change"
else
  bad "falco was not restarted after editing $LOCAL_RULES"
fi

if grep -q 'FALCO_CKS' "$ANSWER_FILE" 2>/dev/null \
   && grep -q 'container_id=' "$ANSWER_FILE" 2>/dev/null \
   && grep -q "pod=$POD" "$ANSWER_FILE" 2>/dev/null; then
  ok "shell-alert.txt holds a fired custom alert for pod $POD"
else
  bad "shell-alert.txt missing or lacks FALCO_CKS/container_id/pod=$POD"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 02..."
kubectl delete ns "$NS" --ignore-not-found 2>/dev/null || true
rm -rf /opt/course/falco
# restore a pristine empty local rules file
if [ -f "$LOCAL_RULES" ]; then
  printf '# Your custom rules!\n' > "$LOCAL_RULES"
  systemctl restart "$(falco_unit)" 2>/dev/null || true
fi
if [ -f /tmp/.cks03-falco-started ]; then
  systemctl stop "$(falco_unit)" 2>/dev/null || true
  rm -f /tmp/.cks03-falco-started
fi
rm -f /tmp/.cks03-02-stock-sha /tmp/.cks03-falco-unit
echo "✅ Scenario 02 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
