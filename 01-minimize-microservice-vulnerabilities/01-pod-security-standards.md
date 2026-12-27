# Pod Security Standards and Pod Security Admission

When it shows up: "enforce the restricted profile in namespace X",
"find out why this pod is rejected", "make the namespace warn but not
block". Docs: search "pod security standards" and "pod security
admission" on kubernetes.io
(`/docs/concepts/security/pod-security-standards/`).

PSA is built into the apiserver (PodSecurity admission plugin, on by
default). PodSecurityPolicy is REMOVED since v1.25; if a question
mentions PSP it is about migrating away from it.

## The three standards

- `privileged`: no restrictions. DEFAULT for an unlabeled namespace.
- `baseline`: blocks the known-bad: `privileged: true`, hostNetwork,
  hostPID, hostIPC, hostPath volumes, hostPorts, added capabilities
  beyond the default set, unsafe sysctls.
- `restricted`: baseline PLUS pod must opt in to hardening:
  `runAsNonRoot: true`, `allowPrivilegeEscalation: false`,
  `capabilities.drop: ["ALL"]`, `seccompProfile.type: RuntimeDefault`
  (or Localhost), only volume types like configMap/secret/emptyDir/
  projected/pvc.

## Namespace labels (write from memory)

```bash
kubectl label ns payments \
  pod-security.kubernetes.io/enforce=restricted \
  pod-security.kubernetes.io/enforce-version=latest \
  pod-security.kubernetes.io/warn=restricted \
  pod-security.kubernetes.io/audit=restricted
```

- `enforce` = reject violating PODS (not deployments: the deployment
  is accepted, its pods never appear; check the replicaset events,
  `kubectl -n payments describe rs` shows the forbidden message).
- `warn` = client gets a warning, pod still created.
- `audit` = violation recorded in the audit log, pod still created.
- `*-version` is optional, DEFAULT is `latest`.

Test before enforcing (grades the whole namespace, nothing changes):

```bash
kubectl label --dry-run=server --overwrite ns payments \
  pod-security.kubernetes.io/enforce=restricted
```

## A pod that passes `restricted`

```yaml
spec:
  containers:
  - name: app
    image: nginx:1.27
    securityContext:
      runAsNonRoot: true
      allowPrivilegeEscalation: false
      capabilities:
        drop: ["ALL"]
      seccompProfile:
        type: RuntimeDefault
```

## Traps

- Exemptions (users, namespaces, runtime classes) are NOT labels; they
  live in an AdmissionConfiguration file passed to the apiserver via
  `--admission-control-config-file`. kube-system is typically exempt.
- Enforce only blocks at pod CREATION; pods already running when the
  label is added keep running. Delete/recreate them to re-evaluate.
- The deployment "works" but has 0 pods: classic enforce symptom; the
  error is on the ReplicaSet, not the Deployment.
