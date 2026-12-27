# Scenario 03 walkthrough: encrypt secrets at rest in etcd

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

With no `--encryption-provider-config` flag, the apiserver writes
every object to etcd as plaintext protobuf; anyone with the etcd
certs (or a disk snapshot) reads every secret. The fix has three
independent parts and the exam grades all three: a config FILE
(which provider encrypts, which keys), the apiserver WIRING (flag
plus a volume so the container can read the file), and a REWRITE of
existing data (encryption only applies on write; old entries stay
plaintext until rewritten). Provider ORDER is the core rule: the
FIRST provider encrypts new writes, every listed provider is tried
for reads. aescbc first + identity second = encrypt new, still read
old.

## Step 1: see the problem with your own eyes

```bash
ETCDCTL_API=3 etcdctl \
  --cacert /etc/kubernetes/pki/etcd/ca.crt \
  --cert /etc/kubernetes/pki/etcd/server.crt \
  --key /etc/kubernetes/pki/etcd/server.key \
  get /registry/secrets/vault/db-creds | hexdump -C | head
```

Expected: the password readable in the dump. This exact command
reappears in step 5 as the proof, so it pays for itself twice. The
etcd key path pattern is `/registry/secrets/<namespace>/<name>`.

## Step 2: write the EncryptionConfiguration

```bash
mkdir -p /etc/kubernetes/enc
head -c 32 /dev/urandom | base64    # this is your key material
cat > /etc/kubernetes/enc/enc.yaml <<EOF
apiVersion: apiserver.config.k8s.io/v1
kind: EncryptionConfiguration
resources:
- resources: ["secrets"]
  providers:
  - aescbc:
      keys:
      - name: key1
        secret: <paste the base64 from above>
  - identity: {}
EOF
```

Docs search term: "encrypt data at rest" on kubernetes.io; the page
has this YAML to copy. Traps: the key must be exactly 32 random
bytes base64 encoded (a short string fails apiserver startup), the
key NAME is dictated (`key1`, graded in the etcd prefix), and
`identity: {}` must come SECOND. Identity first would mean plaintext
writes even with aescbc listed.

## Step 3: wire the apiserver (flag + volume + mount)

```bash
vim /etc/kubernetes/manifests/kube-apiserver.yaml
```

Three edits in the static pod: the flag
`--encryption-provider-config=/etc/kubernetes/enc/enc.yaml` under
`command:`, a volumeMount for `/etc/kubernetes/enc`, and a matching
hostPath volume. The mount is the step people skip: the flag alone
makes the container look for a file it cannot see, and the apiserver
crashloops. Saving the manifest restarts the apiserver; watch it
come back:

```bash
watch crictl ps -a   # or: kubectl get --raw /readyz once it answers
```

Expected: 30 to 60 seconds of downtime, then healthy. If it stays
dead, `crictl logs <id>` on the exited apiserver container names the
exact config error.

## Step 4: rewrite existing secrets

```bash
kubectl get secrets -A -o json | kubectl replace -f -
```

Encryption happens on WRITE. `db-creds` predates the config, so
until this replace it is still plaintext in etcd and the task is
only half done. This command sends every secret back through the
apiserver, which now encrypts on the way in.

## Step 5: prove the bytes changed

```bash
ETCDCTL_API=3 etcdctl \
  --cacert /etc/kubernetes/pki/etcd/ca.crt \
  --cert /etc/kubernetes/pki/etcd/server.crt \
  --key /etc/kubernetes/pki/etcd/server.key \
  get /registry/secrets/vault/db-creds | hexdump -C | head -3
bash lab.sh verify
```

Expected: the value now starts with `k8s:enc:aescbc:v1:key1` and no
password is readable. All green on verify proves the config file
shape, the flag, apiserver health, the re-encrypted old secret, AND
that a brand-new probe secret is written encrypted.

## What to remember for the exam

- Provider order: first = writes, all = reads. identity first means
  plaintext writes.
- The static pod needs flag + volumeMount + hostPath volume; the
  missing mount is the crashloop cause.
- Old data stays plaintext until
  `kubectl get secrets -A -o json | kubectl replace -f -`.
- Proof command: etcdctl get /registry/secrets/<ns>/<name> piped to
  hexdump; encrypted entries start with k8s:enc:<provider>:v1:<key>.
- Key material: `head -c 32 /dev/urandom | base64`.
- Debug a dead apiserver with crictl ps -a and crictl logs, not
  kubectl (it is the thing that is down).
