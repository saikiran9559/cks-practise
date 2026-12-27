#!/usr/bin/env bash
# supply-chain-security/01-dockerfile-hardening - combined lab runner
# Usage: bash lab.sh setup    (plant the scenario, prove it, start your timer)
#        bash lab.sh verify   (grade your work; exit 0 = all green)
#        bash lab.sh cleanup  (full reset)

DF=/opt/labs/supply/Dockerfile

do_setup() {
set -euo pipefail

echo "🔧 Setting up scenario 01: insecure Dockerfile..."

sudo mkdir -p /opt/labs/supply

# the app file the Dockerfile copies; keeps an optional build honest
sudo tee /opt/labs/supply/app.sh >/dev/null <<'APP'
#!/bin/sh
echo "app starting; API_TOKEN is ${API_TOKEN:-unset}"
exec sleep 3600
APP

# the deliberately bad Dockerfile (floating tag, split apt layers with
# no cache cleanup, baked-in secret, ADD, implicit root user)
sudo tee "$DF" >/dev/null <<'DOCKER'
FROM ubuntu:latest

RUN apt-get update
RUN apt-get install -y curl

ENV API_TOKEN=sk-live-9f8e7d6c5b4a
ADD app.sh /app/app.sh
RUN chmod +x /app/app.sh

ENTRYPOINT ["/app/app.sh"]
DOCKER

# prove the faults are present before declaring ready
grep -q 'ubuntu:latest' "$DF" || { echo "❌ setup failed: latest tag missing"; exit 1; }
grep -q '^ENV API_TOKEN' "$DF" || { echo "❌ setup failed: ENV secret missing"; exit 1; }
grep -q '^ADD ' "$DF"          || { echo "❌ setup failed: ADD missing"; exit 1; }

echo ""
echo "📋 The offending file:"
cat "$DF"
echo ""
echo "✅ Environment ready. Fix $DF in place. Start your timer!"
}

do_verify() {
PASS=0; FAIL=0
ok(){ echo "✅ $1"; PASS=$((PASS+1)); }
bad(){ echo "❌ $1"; FAIL=$((FAIL+1)); }

echo "=== Verifying scenario 01 ==="

if [ ! -f "$DF" ]; then
  bad "Dockerfile still exists at $DF (file missing)"
  echo "=== $PASS passed, $FAIL failed ==="; return 1
fi

# join continuation lines so multi-line RUN instructions grep as one
SQ=$(sed -e ':a' -e '/\\$/N; s/\\\n/ /; ta' "$DF")

# 1. pinned base
if echo "$SQ" | grep -q '^FROM ubuntu:22\.04'; then
  ok "base image pinned to ubuntu:22.04"
else
  bad "base image pinned to ubuntu:22.04 (got: '$(echo "$SQ" | grep '^FROM' | head -1)')"
fi
if echo "$SQ" | grep -q ':latest'; then
  bad "no :latest tag anywhere in the file"
else
  ok "no :latest tag anywhere in the file"
fi

# 2. single merged RUN with cache cleanup
RUNS=$(echo "$SQ" | grep -c '^RUN ' || true)
RUNLINE=$(echo "$SQ" | grep '^RUN ' | grep 'apt-get' | head -1)
if echo "$RUNLINE" | grep -q 'apt-get update' && \
   echo "$RUNLINE" | grep -q 'apt-get install' && \
   echo "$RUNLINE" | grep -q 'rm -rf /var/lib/apt/lists'; then
  ok "apt update+install+cache cleanup merged in one RUN"
else
  bad "apt update+install+cache cleanup merged in one RUN (got: '${RUNLINE:-<no apt RUN>}')"
fi
APT_RUNS=$(echo "$SQ" | grep -c '^RUN .*apt-get' || true)
if [ "$APT_RUNS" = "1" ]; then
  ok "exactly one apt RUN layer (got: $APT_RUNS)"
else
  bad "exactly one apt RUN layer (got: $APT_RUNS)"
fi

# 3. no baked-in secret
if echo "$SQ" | grep -Eiq '^ENV .*(token|secret|passw|sk-live)'; then
  bad "no ENV carries a token/secret (found: '$(echo "$SQ" | grep -Ei '^ENV .*(token|secret|passw|sk-live)' | head -1)')"
else
  ok "no ENV carries a token/secret"
fi

# 4. COPY, not ADD
if echo "$SQ" | grep -q '^ADD '; then
  bad "ADD replaced by COPY (ADD still present)"
else
  echo "$SQ" | grep -q '^COPY .*app\.sh' && ok "COPY used for app.sh" || bad "COPY used for app.sh (no COPY of app.sh found)"
fi

# 5. final USER is numeric non-root
LASTUSER=$(echo "$SQ" | grep '^USER ' | tail -1 | awk '{print $2}')
if [ "$LASTUSER" = "10001" ]; then
  ok "final USER is 10001"
else
  bad "final USER is 10001 (got: '${LASTUSER:-<none>}')"
fi

# bonus: if a builder exists, prove the file still builds
if command -v docker >/dev/null 2>&1; then
  if (cd /opt/labs/supply && docker build -q -t lab01-check . >/dev/null 2>&1); then
    ok "docker build still succeeds"
  else
    bad "docker build still succeeds (build failed; check syntax)"
  fi
fi

echo ""
echo "=== $PASS passed, $FAIL failed ==="
[ "$FAIL" -eq 0 ]
}

do_cleanup() {
set -u
echo "🧹 Cleaning up scenario 01..."
sudo rm -rf /opt/labs/supply
command -v docker >/dev/null 2>&1 && docker rmi -f lab01-check 2>/dev/null || true
echo "✅ Scenario 01 cleaned up."
}

case "${1:-}" in
  setup)   do_setup ;;
  verify)  do_verify ;;
  cleanup) do_cleanup ;;
  *) echo "Usage: bash $0 {setup|verify|cleanup}"; exit 2 ;;
esac
