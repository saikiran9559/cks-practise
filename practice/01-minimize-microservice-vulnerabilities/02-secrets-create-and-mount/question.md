# Scenario 02: Extract a secret, then wire a new one into a pod

**Domain:** minimize-microservice-vulnerabilities | **Difficulty:** Easy | **Time:** ~8 min

## Setup
```bash
bash lab.sh setup
```
Wait for: `Environment ready`

## Task

1. A secret named `legacy-token` exists in the `dev` namespace.
   Decode the value of its `token` key and save the DECODED content
   to `/root/decoded-token.txt` (no trailing newline is fine either
   way).
2. Create a secret named `app-creds` in the `apps` namespace with
   exactly these keys:
   - `user` = `app-admin`
   - `pass` = `S3cure!pass`
3. Create a pod named `secret-pod` in the `apps` namespace:
   - image `busybox:1.36`, command `sleep 1d`
   - mount `app-creds` as a READ-ONLY volume at `/etc/app-creds`
   - expose the `user` key as an environment variable named
     `APP_USER` in the container

## Acceptance criteria
- [ ] `/root/decoded-token.txt` holds the decoded token value
- [ ] secret `apps/app-creds` has the exact keys and values
- [ ] pod `apps/secret-pod` is Running
- [ ] `/etc/app-creds/user` is readable inside the pod and read-only
- [ ] `APP_USER` env var resolves to `app-admin` inside the pod

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/concepts/configuration/secret/ (Ctrl+F "secretKeyRef")
- https://kubernetes.io/docs/tasks/configmap-secret/managing-secret-using-kubectl/ (Ctrl+F "from-literal")

## Hints
<details><summary>Hint 1: where to look</summary>
`kubectl -n dev get secret legacy-token -o jsonpath='{.data.token}'`
gives base64; pipe through `base64 -d`. Redirect into the target file.
</details>
<details><summary>Hint 2: the mechanism</summary>
`kubectl create secret generic --from-literal=...` for step 2. For the
pod, the volume goes under `volumes[].secret.secretName` with
`readOnly: true` on the volumeMount; the env var uses
`valueFrom.secretKeyRef` with name `app-creds`, key `user`.
</details>
