# Scenario 02 walkthrough: extract a secret, then wire a new one in

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

Secret values in `.data` are base64 ENCODED, not encrypted: anyone
with `get` on secrets reads everything. That is the whole first task:
pull the field, decode it. The second half drills the two delivery
paths into a pod and their exact YAML homes: a volume
(`volumes[].secret.secretName` + `volumeMounts[].readOnly`) and an
env var (`env[].valueFrom.secretKeyRef`). Files are the safer habit
(env vars leak through `kubectl describe`, crash dumps and
`/proc/<pid>/environ`), but the exam asks for both, so both get
graded here.

## Step 1: decode the existing token to the dictated path

```bash
kubectl -n dev get secret legacy-token -o jsonpath='{.data.token}' \
  | base64 -d > /root/decoded-token.txt
cat /root/decoded-token.txt
```

Expected: a readable token string, no base64 noise. Two traps: the
jsonpath targets `.data.token` (the KEY name, dictated), and the file
must hold the DECODED value; forgetting `base64 -d` is the classic
zero on this half-task. Path and filename are graded exactly as
dictated.

## Step 2: create the new secret with exact keys

```bash
kubectl -n apps create secret generic app-creds \
  --from-literal=user=app-admin \
  --from-literal='pass=S3cure!pass'
kubectl -n apps get secret app-creds -o jsonpath='{.data}'
```

Expected: both keys present. The single quotes around `pass=...`
matter in an interactive shell: `!` triggers history expansion and
silently corrupts the value. Verify grades the DECODED values, so a
corrupted password fails even though the secret exists.

## Step 3: build the pod with both delivery paths

```bash
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: Pod
metadata:
  name: secret-pod
  namespace: apps
spec:
  containers:
  - name: app
    image: busybox:1.36
    command: ["sleep", "1d"]
    env:
    - name: APP_USER
      valueFrom:
        secretKeyRef:
          name: app-creds
          key: user
    volumeMounts:
    - name: creds
      mountPath: /etc/app-creds
      readOnly: true
  volumes:
  - name: creds
    secret:
      secretName: app-creds
EOF
```

The structure to internalize: the volume names the SECRET
(`secret.secretName`), the mount names the VOLUME (`name: creds`
matching by string), and `readOnly: true` lives on the volumeMount
entry, not on the volume. The env var references secret name + key.
Docs search term: "secrets" on kubernetes.io; the task page has both
patterns verbatim.

## Step 4: confirm from inside the pod

```bash
kubectl -n apps wait --for=condition=Ready pod/secret-pod --timeout=60s
kubectl -n apps exec secret-pod -- cat /etc/app-creds/user
kubectl -n apps exec secret-pod -- sh -c 'echo $APP_USER'
```

Expected: both print `app-admin`. Each secret key becomes one FILE
named after the key under the mountPath; if `cat` says no such file,
the mount landed but your key names are wrong.

## Step 5: prove it

```bash
bash lab.sh verify
```

All green proves the decoded file matches, both secret values are
exact, the pod runs, the mount is truly read-only (verify attempts a
write and expects it to fail), and the env var resolves.

## What to remember for the exam

- base64 is encoding: `-o jsonpath='{.data.<key>}' | base64 -d` is
  the one-liner to drill.
- `readOnly: true` goes on the volumeMounts entry.
- secretKeyRef needs BOTH the secret name and the key.
- Quote values containing `!` in --from-literal.
- Dictated paths, names and namespaces are graded character-exact;
  copy them from the question, never retype from memory.
