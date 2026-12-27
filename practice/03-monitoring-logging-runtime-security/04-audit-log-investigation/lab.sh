#!/usr/bin/env bash
command -v kubectl >/dev/null 2>&1 || { echo "❌ kubectl not found: run this on a Kubernetes playground (KillerCoda kubeadm), not plain Ubuntu."; exit 1; }
# monitoring-logging-runtime-security/04-audit-log-investigation - combined lab runner
# Usage: bash lab.sh setup     (plant the scenario; resets any previous attempt)
#        bash lab.sh incident  (run AFTER Part A: generates the secret access events)
#        bash lab.sh verify    (grade your work; exit 0 = all green)
#        bash lab.sh cleanup   (full reset, restores the apiserver manifest)

NS=audit-lab
SECRET=vault-token
CULPRIT_SA=vault-sweeper            # do not peek; the audit log is the exercise
DECOY1=archive-bot
DECOY2=metrics-agent
MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml
BACKUP=/tmp/kube-apiserver.yaml.cks03-04.orig
POLICY=/etc/kubernetes/audit/policy.yaml
LOG=/var/log/kubernetes/audit/audit.log
ANSWER_FILE=/opt/course/audit/deleter.txt

wait_apiserver() {
  local i
  for i in $(seq 1 60); do
    [ "$(kubectl get --raw /healthz 2>/dev/null)" = "ok" ] && return 0
    sleep 3
  done
  return 1
}

do_setup() {
set -euo pipefail
echo "🔧 Setting up scenario 04: audit log investigation..."

# restore a pristine apiserver if a previous run (or attempt) changed it
if [ -f "$BACKUP" ]; then
  cp "$BACKUP" "$MANIFEST"
  echo "⏳ Restoring pristine apiserver manifest and waiting for it..."
  wait_apiserver || { echo "❌ apiserver did not come back after restore"; exit 1; }
else
  cp "$MANIFEST" "$BACKUP"
fi

rm -rf /etc/kubernetes/audit /var/log/kubernetes/audit /opt/course/audit
mkdir -p /etc/kubernetes/audit /opt/course/audit

cat > "$POLICY" <<'EOF'
apiVersion: audit.k8s.io/v1
kind: Policy
# TODO: complete this policy per the task:
#  - omit the RequestReceived stage
#  - secrets (core group) at Metadata, cluster-wide
#  - configmaps in namespace audit-lab at RequestResponse
#  - user system:kube-proxy not logged at all
#  - everything else at Metadata
rules: []
EOF

kubectl delete ns "$NS" --ignore-not-found --wait=true 2>/dev/null || true
kubectl create namespace "$NS"
kubectl -n "$NS" create secret generic "$SECRET" --from-literal=token=sv-4921-alpha

# three SAs with identical permissions; only one will use delete
for SA in "$CULPRIT_SA" "$DECOY1" "$DECOY2"; do
  kubectl -n "$NS" create sa "$SA"
done
kubectl -n "$NS" create role secret-ops --verb=get,list,delete --resource=secrets
for SA in "$CULPRIT_SA" "$DECOY1" "$DECOY2"; do
  kubectl -n "$NS" create rolebinding "${SA}-rb" --role=secret-ops --serviceaccount="$NS:$SA"
done

# prove the planted state: no auditing yet, skeleton in place, secret there
if grep -q 'audit-policy-file' "$MANIFEST"; then
  echo "❌ ERROR: apiserver already has audit flags; backup/restore failed. Rerun setup."
  exit 1
fi
kubectl -n "$NS" get secret "$SECRET" >/dev/null

echo ""
echo "📋 Namespace $NS:"
kubectl -n "$NS" get sa,secret
echo ""
echo "✅ Environment ready. Start your timer!"
echo "   Part A first; then run: bash lab.sh incident"
}

