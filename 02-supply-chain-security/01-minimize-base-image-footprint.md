# Minimize base image footprint

When it shows up: "fix this Dockerfile to follow best practices",
"reduce the attack surface of this image", multiple-choice-style
"which image is the most secure". Docs: search "dockerfile best
practices" on docs.docker.com.

Smaller image = fewer packages = fewer CVEs = nothing for an attacker
to live off (no shell, no curl, no package manager).

## The Dockerfile you should produce

```dockerfile
# build stage: all the toolchain, none of it ships
FROM golang:1.23 AS build
WORKDIR /src
COPY . .
RUN CGO_ENABLED=0 go build -o /app

# runtime stage: just the binary
FROM gcr.io/distroless/static-debian12
COPY --from=build /app /app
USER 65534:65534
ENTRYPOINT ["/app"]
```

The checklist the graders look for:

- Multi-stage build: compilers and build deps stay in the build stage.
- Minimal base: `scratch` (static binaries) < distroless < alpine <
  full debian/ubuntu. Distroless has no shell: `kubectl exec ... sh`
  fails, which is a FEATURE here.
- Pin versions, never `:latest`: `nginx:1.27.3` or better, a digest
  `nginx@sha256:...` (immutable, survives tag repointing).
- Non-root: `USER <uid>` as the LAST user instruction. Numeric uid is
  what `runAsNonRoot` can verify without guessing.
- One `RUN` per logical step; clean caches in the same layer:
  `RUN apt-get update && apt-get install -y x && rm -rf /var/lib/apt/lists/*`
  (a later `rm` in a new layer does NOT shrink the image).
- No secrets in layers: no `COPY id_rsa`, no `ENV TOKEN=...`; every
  layer is readable with `docker history` / image inspection.
- `COPY` over `ADD` (ADD unpacks archives and fetches URLs,
  surprising behavior).

## Typical exam task shape

Given a bad Dockerfile, fix N issues: swap `:latest` for a pinned
tag, move `USER root` lines so the final user is non-root, merge the
apt layers, switch base to the slimmer one named in the task. Change
only what the task asks; do not refactor for style.
