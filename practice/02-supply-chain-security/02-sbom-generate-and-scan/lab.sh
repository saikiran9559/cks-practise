#!/usr/bin/env bash
# supply-chain-security/02-sbom-generate-and-scan - combined lab runner
# Usage: bash lab.sh setup|verify|cleanup

OUT=/opt/candidate/sbom

install_trivy() {
  command -v trivy >/dev/null 2>&1 && return 0
  echo "📦 installing trivy..."
  curl -sfL https://raw.githubusercontent.com/aquasecurity/trivy/main/contrib/install.sh \
    | sudo sh -s -- -b /usr/local/bin
  command -v trivy >/dev/null 2>&1 || { echo "❌ trivy install failed"; exit 1; }
}

install_jq() {
  command -v jq >/dev/null 2>&1 && return 0
  sudo apt-get update -qq && sudo apt-get install -y -qq jq
}

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 02: SBOM generation..."

install_trivy
install_jq

sudo mkdir -p "$OUT"
sudo rm -f "$OUT"/sbom1.spdx.json "$OUT"/sbom2.cdx.json "$OUT"/scan-result.json
sudo chmod 777 "$OUT"

# prove the environment: trivy answers and the dir is writable
trivy --version >/dev/null || { echo "❌ trivy not runnable"; exit 1; }
touch "$OUT/.writetest" && rm -f "$OUT/.writetest"

echo ""
echo "📋 Output directory: $OUT (empty)"
ls -la "$OUT"
echo ""
echo "✅ Environment ready. Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }

echo "=== Verifying scenario 02 ==="

# 1. SPDX
if [ -s "$OUT/sbom1.spdx.json" ] && jq -e . "$OUT/sbom1.spdx.json" >/dev/null 2>&1; then
  V=$(jq -r '.spdxVersion // empty' "$OUT/sbom1.spdx.json")
  case "$V" in
    SPDX-*) ok "sbom1.spdx.json is SPDX JSON ($V)" ;;
    *)      bad "sbom1.spdx.json is SPDX JSON (got spdxVersion: '${V:-<none>}')" ;;
  esac
  N=$(jq -r '.name // empty' "$OUT/sbom1.spdx.json")
  case "$N" in
    *nginx*) ok "sbom1 describes nginx:1.27-alpine" ;;
    *)       bad "sbom1 describes nginx:1.27-alpine (got name: '${N:-<none>}')" ;;
  esac
else
  bad "sbom1.spdx.json exists and parses as JSON"
  bad "sbom1 describes nginx:1.27-alpine (file missing/invalid)"
fi

# 2. CycloneDX
if [ -s "$OUT/sbom2.cdx.json" ] && jq -e . "$OUT/sbom2.cdx.json" >/dev/null 2>&1; then
  B=$(jq -r '.bomFormat // empty' "$OUT/sbom2.cdx.json")
  if [ "$B" = "CycloneDX" ]; then
    ok "sbom2.cdx.json is CycloneDX"
  else
    bad "sbom2.cdx.json is CycloneDX (got bomFormat: '${B:-<none>}')"
  fi
  C=$(jq -r '.metadata.component.name // empty' "$OUT/sbom2.cdx.json")
  case "$C" in
    *busybox*) ok "sbom2 describes busybox:1.36" ;;
    *)         bad "sbom2 describes busybox:1.36 (got component: '${C:-<none>}')" ;;
  esac
else
  bad "sbom2.cdx.json exists and parses as JSON"
  bad "sbom2 describes busybox:1.36 (file missing/invalid)"
fi

# 3. scan of the SBOM
if [ -s "$OUT/scan-result.json" ] && jq -e . "$OUT/scan-result.json" >/dev/null 2>&1; then
  ok "scan-result.json exists and parses as JSON"
  # trivy json output carries ArtifactType; an SBOM scan reports the sbom file
  AT=$(jq -r '.ArtifactType // empty' "$OUT/scan-result.json")
  AN=$(jq -r '.ArtifactName // empty' "$OUT/scan-result.json")
  if echo "$AT$AN" | grep -qiE 'spdx|sbom|cyclonedx|sbom1'; then
    ok "scan input was the SBOM file (ArtifactName: $AN)"
  else
    bad "scan input was the SBOM file (got ArtifactType: '$AT', ArtifactName: '$AN'; scanning the image directly does not count)"
  fi
  jq -e '.Results' "$OUT/scan-result.json" >/dev/null 2>&1 \
    && ok "scan output contains Results" \
    || bad "scan output contains Results (is it trivy --format json output?)"
else
  bad "scan-result.json exists and parses as JSON"
  bad "scan input was the SBOM file (file missing/invalid)"
  bad "scan output contains Results (file missing/invalid)"
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 02..."
sudo rm -rf "$OUT"
echo "✅ Scenario 02 cleaned up (trivy left installed for other drills)."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
