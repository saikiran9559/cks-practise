# Scenario 01: This Dockerfile would fail any security review

**Domain:** supply-chain-security | **Difficulty:** Easy | **Time:** ~8 min

No cluster objects involved; everything happens in one file on the
controlplane node.

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready`

## Task

The build team left a Dockerfile at `/opt/labs/supply/Dockerfile`.
It builds and runs fine, but security flagged it. Fix it IN PLACE
(same path) so that all of the following hold, without changing what
the container does:

1. The base image is pinned to `ubuntu:22.04` (no floating tags).
2. The two apt `RUN` instructions are merged into a single `RUN`
   that also removes the apt cache (`/var/lib/apt/lists`) in the
   same layer.
3. The hardcoded credential is removed: no `ENV` may carry a token
   or secret value. The app reads `API_TOKEN` from the environment
   at runtime, so it must simply not be baked in.
4. `ADD` is not used; file copying uses `COPY`.
5. The image does not run as root: the final user is a NUMERIC
   non-root UID (use `10001`).

Do not rename, move, or delete the file. Keep the app files
(`app.sh`) and the ENTRYPOINT behavior unchanged.

## Acceptance criteria

- [ ] `FROM ubuntu:22.04` and no `:latest` anywhere in the file
- [ ] exactly one apt `RUN` layer, containing `apt-get update`,
      the curl install, and `rm -rf /var/lib/apt/lists/*` together
- [ ] no `ENV` line containing a token/secret value
- [ ] no `ADD` instruction; `COPY` used instead
- [ ] last `USER` instruction is `10001`

## Reference docs (allowed in the exam)

- https://docs.docker.com/build/building/best-practices/ (Ctrl+F "apt-get")
- https://docs.docker.com/reference/dockerfile/ (Ctrl+F "USER")

## Hints

<details><summary>Hint 1: where to look</summary>
Walk the file top to bottom against the five requirements; every one
of them maps to exactly one or two lines. Nothing outside the
Dockerfile needs to change.
</details>

<details><summary>Hint 2: the mechanism</summary>
Deleting the apt cache only shrinks the image if it happens in the
SAME layer that created it: chain the commands with `&&` inside one
RUN. A secret in ENV is readable later with `docker history`, which
is why removing the line (not masking the value) is the fix.
</details>
