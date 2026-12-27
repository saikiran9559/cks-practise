# Kubernetes audit logs

When it shows up: "enable audit logging with this policy", "log
secret access at Metadata level", "find who deleted deployment X".
Docs: search "auditing" on kubernetes.io
(`/docs/tasks/debug/debug-cluster/audit/`); the policy example there
is the one to copy.

DEFAULT: auditing is OFF; no flags = no audit log at all.

## The policy file (e.g. /etc/kubernetes/audit/policy.yaml)

```yaml
apiVersion: audit.k8s.io/v1
kind: Policy
omitStages:
- "RequestReceived"
rules:
- level: RequestResponse          # full request + response bodies
  resources:
  - group: ""
    resources: ["pods"]
- level: Metadata                 # who/what/when, no bodies (right for secrets)
  resources:
  - group: ""
    resources: ["secrets", "configmaps"]
- level: None                     # drop the noise
  users: ["system:kube-proxy"]
- level: Metadata                 # catch-all LAST
```

Rules match FIRST HIT WINS, top to bottom: specific rules first, the
catch-all last. Levels: `None` < `Metadata` < `Request` (adds request
body) < `RequestResponse` (adds response body too). Stages a request
passes: RequestReceived, ResponseStarted (watches), ResponseComplete,
Panic; `omitStages` trims duplicates.

## Apiserver static pod wiring (the part people fumble)

Flags in `/etc/kubernetes/manifests/kube-apiserver.yaml`:

```
--audit-policy-file=/etc/kubernetes/audit/policy.yaml
--audit-log-path=/var/log/kubernetes/audit/audit.log
--audit-log-maxage=30        # days to keep
--audit-log-maxbackup=10     # rotated files to keep
--audit-log-maxsize=100      # MB before rotation
```

PLUS two hostPath volumes + volumeMounts: the policy dir (readOnly)
and the log dir (writable). Missing mounts = apiserver crashloop;
debug on the node with `crictl ps -a | grep apiserver` and
`crictl logs <id>` or `/var/log/pods/kube-system_kube-apiserver-*/`.

## Reading the log (one JSON event per line)

```bash
# who deleted the deployment
grep '"verb":"delete"' audit.log | grep '"resource":"deployments"' | jq .user.username
# everything one user did
jq 'select(.user.username=="system:serviceaccount:dev:deployer")' audit.log
# secret access
grep '"resource":"secrets"' audit.log | jq '{verb, user: .user.username, name: .objectRef.name}'
```

## Traps

- Policy file changes are NOT hot-reloaded: bump the apiserver
  (touch/edit the manifest, or move it out and back) to apply edits.
- `level: Metadata` for secrets is deliberate: Request/RequestResponse
  would write secret VALUES into the audit log.
- A rule with no `resources:`/`users:`/`namespaces:` selector matches
  everything; that is how the catch-all works, and how an accidental
  early broad rule eats your specific ones.
