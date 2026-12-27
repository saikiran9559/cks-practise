# Minimize Microservice Vulnerabilities (20%)

One file per topic in this folder; the checklist below links to each
topic's notes.

## Checklist

- [ ] Use appropriate pod security standards (Privileged, Baseline,
  Restricted; Pod Security Admission labels on namespaces):
  [01-pod-security-standards.md](01-pod-security-standards.md)
- [ ] Manage Kubernetes secrets (creation, mounting, encryption at
  rest, risks of env vars vs volume mounts):
  [02-managing-secrets.md](02-managing-secrets.md)
- [ ] Understand and implement isolation techniques (multi-tenancy,
  sandboxed containers: gVisor/runsc, Kata; RuntimeClass):
  [03-isolation-and-sandboxing.md](03-isolation-and-sandboxing.md)
- [ ] Implement Pod-to-Pod encryption using Cilium (WireGuard /
  transparent encryption):
  [04-cilium-pod-to-pod-encryption.md](04-cilium-pod-to-pod-encryption.md)
