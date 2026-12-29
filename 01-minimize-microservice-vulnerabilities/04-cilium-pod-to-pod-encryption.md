# Pod-to-pod encryption: Cilium WireGuard (and Istio mTLS)

When it shows up: "enable transparent encryption between pods",
"verify traffic between nodes is encrypted", "which encryption mode is
Cilium using". The curriculum item names both Cilium and Istio; Cilium
is the hands-on one to drill, Istio is below for recognition. Docs:
docs.cilium.io is ALLOWED in the exam; search "encryption wireguard"
there (`/security/network/encryption-wireguard/`).

Cilium encrypts pod traffic that crosses NODES, transparently to the
app. Two modes: WireGuard (simple, no key management, the one the
exam asks for) and IPsec (manual key secret). Same-node pod-to-pod
traffic is not encrypted (it never leaves the node).

## Enable WireGuard encryption

Via helm (cilium is installed with helm on the exam clusters):

```bash
helm upgrade cilium cilium/cilium -n kube-system --reuse-values \
  --set encryption.enabled=true \
  --set encryption.type=wireguard
kubectl -n kube-system rollout restart ds/cilium
```

Or with the cilium CLI if present:

```bash
cilium install ... --set encryption.enabled=true --set encryption.type=wireguard
```

Existing pods keep working; the agents establish WireGuard peering
(interface `cilium_wg0` appears on each node).

## Verify (the gradeable part)

```bash
# quick status, one line says Encryption: Wireguard
kubectl -n kube-system exec ds/cilium -- cilium-dbg status | grep -i encrypt

# detail: peers, keys, interface
kubectl -n kube-system exec ds/cilium -- cilium-dbg encrypt status

# with the cilium CLI
cilium status | grep -i encrypt
```

On a node: `ip link show cilium_wg0` and `wg show` (if wg tools
installed) show the tunnel.

## The Istio way (know it, do not drill it)

Istio encrypts pod-to-pod traffic with mutual TLS between its sidecar
proxies: each workload gets a certificate from istiod, and a
PeerAuthentication resource controls the mode.

```yaml
apiVersion: security.istio.io/v1
kind: PeerAuthentication
metadata:
  name: default
  namespace: istio-system   # mesh-wide when placed here
spec:
  mtls:
    mode: STRICT            # PERMISSIVE (default) accepts plaintext too
```

The contrast worth remembering: Cilium encrypts at the network layer
(node-to-node tunnels, no app changes, no sidecars), Istio encrypts at
the application layer (mTLS between sidecars, adds identity and
authz). If a task hands you a cluster with Istio installed and says
"enforce encryption between services", the answer is STRICT mTLS via
PeerAuthentication; otherwise expect Cilium.

## Traps

- `encryption.type` DEFAULT is `ipsec` in some chart versions; always
  set `type=wireguard` explicitly when WireGuard is asked for.
- The setting lives in the cilium-config ConfigMap
  (`enable-wireguard: "true"`); editing the ConfigMap directly also
  works but you must restart the cilium DaemonSet either way.
- Mutual auth / mTLS (`authentication.mutual.*`) is a different
  Cilium feature; if the task says "encryption", it means
  WireGuard/IPsec transparent encryption, not mTLS.
- Node-to-node encryption is a separate flag
  (`encryption.nodeEncryption=true`); only set it if asked.
