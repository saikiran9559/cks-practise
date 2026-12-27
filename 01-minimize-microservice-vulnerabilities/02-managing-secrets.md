# Managing Kubernetes secrets and encrypting them in etcd

When it shows up: "create a secret and mount it", "read the secret
some pod uses", "encrypt secrets at rest in etcd". Docs: search
"secrets" and "encrypt data at rest" on kubernetes.io
(`/docs/tasks/administer-cluster/encrypt-data/`).

## Create / read (write from memory)

```bash
kubectl create secret generic db-creds \
  --from-literal=user=admin --from-literal=pass='S3cret!'
# decode a value
kubectl get secret db-creds -o jsonpath='{.data.pass}' | base64 -d
```

base64 is ENCODING, not encryption; anyone who can `get secrets` can
read every value. RBAC on secrets is the first line of defense.

Mount as files (preferred; env vars leak via `kubectl describe`,
crash dumps, `/proc/<pid>/environ`):

```yaml
spec:
  containers:
  - name: app
    image: nginx:1.27
    volumeMounts:
    - name: creds
      mountPath: /etc/creds
      readOnly: true
  volumes:
  - name: creds
    secret:
      secretName: db-creds
```

Env var form when asked: `env[].valueFrom.secretKeyRef.{name,key}` or
`envFrom[].secretRef.name`.

## Reading a secret straight from etcd (proves why encryption matters)

```bash
ETCDCTL_API=3 etcdctl get /registry/secrets/default/db-creds \
  --cacert /etc/kubernetes/pki/etcd/ca.crt \
  --cert /etc/kubernetes/pki/etcd/server.crt \
  --key /etc/kubernetes/pki/etcd/server.key | hexdump -C | head
```

Unencrypted: the value is readable in the dump. Encrypted: the entry
starts with `k8s:enc:aescbc:v1:<keyname>`.

## Encryption at rest (the standard exam task)

1. Config file, e.g. `/etc/kubernetes/enc/enc.yaml`:

```yaml
apiVersion: apiserver.config.k8s.io/v1
kind: EncryptionConfiguration
resources:
- resources: ["secrets"]
  providers:
  - aescbc:
      keys:
      - name: key1
        secret: <base64 of 32 random bytes>
  - identity: {}
```

Key: `head -c 32 /dev/urandom | base64`

2. Wire it into the apiserver static pod
   (`/etc/kubernetes/manifests/kube-apiserver.yaml`):
   add `--encryption-provider-config=/etc/kubernetes/enc/enc.yaml`,
   PLUS a hostPath volume and volumeMount for `/etc/kubernetes/enc`.
   Forgetting the mount = apiserver crashloops; watch with
   `crictl ps -a` / `kubectl -n kube-system get pods` once it is back.

3. Re-encrypt everything already stored:

```bash
kubectl get secrets -A -o json | kubectl replace -f -
```

## Defaults and traps

- Provider ORDER matters: first provider ENCRYPTS new writes; all
  listed providers are tried for reads. `identity` first = plaintext
  writes even though aescbc is listed. To DEcrypt a cluster, put
  `identity` first and run the replace command again.
- No `--encryption-provider-config` flag = DEFAULT is identity
  (plaintext) for everything.
- Only resources listed under `resources:` are encrypted; the task
  may ask for secrets only, or secrets and configmaps.
