# Immutability of containers at runtime

When it shows up: "make this deployment's containers immutable",
"ensure the root filesystem is read-only and the app still works".
Docs: search "security context" on kubernetes.io
(`/docs/tasks/configure-pod-container/security-context/`).

Immutable = the running container cannot be changed: no writes to its
filesystem, no new privileges, nothing installed into it. If it is
compromised, the attacker has nowhere to put tools; if it needs a
change, you ship a new image instead of patching in place.

## The securityContext you write from memory

```yaml
spec:
  containers:
  - name: app
    image: nginx:1.27
    securityContext:
      readOnlyRootFilesystem: true
      allowPrivilegeEscalation: false
      privileged: false
      runAsNonRoot: true
      runAsUser: 10001
      capabilities:
        drop: ["ALL"]
    volumeMounts:               # writable scratch ONLY where needed
    - name: tmp
      mountPath: /tmp
    - name: cache
      mountPath: /var/cache/nginx
    - name: run
      mountPath: /var/run
  volumes:
  - name: tmp
    emptyDir: {}
  - name: cache
    emptyDir: {}
  - name: run
    emptyDir: {}
```

The workflow that always happens: set
`readOnlyRootFilesystem: true`, pod crashloops, `kubectl logs` shows
the write it died on (`mkdir() "/var/cache/nginx" failed`,
`open /tmp/... read-only file system`), add an emptyDir mount for
exactly that path, repeat until it runs. nginx needs
`/var/cache/nginx` and `/var/run`; apps usually need `/tmp`.

## Defaults worth knowing

- `readOnlyRootFilesystem` DEFAULT: false (writable).
- `allowPrivilegeEscalation` DEFAULT: true, UNLESS the container
  drops ALL caps and is non-privileged contexts under restricted PSA.
  Set it explicitly; graders check the field.
- `privileged` DEFAULT: false.

## Beyond securityContext

- Startup should not mutate the container: no `kubectl cp` of
  binaries, no package installs in an init script; that belongs in
  the image build.
- Pair with PSA `restricted` on the namespace so the settings cannot
  regress (see
  [../01-minimize-microservice-vulnerabilities/01-pod-security-standards.md](../01-minimize-microservice-vulnerabilities/01-pod-security-standards.md)).
- RBAC that denies `pods/exec` and `pods/attach` keeps humans from
  mutating containers interactively.
