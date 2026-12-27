# Cluster Hardening (15%)

One file per topic in this folder; the checklist below links to each
topic's notes.

## Checklist

- [ ] Use Role Based Access Controls to minimize exposure (Roles,
  ClusterRoles, bindings, auditing who can do what):
  [01-rbac.md](01-rbac.md)
- [ ] Exercise caution in using service accounts (disable defaults,
  automountServiceAccountToken: false, minimize permissions):
  [02-service-accounts.md](02-service-accounts.md)
- [ ] Restrict access to the Kubernetes API (anonymous auth,
  NodeRestriction admission, kubelet authn/authz):
  [03-restrict-api-access.md](03-restrict-api-access.md)
- [ ] Upgrade Kubernetes to avoid vulnerabilities (kubeadm upgrade
  flow, version skew policy):
  [04-upgrade-kubernetes.md](04-upgrade-kubernetes.md)
