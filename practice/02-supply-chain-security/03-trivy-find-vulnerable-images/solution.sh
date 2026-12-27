#!/usr/bin/env bash
# Solution for 03-trivy-find-vulnerable-images
#
# Diagnosis path:
#   1. List what runs where:
#        kubectl -n shipping get deploy \
#          -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.template.spec.containers[0].image}{"\n"}{end}'
#   2. Scan each image. --exit-code 1 turns "has CRITICALs" into a shell
#      condition, -q/--no-progress keep output readable:
#        trivy image --severity CRITICAL --exit-code 1 -q <image>
#   3. Scale the hits to 0, collect names, sort into the answer file.
set -euo pipefail

NS=shipping
ANSWER=/opt/candidate/shipping-vulnerable.txt

: > /tmp/vuln-names.txt

kubectl -n $NS get deploy \
  -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.template.spec.containers[0].image}{"\n"}{end}' \
| while read -r NAME IMG; do
    echo "scanning $NAME -> $IMG"
    if trivy image --severity CRITICAL --exit-code 1 -q --no-progress "$IMG" >/dev/null 2>&1; then
      echo "  clean"
    else
      echo "  CRITICAL findings -> scaling to 0"
      # scale, never delete: the task (and real exams) dictate the verb
      kubectl -n $NS scale deploy "$NAME" --replicas=0
      echo "$NAME" >> /tmp/vuln-names.txt
    fi
  done

# alphabetical order is part of the grading
sort /tmp/vuln-names.txt > "$ANSWER"
rm -f /tmp/vuln-names.txt

echo "answer file:"
cat "$ANSWER"
echo "done; run: bash lab.sh verify"
