# System Hardening (15%)

One file per topic in this folder; the checklist below links to each
topic's notes.

## Checklist

- [ ] Minimize host OS footprint, reduce attack surface (remove
  packages/services, find and stop suspicious processes):
  [01-minimize-host-os-footprint.md](01-minimize-host-os-footprint.md)
- [ ] Use least-privilege identity and access management (users,
  groups, sudo, SSH hardening):
  [02-least-privilege-iam.md](02-least-privilege-iam.md)
- [ ] Minimize external access to the network (ufw firewall rules,
  open-port auditing with ss):
  [03-minimize-external-network-access.md](03-minimize-external-network-access.md)
- [ ] Appropriately use kernel hardening tools: AppArmor and seccomp
  (profiles, loading, securityContext wiring):
  [04-apparmor-and-seccomp.md](04-apparmor-and-seccomp.md)
