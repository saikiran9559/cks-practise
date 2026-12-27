#!/usr/bin/env bash
# Solution for 02-sbom-generate-and-scan
#
# Diagnosis path:
#   trivy image --help | grep -A2 format   -> shows the format names:
#     table, json, sarif, cyclonedx, spdx, spdx-json, github, cosign-vuln
#   The two SBOM formats asked for map to: spdx-json and cyclonedx.
#   Step 3 is a different SUBCOMMAND: trivy sbom <file> treats the file
#   as the scan input; trivy image would rescan the registry image and
#   the verifier rejects that (ArtifactName must be the sbom file).
set -euo pipefail

OUT=/opt/candidate/sbom

# 1. SPDX JSON SBOM of nginx:1.27-alpine
trivy image --format spdx-json -o "$OUT/sbom1.spdx.json" nginx:1.27-alpine

# 2. CycloneDX SBOM of busybox:1.36
trivy image --format cyclonedx -o "$OUT/sbom2.cdx.json" busybox:1.36

# 3. scan the SBOM (not the image), HIGH+CRITICAL, JSON out
#    severities are comma-joined with no spaces
trivy sbom --severity HIGH,CRITICAL --format json \
  -o "$OUT/scan-result.json" "$OUT/sbom1.spdx.json"

echo "done; run: bash lab.sh verify"
