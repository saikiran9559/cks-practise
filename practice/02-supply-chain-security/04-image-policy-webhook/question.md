# Scenario 04: Wire up the ImagePolicyWebhook admission plugin

**Domain:** supply-chain-security | **Difficulty:** Hard | **Time:** ~15 min

Touches the controlplane node directly (apiserver static pod
manifest). Expect the apiserver to restart; keep `crictl ps -a` in
your toolbox in case it crashloops.

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready`

## Task

The cluster must consult an external image-scanning webhook before
admitting any pod. The integration is half-finished: the directory
`/etc/kubernetes/epconfig/` already contains `kubeconfig.yaml`
pointing at the scanner backend. Finish it:

1. Create `/etc/kubernetes/epconfig/admission_config.yaml`: an
   `AdmissionConfiguration` that configures the `ImagePolicyWebhook`
   plugin with:
   - `kubeConfigFile: /etc/kubernetes/epconfig/kubeconfig.yaml`
   - `allowTTL: 50`, `denyTTL: 50`, `retryBackoff: 500`
   - images NOT explicitly allowed must be REJECTED, including when
     the backend is unreachable
2. Enable the `ImagePolicyWebhook` admission plugin on the apiserver
   and point the apiserver at your configuration file.
3. Make sure the apiserver can actually read
   `/etc/kubernetes/epconfig` from inside its pod.
4. Wait until the apiserver is back and verify that creating any pod
   is now denied (the scanner backend is intentionally offline).

Do not modify `kubeconfig.yaml` and do not delete the backup the
setup created.

## Acceptance criteria

- [ ] `admission_config.yaml` exists with `defaultAllow: false` and
      the dictated kubeConfigFile/TTL values
- [ ] apiserver runs with `ImagePolicyWebhook` in
      `--enable-admission-plugins`
- [ ] apiserver runs with `--admission-control-config-file` pointing
      at your file
- [ ] `/etc/kubernetes/epconfig` is hostPath-mounted into the
      apiserver pod
- [ ] apiserver is healthy (`kubectl get --raw /readyz` works)
- [ ] `kubectl run` of any image is denied by the image policy

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/reference/access-authn-authz/admission-controllers/ (Ctrl+F "ImagePolicyWebhook")

## Hints

<details><summary>Hint 1: where to look</summary>
kubernetes.io docs, search "admission controllers", section
ImagePolicyWebhook: it shows the exact AdmissionConfiguration YAML.
The apiserver manifest lives at
`/etc/kubernetes/manifests/kube-apiserver.yaml`.
</details>

<details><summary>Hint 2: the mechanism</summary>
"Reject when unreachable" is `defaultAllow: false` inside the
imagePolicy block. The apiserver is a static pod: it cannot see
`/etc/kubernetes/epconfig` unless you add BOTH a `hostPath` volume
and a `volumeMount` for that directory. After saving the manifest,
watch `crictl ps -a | grep apiserver` until the new container is
Running.
</details>
