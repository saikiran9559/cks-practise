# Cluster Hardening practice scenarios

Self-contained drills for the Cluster Hardening domain (15%), built
for the KillerCoda `kubernetes-kubeadm-1node` playground (any kubeadm
cluster where you have root on the controlplane works). Scenarios 03
and 04 edit control plane components (apiserver manifest, kubelet
config) directly on the controlplane node; their setup backs the
original file up and cleanup restores it.

How to run one scenario:

1. Open the playground, clone/copy this folder onto controlplane.
2. `bash <scenario>/lab.sh setup` and wait for "Environment ready".
3. Read `<scenario>/question.md`, start a timer, do the task.
4. `bash <scenario>/lab.sh verify` grades you: every line pass/fail,
   exit code 0 = all green.
5. `bash <scenario>/lab.sh cleanup` removes everything the scenario
   created and restores any component config it changed.

| # | Scenario | Drills | Time |
|---|---|---|---|
| 01 | rbac-least-privilege | replace a *:* ClusterRoleBinding with a minimal Role + RoleBinding, prove it with auth can-i | 8 min |
| 02 | serviceaccount-lockdown | dedicated SA, automountServiceAccountToken false at SA and pod level | 8 min |
| 03 | apiserver-anonymous-off | set --anonymous-auth=false and enable NodeRestriction in the static pod manifest, survive the restart | 10 min |
| 04 | kubelet-hardening | anonymous off, Webhook authz, readOnlyPort 0 in the kubelet config | 10 min |
| 05 | audit-dangerous-bindings | find cluster-admin-to-SA and secrets-to-system:authenticated grants among decoys, delete only those | 8 min |
