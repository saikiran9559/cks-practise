# Scenario 03: Secrets are plaintext in etcd, encrypt them

**Domain:** minimize-microservice-vulnerabilities | **Difficulty:** Hard | **Time:** ~15 min
**Playground:** touches the controlplane node directly (apiserver manifest, etcd)

## Setup
```bash
bash lab.sh setup
```
Wait for: `Environment ready`

## Task

The secret `db-creds` in namespace `vault` is currently stored in
etcd in PLAINTEXT (setup proves it). Enable encryption at rest for
SECRETS only:

1. Create an `EncryptionConfiguration` at
   `/etc/kubernetes/enc/enc.yaml` using the `aescbc` provider with a
   key named `key1` (generate the 32-byte key yourself), with
   `identity` as the fallback provider for reads.
2. Wire it into the apiserver: add the
   `--encryption-provider-config` flag to
   `/etc/kubernetes/manifests/kube-apiserver.yaml` plus whatever else
   the static pod needs to see that file.
3. Ensure ALL existing secrets in the cluster are re-written
   encrypted, including `vault/db-creds`.

Do not delete/recreate the `vault` namespace or the `db-creds`
secret; the point is re-encrypting what already exists.

## Acceptance criteria
- [ ] `/etc/kubernetes/enc/enc.yaml` exists with aescbc first, identity second, resources = secrets
- [ ] apiserver runs with `--encryption-provider-config`
- [ ] apiserver is healthy after the change
- [ ] `vault/db-creds` bytes in etcd start with `k8s:enc:aescbc:v1:key1`
- [ ] a brand-new secret is also stored encrypted

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/tasks/administer-cluster/encrypt-data/ (Ctrl+F "EncryptionConfiguration")
- https://kubernetes.io/docs/tasks/administer-cluster/encrypt-data/ (Ctrl+F "verifying that data is encrypted")

## Hints
<details><summary>Hint 1: where to look</summary>
kubernetes.io docs: search "encrypt data at rest"; the page carries a
copy-paste EncryptionConfiguration and the etcdctl verification
command. Key generation: `head -c 32 /dev/urandom | base64`.
</details>
<details><summary>Hint 2: the mechanism</summary>
Provider ORDER: first provider encrypts writes; all providers are
tried for reads. The static pod also needs a hostPath volume +
volumeMount for /etc/kubernetes/enc or it crashloops (watch
`crictl ps -a | grep apiserver`). Existing secrets stay plaintext
until rewritten: `kubectl get secrets -A -o json | kubectl replace -f -`.
</details>
