#!/usr/bin/env bash
set -euo pipefail
# Solution for scenario 01: Falco culprit hunt
#
# Diagnosis path:
# 1. Find the falco unit:          systemctl list-units | grep -i falco
#    (modern installs run falco-modern-bpf.service)
# 2. Read past alerts:             journalctl -u falco-modern-bpf --no-pager | tail -50
#    One alert repeats every ~5s: the stock rule for sensitive file
#    reads, and its output names /etc/shadow plus the container.
# 3. The alert carries k8s.pod.name (or at least the container id).
#    Pod name beta-api-<hash>-<hash> maps to deployment beta-api.
#    If you only have a container id:  crictl ps --id <id>  shows the
#    pod name and namespace.
# 4. Record the answer, scale the deployment to 0, leave the rest.

FALCO_UNIT=$(cat /tmp/.cks03-falco-unit 2>/dev/null || echo falco-modern-bpf.service)

# step 2+3: pull the deployment name straight out of the alert stream.
# The alert line contains the pod name; strip the replicaset hash to
# get the deployment. grep -o keeps only the matching token.
ALERT_LINE=$(journalctl -u "$FALCO_UNIT" --no-pager | grep -i 'shadow' | tail -1)
echo "alert: $ALERT_LINE"

# Most falco outputs include k8s.pod.name; fall back to crictl mapping
POD=$(echo "$ALERT_LINE" | grep -oE 'beta-api-[a-z0-9]+-[a-z0-9]+|alpha-api-[a-z0-9]+-[a-z0-9]+|gamma-api-[a-z0-9]+-[a-z0-9]+' | head -1 || true)
if [ -z "$POD" ]; then
  # fall back: container id from the alert -> crictl -> pod name
  CID=$(echo "$ALERT_LINE" | grep -oE 'container_id=[a-f0-9]+|[a-f0-9]{12}' | head -1 | sed 's/container_id=//')
  POD=$(crictl ps --id "$CID" -o json 2>/dev/null | grep -o '"io.kubernetes.pod.name": *"[^"]*"' | head -1 | cut -d'"' -f4)
fi
DEPLOY=$(echo "$POD" | sed -E 's/-[a-z0-9]+-[a-z0-9]+$//')
echo "culprit deployment: $DEPLOY"

mkdir -p /opt/course/falco
echo "team-purple/$DEPLOY" > /opt/course/falco/culprit.txt

kubectl -n team-purple scale deploy "$DEPLOY" --replicas=0

echo "done; run: bash lab.sh verify"
