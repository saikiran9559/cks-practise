# Scenario 01 walkthrough: harden the Dockerfile

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

A Dockerfile is a supply chain in miniature: every instruction
becomes an immutable layer that ships with the image. That has three
consequences this scenario drills. First, anything a layer writes is
permanent even if a LATER layer deletes it, so cleanup only counts
inside the same `RUN`. Second, `ENV` values are stored in image
metadata, readable forever with `docker history`, so a secret in ENV
is published, not configured. Third, the LAST `USER` instruction
decides who the container runs as; no `USER` means root. Fixing a
Dockerfile is walking the requirements top to bottom and mapping each
to its one or two offending lines.

## Step 1: read the file against the checklist

```bash
cat /opt/labs/supply/Dockerfile
```

Expected: five findings on sight: `FROM ubuntu:latest` (floating
tag), two separate apt `RUN`s with no cache cleanup, an
`ENV API_TOKEN=...` line, `ADD app.sh`, and no `USER` at all. Every
requirement in question.md maps to one of these, so the fix is a
single rewrite of the file.

## Step 2: pin the base image

```bash
# FROM ubuntu:latest  ->  FROM ubuntu:22.04
```

`latest` is whatever the registry says it is on pull day; a rebuild
next month can silently pull a different OS with different CVEs. A
pinned tag makes builds reproducible (a digest `ubuntu@sha256:...`
would be stronger still; the task dictates the tag form).

## Step 3: merge the apt layers and clean the cache in the same RUN

```bash
# RUN apt-get update && \
#     apt-get install -y curl && \
#     rm -rf /var/lib/apt/lists/*
```

The trap: a separate `RUN rm -rf /var/lib/apt/lists/*` would leave
the cache in the earlier layer and the image size unchanged; deletion
shrinks the image only when it happens before the layer is sealed,
meaning inside the same `RUN` chain with `&&`.

## Step 4: delete the ENV secret, swap ADD for COPY, add USER

```bash
# delete:  ENV API_TOKEN=sk-live-9f8e7d6c5b4a
# change:  ADD app.sh /app/app.sh   ->   COPY app.sh /app/app.sh
# append before ENTRYPOINT:  USER 10001
```

The ENV line is removed entirely, not masked: the app reads
`API_TOKEN` from its runtime environment, so injection belongs to the
deployment (a Kubernetes Secret), never the image. `COPY` replaces
`ADD` because `ADD` silently unpacks archives and fetches URLs,
behavior nobody asked for. `USER 10001` is numeric on purpose:
Kubernetes' `runAsNonRoot` can verify a numeric UID without guessing
what a named user resolves to. It must be the LAST user-changing
instruction, after the `chmod` that still needs root.

## Step 5: prove it

```bash
cat /opt/labs/supply/Dockerfile
bash lab.sh verify
```

Expected: all green. Verify also runs `docker build` when docker is
present, which proves the hardened file still builds; the chmod
keeping its own `RUN` layer is fine because the requirement was one
APT layer, not one RUN total. Read grading criteria literally.

## What to remember for the exam

- A later layer cannot un-ship an earlier one: cleanup, like
  `rm -rf /var/lib/apt/lists/*`, only counts inside the same RUN.
- `ENV` and build args live in image metadata forever
  (`docker history` shows them); secrets never go in a Dockerfile.
- No `USER` instruction = root. End with a numeric non-root UID so
  `runAsNonRoot` can verify it.
- `COPY` over `ADD` unless you explicitly need archive unpacking.
- Fix exactly what the task names; do not refactor a working
  Dockerfile for style points.