do_incident() {
set -euo pipefail
echo "🎬 Generating the incident..."

# refuse to run before Part A is done, otherwise nothing gets logged
grep -q -- "--audit-policy-file=$POLICY" "$MANIFEST" 2>/dev/null \
  || { echo "❌ apiserver has no --audit-policy-file flag yet; finish Part A first."; exit 1; }
[ -s "$LOG" ] \
  || { echo "❌ $LOG missing or empty; finish Part A (and check the log volumeMount) first."; exit 1; }
kubectl get --raw /healthz >/dev/null 2>&1 \
  || { echo "❌ apiserver not healthy; fix Part A first."; exit 1; }

# idempotent: recreate the secret if a previous incident already deleted it
kubectl -n "$NS" get secret "$SECRET" >/dev/null 2>&1 \
  || kubectl -n "$NS" create secret generic "$SECRET" --from-literal=token=sv-4921-alpha

API=https://127.0.0.1:6443
CA=/etc/kubernetes/pki/ca.crt
as_sa() {  # as_sa <sa> <kubectl args...>
  local SA=$1; shift
  local TOK
  TOK=$(kubectl -n "$NS" create token "$SA" --duration=10m)
  kubectl --server="$API" --certificate-authority="$CA" --token="$TOK" "$@"
}

# decoy traffic: reads only
as_sa "$DECOY1" -n "$NS" get secrets >/dev/null
as_sa "$DECOY2" -n "$NS" get secret "$SECRET" >/dev/null
# the actual incident
as_sa "$CULPRIT_SA" -n "$NS" delete secret "$SECRET" >/dev/null

# prove the event landed in the audit log (policy may be wrong otherwise)
sleep 3
FOUND=""
for _ in $(seq 1 10); do
  if grep '"verb":"delete"' "$LOG" 2>/dev/null | grep -q "$SECRET"; then FOUND=yes; break; fi
  sleep 2
done
if [ -z "$FOUND" ]; then
  echo "❌ The delete happened but never reached $LOG."
  echo "   Your policy likely drops secret events (rule order? level None too broad?)."
  echo "   Fix the policy, wait for the apiserver, then rerun: bash lab.sh incident"
  exit 1
fi

echo "✅ Incident generated and captured in the audit log. Investigate (Part B)."
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }
check(){ [ "$2" = "$3" ] && ok "$1" || bad "$1 (got: '${2:-<none>}', want: '$3')"; }

echo "=== Verifying scenario 04 ==="

for FLAG in \
  "--audit-policy-file=$POLICY" \
  "--audit-log-path=$LOG" \
  "--audit-log-maxage=10" \
  "--audit-log-maxbackup=5" \
  "--audit-log-maxsize=100"; do
  if grep -q -- "$FLAG" "$MANIFEST" 2>/dev/null; then
    ok "apiserver flag $FLAG"
  else
    bad "apiserver flag missing: $FLAG"
  fi
done

if grep -q 'path: /etc/kubernetes/audit' "$MANIFEST" && grep -q 'path: /var/log/kubernetes/audit' "$MANIFEST"; then
  ok "hostPath volumes for policy dir and log dir present"
else
  bad "hostPath volumes for /etc/kubernetes/audit and /var/log/kubernetes/audit not both present"
fi

check "apiserver healthy" "$(kubectl get --raw /healthz 2>/dev/null)" "ok"

# policy semantics (window greps; each dictated rule must exist)
P=$(cat "$POLICY" 2>/dev/null)
echo "$P" | grep -q 'RequestReceived' && echo "$P" | grep -q 'omitStages' \
  && ok "RequestReceived stage omitted" || bad "RequestReceived not omitted via omitStages"
echo "$P" | grep -B6 -A6 'secrets' | grep -q 'Metadata' \
  && ok "secrets logged at Metadata" || bad "no Metadata rule for secrets"
echo "$P" | grep -B6 -A8 'configmaps' | grep -q 'RequestResponse' \
  && echo "$P" | grep -B8 -A8 'configmaps' | grep -q "$NS" \
  && ok "configmaps in $NS at RequestResponse" || bad "no RequestResponse rule for configmaps in $NS"
echo "$P" | grep -B6 -A6 'kube-proxy' | grep -q 'None' \
  && ok "system:kube-proxy excluded (None)" || bad "no None rule for system:kube-proxy"

if [ -s "$LOG" ] && grep -q 'auditID' "$LOG" 2>/dev/null; then
  ok "audit.log exists and holds events"
else
  bad "audit.log missing or empty at $LOG"
fi

GOT=$(tr -d '[:space:]' < "$ANSWER_FILE" 2>/dev/null)
check "deleter.txt names the culprit" "$GOT" "system:serviceaccount:$NS:$CULPRIT_SA"

if kubectl -n "$NS" get secret "$SECRET" >/dev/null 2>&1; then
  bad "secret $SECRET exists (deleted event missing, or it was recreated)"
else
  ok "secret $SECRET is gone and stayed gone"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 04..."
if [ -f "$BACKUP" ]; then
  cp "$BACKUP" "$MANIFEST" 2>/dev/null || true
  rm -f "$BACKUP"
  echo "⏳ Waiting for the restored apiserver..."
  wait_apiserver || echo "⚠️  apiserver still recovering; give it a minute"
fi
kubectl delete ns "$NS" --ignore-not-found 2>/dev/null || true
rm -rf /etc/kubernetes/audit /var/log/kubernetes/audit /opt/course/audit
echo "✅ Scenario 04 cleaned up."
}

case "${1:-}" in
  setup)    do_setup ;;
  incident) do_incident ;;
  verify)   do_verify ;;
  cleanup)  do_cleanup ;;
  *) echo "Usage: bash $0 {setup|incident|verify|cleanup}"; exit 2 ;;
esac
