# Scenario 04 walkthrough: wire up the ImagePolicyWebhook

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

ImagePolicyWebhook makes the apiserver phone an external HTTP backend
before admitting any pod: allow or deny, per image. Three pieces must
agree: a kubeconfig-format file telling the apiserver WHERE the
backend is (provided here), an AdmissionConfiguration file telling
the plugin HOW to behave (yours to write), and apiserver flags wiring
both in. The behavioral crux is `defaultAllow`: it decides what
happens when the backend cannot answer. In this lab the backend is
deliberately offline, so `defaultAllow: false` means every pod create
is denied, which is exactly what the verifier proves. The operational
crux: the apiserver is a static pod, so it reads config files through
its own mounts; a flag pointing at a path that is not mounted
crashloops the apiserver.

## Step 1: survey what is provided and what is missing

```bash
ls /etc/kubernetes/epconfig/
cat /etc/kubernetes/epconfig/kubeconfig.yaml
```

Expected: only `kubeconfig.yaml`, pointing at
`https://127.0.0.1:12345/scan`. Nothing listens there; that is the
point. Missing: `admission_config.yaml` and all apiserver wiring.

## Step 2: write the AdmissionConfiguration

```bash
cat > /etc/kubernetes/epconfig/admission_config.yaml <<'EOF'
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
      defaultAllow: false
EOF
```

The YAML comes from the docs: kubernetes.io, search "admission
controllers", Ctrl+F "ImagePolicyWebhook". `defaultAllow: false` is
the graded line: "reject non-compliant images, including when the
backend is unreachable" translates to exactly this field. `true`
here would quietly admit everything the moment the scanner has an
outage, which defeats the control.

## Step 3: edit the apiserver manifest: two flags

```bash
vim /etc/kubernetes/manifests/kube-apiserver.yaml
# on the existing flag, append:   --enable-admission-plugins=NodeRestriction,ImagePolicyWebhook
# add a new flag line:            --admission-control-config-file=/etc/kubernetes/epconfig/admission_config.yaml
```

Append to the EXISTING enable-admission-plugins value rather than
adding a second flag; a duplicated flag is an apiserver startup
error. The flag name is `--admission-control-config-file`, easy to
misremember as admission-config-file.

## Step 4: mount /etc/kubernetes/epconfig into the pod

```bash
# still in kube-apiserver.yaml:
# under volumeMounts:            under volumes:
# - mountPath: /etc/kubernetes/epconfig    - hostPath:
#   name: epconfig                             path: /etc/kubernetes/epconfig
#   readOnly: true                             type: DirectoryOrCreate
#                                            name: epconfig
```

This is the step people skip and then stare at a crashlooping
apiserver: the flags reference paths INSIDE the pod, and only this
volume makes the host directory visible there. Saving the file makes
kubelet restart the apiserver automatically.

## Step 5: wait for the apiserver, diagnose if it stays down

```bash
watch crictl ps -a   # on the node; wait for kube-apiserver Running
kubectl get --raw /readyz
```

Expected: a fresh kube-apiserver container goes Running within ~60s
and `/readyz` returns ok. If it crashloops:
`crictl logs $(crictl ps -a | awk '/apiserver/{print $1; exit}')`
names the bad flag or missing file; worst case restore
`/tmp/kube-apiserver.yaml.orig` over the manifest and re-edit.

## Step 6: prove the policy bites, then verify

```bash
kubectl run ipw-test --image=nginx:1.27-alpine --restart=Never
bash lab.sh verify
```

Expected: the run is REJECTED with an image-policy/webhook denial
(backend down + defaultAllow false denies everything), while reads
like `kubectl get pods` keep working because admission only gates
writes. Verify all green proves config, flags, mounts, health, and
the deny behavior together.

## What to remember for the exam

- Three files/pieces: kubeconfig (where the backend is),
  AdmissionConfiguration (how to behave), apiserver flags + volume
  (wiring). Miss any one and it fails differently.
- `defaultAllow: false` = fail closed; it is almost always the graded
  requirement.
- Flag names: `--enable-admission-plugins` (append, do not duplicate)
  and `--admission-control-config-file`.
- Static pod + new file path = hostPath volume AND volumeMount, or
  crashloop. Diagnose with `crictl ps -a` and `crictl logs`.
- Docs source: kubernetes.io "admission controllers" page, Ctrl+F
  ImagePolicyWebhook, copy the AdmissionConfiguration example.
