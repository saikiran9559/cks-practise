# Minimize Microservice Vulnerabilities practice scenarios

Self-contained drills for the Minimize Microservice Vulnerabilities
domain (20%), built for the KillerCoda `kubernetes-kubeadm-1node`
playground (root shell on the controlplane node). 03 and 04 touch the
controlplane directly; 05 needs a Cilium CNI cluster (see its
question.md).

How to run one scenario:

1. Open the playground, clone/copy this folder onto controlplane.
2. `bash <scenario>/lab.sh setup` and wait for "Environment ready".
3. Read `<scenario>/question.md`, start a timer, do the task.
4. `bash <scenario>/lab.sh verify` grades you: every line pass/fail,
   exit code 0 = all green.
5. `bash <scenario>/lab.sh cleanup` removes everything the scenario
   created and restores anything it changed (03 restores the
   apiserver manifest and decrypts secrets first).

| # | Scenario | Drills | Time |
|---|---|---|---|
| 01 | pod-security-restricted | enforce restricted PSA on a namespace, then fix the violating deployment | 10 min |
| 02 | secrets-create-and-mount | decode an existing secret, create one, mount read-only + env var | 8 min |
| 03 | etcd-encryption-at-rest | EncryptionConfiguration, apiserver wiring, re-encrypt, etcdctl proof | 15 min |
| 04 | gvisor-runtimeclass | RuntimeClass with runsc handler, sandboxed deployment, dmesg proof | 8 min |
| 05 | cilium-wireguard-encryption | enable WireGuard transparent encryption, verify agent status (Cilium cluster only) | 10 min |
