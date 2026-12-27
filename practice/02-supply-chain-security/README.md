# Supply Chain Security practice scenarios

Self-contained drills for the Supply Chain Security domain (20%),
built for the KillerCoda `kubernetes-kubeadm-1node` playground (any
kubeadm cluster with root on the controlplane works). Internet is
required: setups install trivy/kubesec and scans pull images and the
vulnerability DB.

How to run one scenario:

1. Open the playground, clone/copy this folder onto controlplane.
2. `bash <scenario>/lab.sh setup` and wait for "Environment ready".
3. Read `<scenario>/question.md`, start a timer, do the task.
4. `bash <scenario>/lab.sh verify` grades you: every line pass/fail,
   exit code 0 = all green.
5. `bash <scenario>/lab.sh cleanup` removes everything the scenario
   created (04 also restores the original apiserver manifest).

| # | Scenario | Drills | Time |
|---|---|---|---|
| 01 | dockerfile-hardening | fix a Dockerfile: pin tag, merge apt layers, drop ENV secret, COPY, non-root USER | 8 min |
| 02 | sbom-generate-and-scan | trivy SBOMs in spdx-json and cyclonedx, then scan the SBOM file | 10 min |
| 03 | trivy-find-vulnerable-images | scan 4 deployments, scale CRITICAL-affected ones to 0, report | 12 min |
| 04 | image-policy-webhook | finish an ImagePolicyWebhook setup: AdmissionConfiguration, apiserver flags, volume, prove deny | 15 min |
| 05 | kubesec-manifest-fix | clear critical findings and raise the kubesec score, then run the pod | 12 min |

Caveats:
- 03 pre-scans images at setup to compute the expected answer, so
  grading stays correct as CVE feeds change; setup takes 1-2 min on
  first run (trivy DB download).
- 04 restarts the apiserver; if it crashloops, diagnose with
  `crictl ps -a | grep apiserver` and `crictl logs <id>`, or restore
  `/tmp/kube-apiserver.yaml.orig` over the manifest.
- 05 falls back to the hosted v2.kubesec.io API when the kubesec
  binary cannot be downloaded.
