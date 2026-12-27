#!/usr/bin/env bash
# Solution for 01-dockerfile-hardening
#
# Diagnosis path:
#   cat /opt/labs/supply/Dockerfile and walk the five requirements:
#   - FROM ubuntu:latest          -> floating tag, pin it
#   - RUN apt-get update / RUN apt-get install (two layers, no cleanup)
#     -> cache deleted in a LATER layer would still ship in the earlier
#        one; merge into one RUN ending in rm -rf /var/lib/apt/lists/*
#   - ENV API_TOKEN=...           -> baked into image metadata, visible
#        via 'docker history'; delete the line entirely (runtime env
#        injection is the app's job, not the image's)
#   - ADD app.sh                  -> ADD can unpack archives and fetch
#        URLs; COPY is the predictable instruction
#   - no USER                     -> defaults to root; end with USER 10001
set -euo pipefail

sudo tee /opt/labs/supply/Dockerfile >/dev/null <<'DOCKER'
FROM ubuntu:22.04

RUN apt-get update && \
    apt-get install -y curl && \
    rm -rf /var/lib/apt/lists/*

COPY app.sh /app/app.sh
RUN chmod +x /app/app.sh

USER 10001

ENTRYPOINT ["/app/app.sh"]
DOCKER

# Note the chmod keeps its own RUN layer: it must run after COPY, and
# the requirement was one APT layer, not one RUN total. Read grading
# criteria literally on the exam; do not over-merge.

echo "done; run: bash lab.sh verify"
