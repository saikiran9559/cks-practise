# Cluster Setup (10%)

One file per topic in this folder; the checklist below links to each
topic's notes.

## Checklist

- [ ] Use Network security policies to restrict cluster level access
  (NetworkPolicy: default deny, ingress/egress, selectors):
  [01-network-policies.md](01-network-policies.md)
- [ ] Use CIS benchmark to review the security configuration of
  Kubernetes components: etcd, kubelet, kubedns, kubeapi (kube-bench):
  [02-cis-benchmark-kube-bench.md](02-cis-benchmark-kube-bench.md)
- [ ] Properly set up Ingress with TLS (TLS secret, ingress tls
  block, verifying the served cert):
  [03-ingress-tls.md](03-ingress-tls.md)
- [ ] Protect node metadata and endpoints (block cloud metadata API
  with NetworkPolicy, kubelet port exposure):
  [04-protect-node-metadata-and-endpoints.md](04-protect-node-metadata-and-endpoints.md)
- [ ] Verify platform binaries before deploying (sha256/sha512
  checksums of kubectl/kubeadm/kubelet downloads):
  [05-verify-platform-binaries.md](05-verify-platform-binaries.md)
