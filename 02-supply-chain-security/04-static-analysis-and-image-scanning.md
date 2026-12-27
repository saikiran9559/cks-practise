# Static analysis and image scanning: Kubesec, KubeLinter, Trivy

When it shows up: "scan these manifests and fix the highest-severity
finding", "find which of these images has CRITICAL CVEs and scale
that deployment to 0", "use kubesec to score this pod". Docs: trivy
docs are allowed in the exam (aquasecurity.github.io/trivy); kubesec.io
and kube-linter docs exist but memorize the one-liners.

## Trivy (images and filesystems)

```bash
# the exam staple: findings filtered to what the task names
trivy image --severity HIGH,CRITICAL nginx:1.27

# quiet pass/fail use in scripts
trivy image --severity CRITICAL --exit-code 1 -q nginx:1.27

# scan every image used in a namespace
kubectl -n apps get pods -o jsonpath='{range .items[*]}{.spec.containers[*].image}{"\n"}{end}' \
  | sort -u | while read -r img; do echo "== $img"; trivy image --severity CRITICAL -q "$img" | tail -5; done
```

Typical task: four deployments, find the ones whose image has a given
CVE or any CRITICAL, then `kubectl scale deploy <bad> --replicas=0`
(or delete, exactly as dictated).

## Kubesec (risk-scores a single manifest)

```bash
kubesec scan pod.yaml          # local binary; JSON out
# or the hosted service:
curl -sSX POST --data-binary @pod.yaml https://v2.kubesec.io/scan
```

Output: a `score`, plus `critical` (negative findings like
`privileged: true`, `hostNetwork`) and `advise` (hardening ideas like
runAsNonRoot, readOnlyRootFilesystem, drop capabilities). Task shape:
"raise the score / remove all critical findings": edit the manifest,
rescan, confirm `critical` is empty.

## KubeLinter (lints manifests and charts)

```bash
kube-linter lint deploy.yaml
kube-linter lint ./manifests/     # whole directory
kube-linter checks list           # what it can flag
```

Findings read like "container does not have a read-only root file
system", "runs as root": fix the YAML it points at, re-lint until
clean (or until the named checks pass).

## Traps

- Fix exactly what the task asks; a kubesec "advise" item is optional
  unless the task says to clear it.
- Trivy scans the IMAGE, kubesec/kube-linter scan the MANIFEST; if
  the task says "workload configuration", reach for
  kubesec/kube-linter, not trivy.
- `--severity` values are comma-joined with no spaces.
