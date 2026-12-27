# Scenario 05 walkthrough: Cilium WireGuard pod-to-pod encryption

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

Pod traffic that crosses NODES normally rides the wire unencrypted;
anyone on the network path can read it. Cilium can wrap all of it in
WireGuard transparently: no app changes, no certificates, the agents
handle peering and keys themselves. Three facts drive every command
here: the setting lives in Cilium's CONFIG (helm values or the
`cilium-config` ConfigMap, same data either way), agents read config
only AT STARTUP (so a restart is mandatory, not optional), and the
proof lives in the agent's own status output, not in any Kubernetes
object. Same-node pod traffic stays unencrypted by design; it never
leaves the node.

## Step 1: confirm the starting state

```bash
kubectl -n kube-system exec ds/cilium -- cilium-dbg status | grep -i encryption
kubectl -n kube-system get cm cilium-config -o jsonpath='{.data.enable-wireguard}'; echo
```

Expected: `Encryption: Disabled` and an empty or `false` ConfigMap
value. On older Cilium images the agent binary is `cilium`, not
`cilium-dbg`; if the first exec errors with "executable file not
found", swap the binary name, not your approach.

## Step 2: enable WireGuard in the config

```bash
kubectl -n kube-system patch cm cilium-config --type merge \
  -p '{"data":{"enable-wireguard":"true"}}'
```

Or, when the cluster was installed with helm and you prefer values:

```bash
helm upgrade cilium cilium/cilium -n kube-system --reuse-values \
  --set encryption.enabled=true --set encryption.type=wireguard
```

Docs search term: "wireguard" on docs.cilium.io (allowed in the
exam). Two traps: `encryption.type` DEFAULTS to ipsec in some chart
versions, so when using helm always say `type=wireguard` explicitly;
and the ConfigMap value is the STRING "true" (quoted), since
ConfigMap data is strings only.

## Step 3: restart the agents

```bash
kubectl -n kube-system rollout restart ds/cilium
kubectl -n kube-system rollout status ds/cilium --timeout=180s
```

Expected: the daemonset rolls and comes back ready. This step is
where the task is actually won or lost: patching the ConfigMap alone
changes NOTHING in running agents; they only read it at startup. The
rollout status wait also protects you from grading too early while
agents are still restarting.

## Step 4: read the proof from an agent and save it

```bash
kubectl -n kube-system exec ds/cilium -- cilium-dbg status | grep -i '^Encryption'
kubectl -n kube-system exec ds/cilium -- cilium-dbg status \
  | grep -i '^Encryption' > /root/cilium-encryption.txt
```

Expected: `Encryption: Wireguard` with the interface and peer count
in brackets. Deeper inspection when you want it:
`cilium-dbg encrypt status` lists keys and peers, and on the node
`ip link show cilium_wg0` shows the WireGuard interface the agents
created.

## Step 5: prove it to the grader

```bash
bash lab.sh verify
```

All green proves the ConfigMap flag, every agent ready, the agent
status reporting Wireguard, and the proof line saved at the dictated
path.

## What to remember for the exam

- Config change + agent restart, always as a pair; agents read
  config at startup only.
- ConfigMap key: `enable-wireguard: "true"`; helm:
  `encryption.enabled=true` AND `encryption.type=wireguard` (type
  defaults to ipsec in some versions).
- Proof command: `cilium-dbg status | grep -i encryption` inside any
  cilium agent pod; binary is `cilium` on older images.
- WireGuard encrypts pod traffic BETWEEN nodes; same-node traffic is
  not encrypted and that is expected.
- "Encryption" in Cilium tasks means WireGuard/IPsec transparent
  encryption, not mTLS/mutual auth; different feature, different
  flags.
