# Protect node metadata and endpoints

When it shows up: "block pod access to the cloud metadata service",
"ensure the kubelet read-only port is closed". Two separate controls:
a NetworkPolicy for the metadata IP, node/kubelet settings for the
ports.

## Cloud metadata API (169.254.169.254)

Every cloud exposes instance metadata on `169.254.169.254`; it can
hold node credentials and bootstrap tokens. A pod that can curl it
can often steal the node's cloud identity. Block it with egress
policy; allow everything else:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: deny-metadata
  namespace: apps
spec:
  podSelector: {}                 # all pods in ns (or the selector dictated)
  policyTypes: ["Egress"]
  egress:
  - to:
    - ipBlock:
        cidr: 0.0.0.0/0
        except:
        - 169.254.169.254/32
```

Allow-list variant for a pod that NEEDS metadata (second policy with
`podSelector.matchLabels` and an egress to `169.254.169.254/32`
only): policies are additive, the labeled pod gets both.

Verify: `kubectl exec <pod> -- curl -s --max-time 2 http://169.254.169.254/` times out.

## Kubelet and other node endpoints

The findings list, and where each is fixed:

- 10250 kubelet API: must require authn/authz
  (`authentication.anonymous.enabled: false`,
  `authorization.mode: Webhook`); test
  `curl -sk https://<node>:10250/pods` -> 401/403.
- 10255 kubelet read-only port: no auth at all; set
  `readOnlyPort: 0` in /var/lib/kubelet/config.yaml, restart kubelet;
  test `curl -s http://<node>:10255/pods` -> refused.
  Details: [../05-cluster-hardening/03-restrict-api-access.md](../05-cluster-hardening/03-restrict-api-access.md)
- 2379 etcd: client-cert-auth on (see the kube-bench note); never
  reachable from pods/outside.
- Host firewall as the backstop for all of these:
  [../06-system-hardening/03-minimize-external-network-access.md](../06-system-hardening/03-minimize-external-network-access.md)

## Traps

- The metadata block must be EGRESS with ipBlock `except`; a plain
  default-deny-egress also kills DNS and app traffic the task wanted
  kept. Read whether the task says "only block metadata" or "deny all
  egress except...".
- 169.254.169.254 is a /32 in `except`, not a /24.
- GKE/EKS style tasks may name the metadata hostname
  (metadata.google.internal); the policy still blocks by IP.
