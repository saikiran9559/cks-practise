#!/usr/bin/env bash
# Solution for 04-image-policy-webhook
#
# Diagnosis path:
#   ls /etc/kubernetes/epconfig/        -> kubeconfig.yaml is provided,
#     admission_config.yaml is the missing half.
#   Docs: kubernetes.io, search "admission controllers", Ctrl+F
#   "ImagePolicyWebhook" -> copy the AdmissionConfiguration example.
#   "Reject when backend unreachable" = defaultAllow: false (the
#   webhook can never answer here: nothing listens on 127.0.0.1:12345).
#   The apiserver is a static pod: new flags AND a hostPath volume +
#   volumeMount are all edits to kube-apiserver.yaml; kubelet restarts
#   it on save.
set -euo pipefail

EPDIR=/etc/kubernetes/epconfig
MANIFEST=/etc/kubernetes/manifests/kube-apiserver.yaml

# 1. the admission configuration file
sudo tee "$EPDIR/admission_config.yaml" >/dev/null <<'CFG'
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
CFG

# 2. apiserver manifest edits, scripted with sed for repeatability; by
#    hand you would vim the same three spots.
#    a) append ImagePolicyWebhook to the existing enable-admission-plugins
sudo sed -i 's|--enable-admission-plugins=\([^"]*\)|--enable-admission-plugins=\1,ImagePolicyWebhook|' "$MANIFEST"
#    b) add the config-file flag right after the plugins flag
sudo sed -i '/--enable-admission-plugins=/a\    - --admission-control-config-file=/etc/kubernetes/epconfig/admission_config.yaml' "$MANIFEST"
#    c) volumeMount (indentation must match the existing list items)
sudo sed -i '/volumeMounts:/a\    - mountPath: /etc/kubernetes/epconfig\n      name: epconfig\n      readOnly: true' "$MANIFEST"
#    d) hostPath volume
sudo sed -i '/^  volumes:/a\  - hostPath:\n      path: /etc/kubernetes/epconfig\n      type: DirectoryOrCreate\n    name: epconfig' "$MANIFEST"

# 3. wait for the static pod to come back; a typo here = crashloop,
#    diagnose with: crictl ps -a | grep apiserver; crictl logs <id>
echo -n "waiting for apiserver"
for _ in $(seq 1 36); do
  kubectl get --raw /readyz >/dev/null 2>&1 && break
  echo -n "."; sleep 5
done
echo ""
kubectl get --raw /readyz

# 4. prove the policy bites: backend is down + defaultAllow=false means
#    EVERY pod create is denied
kubectl run ipw-test --image=nginx:1.27-alpine --restart=Never 2>&1 | head -1 || true

echo "done; run: bash lab.sh verify"
