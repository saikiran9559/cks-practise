# Scenario 05: Encrypt pod-to-pod traffic with Cilium WireGuard

**Domain:** minimize-microservice-vulnerabilities | **Difficulty:** Medium | **Time:** ~10 min
**Playground:** REQUIRES a cluster whose CNI is Cilium. The standard
KillerCoda kubeadm playgrounds may ship a different CNI; setup checks
and refuses if Cilium is absent. Use a Cilium-based playground (for
example the Cilium scenarios on KillerCoda) or any kubeadm cluster
installed with Cilium.

## Setup
```bash
bash lab.sh setup
```
Wait for: `Environment ready`

## Task

Traffic between pods on different nodes currently crosses the network
unencrypted. Enable Cilium's transparent WireGuard encryption:

1. Turn on WireGuard encryption in the Cilium configuration
   (helm values or the `cilium-config` ConfigMap, your choice).
2. Restart the Cilium agents so the setting takes effect.
3. Save the encryption status line reported by a Cilium agent to
   `/root/cilium-encryption.txt`.

Do not change the cluster's pod CIDR, tunnel mode, or any other
Cilium setting.

## Acceptance criteria
- [ ] cilium-config has WireGuard encryption enabled
- [ ] cilium agents are Running after the change
- [ ] agent status reports encryption mode Wireguard
- [ ] `/root/cilium-encryption.txt` contains that status line

## Reference docs (allowed in the exam)

- https://docs.cilium.io/en/stable/security/network/encryption-wireguard/ (Ctrl+F "wireguard")

## Hints
<details><summary>Hint 1: where to look</summary>
docs.cilium.io (allowed in the exam): search "wireguard". With helm:
`helm upgrade cilium cilium/cilium -n kube-system --reuse-values
--set encryption.enabled=true --set encryption.type=wireguard`.
Without helm: set `enable-wireguard: "true"` in the cilium-config
ConfigMap.
</details>
<details><summary>Hint 2: the mechanism</summary>
Agents read the config at startup:
`kubectl -n kube-system rollout restart ds/cilium`, wait for the
rollout, then
`kubectl -n kube-system exec ds/cilium -- cilium-dbg status | grep -i encryption`
(older images call the binary `cilium` instead of `cilium-dbg`).
</details>
