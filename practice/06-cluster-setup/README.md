# Cluster Setup practice scenarios

Self-contained drills for the Cluster Setup domain (10%), built for
the KillerCoda `kubernetes-kubeadm-1node` playground (any kubeadm
cluster with a NetworkPolicy-capable CNI works). Scenarios 03, 04 and
06 touch the controlplane node directly; run everything as root on
controlplane.

How to run one scenario:

1. Open the playground, clone/copy this folder onto controlplane.
2. `bash <scenario>/lab.sh setup` and wait for "Environment ready".
3. Read `<scenario>/question.md`, start a timer, do the task.
4. `bash <scenario>/lab.sh verify` grades you: every line pass/fail,
   exit code 0 = all green.
5. `bash <scenario>/lab.sh cleanup` removes everything the scenario
   created and restores any cluster config it changed.

| # | Scenario | Drills | Time |
|---|---|---|---|
| 01 | default-deny | default-deny-all NetworkPolicy + DNS egress allowance | 10 min |
| 02 | allow-frontend-backend | selector-scoped ingress allow on top of default deny | 10 min |
| 03 | kube-bench-fixes | run kube-bench, remediate apiserver + kubelet CIS findings | 20 min |
| 04 | ingress-tls | TLS secret + Ingress tls block, prove the served cert | 15 min |
| 05 | block-metadata-access | egress ipBlock/except for 169.254.169.254, scoped allow | 12 min |
| 06 | verify-binaries | sha256sum --check hunt for a tampered binary | 8 min |

Caveats:

- 03 restarts the apiserver and kubelet; if verify cannot reach the
  API, wait 30s and retry. Cleanup restores the original manifests
  from /tmp backups.
- 04 installs ingress-nginx (controller-v1.12.0 baremetal manifest);
  setup needs 2-3 minutes and internet access.
- 05 grades policy structure, not live traffic: the playground has no
  real metadata service on 169.254.169.254 (question.md says so).
