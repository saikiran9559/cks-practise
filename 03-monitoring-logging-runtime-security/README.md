# Monitoring, Logging, and Runtime Security (20%)

One file per topic in this folder; the checklist below links to each
topic's notes.

## Checklist

- [ ] Perform behavioral analytics to detect malicious activities
  (Falco: rules, outputs, finding which rule fired):
  [01-falco-behavioral-analytics.md](01-falco-behavioral-analytics.md)
- [ ] Detect threats and investigate phases of attack and bad actors
  in the environment (4C model, hunting commands):
  [02-threat-detection-and-attack-phases.md](02-threat-detection-and-attack-phases.md)
- [ ] Ensure immutability of containers at runtime
  (readOnlyRootFilesystem, no privilege escalation, drop
  capabilities): [03-container-immutability.md](03-container-immutability.md)
- [ ] Use Kubernetes audit logs to monitor access (audit policy,
  stages, levels, apiserver audit flags):
  [04-audit-logging.md](04-audit-logging.md)
