#!/usr/bin/env bash
set -euo pipefail
# Solution for scenario 02: custom Falco rule output
#
# Diagnosis path:
# 1. The stock rule lives in /etc/falco/falco_rules.yaml. Find it:
#    grep -n -A12 'rule: Terminal shell in container' /etc/falco/falco_rules.yaml
# 2. Overriding = copy the WHOLE rule block into
#    /etc/falco/falco_rules.local.yaml with the same rule name, change
#    only the output. falco.yaml loads falco_rules.yaml first, then the
#    local file, so same-name rules in the local file win.
# 3. Restart falco, trigger with an INTERACTIVE exec (the condition
#    includes proc.tty != 0, so a tty is required), grab the journal line.

FALCO_UNIT=$(cat /tmp/.cks03-falco-unit 2>/dev/null || echo falco-modern-bpf.service)

# step 2: write the override. Condition below matches the stock rule's
# intent (shell process with a tty inside a container); keeping the
# original condition verbatim from your falco_rules.yaml is also fine.
COND=$(awk '/^- rule: Terminal shell in container$/,/^  output/' /etc/falco/falco_rules.yaml \
  | sed -n '/condition:/,/output:/p' | sed '$d')

cat > /etc/falco/falco_rules.local.yaml <<EOF
# override of the stock rule: same name, custom output
- rule: Terminal shell in container
  desc: A shell was used as the entrypoint/exec point into a container with an attached terminal (custom output)
$COND
  output: >
    FALCO_CKS time=%evt.time user=%user.name container_id=%container.id pod=%k8s.pod.name
  priority: NOTICE
EOF

systemctl restart "$FALCO_UNIT"
sleep 3
systemctl is-active --quiet "$FALCO_UNIT" || { echo "falco failed to restart; check journalctl -u $FALCO_UNIT"; exit 1; }

# step 3: trigger. 'script' fakes a tty so kubectl exec -it works
# non-interactively; by hand you would just: kubectl exec -it ... -- sh
script -qec "kubectl exec -it shell-target -n team-silver -- sh -c exit" /dev/null >/dev/null || true
sleep 5

# step 4: capture one alert line
mkdir -p /opt/course/falco
journalctl -u "$FALCO_UNIT" --no-pager | grep 'FALCO_CKS' | tail -1 > /opt/course/falco/shell-alert.txt
cat /opt/course/falco/shell-alert.txt

echo "done; run: bash lab.sh verify"
