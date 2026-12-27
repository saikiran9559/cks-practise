# Secure your supply chain: permitted registries, ImagePolicyWebhook, signing

When it shows up: "only allow images from registry X", "enable the
ImagePolicyWebhook admission controller with this config", "verify
the signature of this image". Docs: search "admission controllers" on
kubernetes.io (`/docs/reference/access-authn-authz/admission-controllers/`).

## Permitted registries

Three ways, pick what the task hands you:
- A validating webhook / policy engine (OPA Gatekeeper, Kyverno):
  usually pre-installed in the task; you edit a ConstraintTemplate or
  ClusterPolicy to allow `myregistry.io/*` and deny the rest.
- ImagePolicyWebhook (below) when the task is about apiserver flags.
- Quick audit: find offending pods first:

```bash
kubectl get pods -A -o jsonpath='{range .items[*]}{.metadata.namespace}{" "}{.metadata.name}{" "}{.spec.containers[*].image}{"\n"}{end}' | grep -v '^.* myregistry.io/'
```

## ImagePolicyWebhook (the classic apiserver exam task)

The apiserver asks an external HTTP backend to allow/deny every image.
Three pieces, all usually scaffolded in `/etc/kubernetes/epconfig/`:

1. AdmissionConfiguration (the file the flag points at):

```yaml
apiVersion: apiserver.config.k8s.io/v1
kind: AdmissionConfiguration
plugins:
- name: ImagePolicyWebhook
  configuration:
    imagePolicy:
      kubeConfigFile: /etc/kubernetes/epconfig/kubeconfig.yaml
      allowTTL: 50
      denyTTL: 50
      retryBackoff: 500
      defaultAllow: false        # THE graded line: deny when backend is down
```

2. A kubeconfig-format file pointing `server:` at the webhook URL,
   with the client cert/key and CA.

3. Apiserver static pod changes:
   - `--enable-admission-plugins=NodeRestriction,ImagePolicyWebhook`
   - `--admission-control-config-file=/etc/kubernetes/epconfig/admission_config.yaml`
   - hostPath volume + volumeMount for `/etc/kubernetes/epconfig`
     (forgetting the mount = apiserver crashloop; debug with
     `crictl ps -a` and `crictl logs` on the node, or
     `/var/log/pods/kube-system_kube-apiserver-*/`).

Verify: `kubectl run test --image=nginx` gets denied with the
webhook's message (or, with no backend running and
`defaultAllow: false`, everything is denied).

## Signing and validating artifacts (cosign)

```bash
cosign generate-key-pair                    # cosign.key / cosign.pub
cosign sign --key cosign.key myreg.io/app:1.0
cosign verify --key cosign.pub myreg.io/app:1.0   # exit 0 = valid
```

The signature is stored in the registry next to the image. Admission
enforcement of signatures is done by policy engines (Kyverno
verifyImages, sigstore policy-controller); on the exam you usually
just sign/verify with the provided key.

## Traps

- `defaultAllow: true` quietly passes everything when the backend is
  unreachable; the task nearly always wants `false`.
- Flag is `--admission-control-config-file`, not
  `--admission-config-file`.
- After editing the static pod manifest, the apiserver restarts
  itself; give it ~30s, watch with `crictl ps -a | grep apiserver`.
