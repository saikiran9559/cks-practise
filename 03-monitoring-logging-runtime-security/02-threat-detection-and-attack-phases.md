# Threat detection and the phases of an attack

When it shows up: rarely as its own task; it is the reading skill
behind "something is mining crypto in this cluster, find it and kill
it" and behind interpreting Falco/audit output fast. Docs: search
"cloud native security" on kubernetes.io for the 4C model
(`/docs/concepts/security/overview/`).

## The 4C layers

Cloud -> Cluster -> Container -> Code. Each layer can only be as
secure as the ones outside it; exam answers usually name the layer a
control belongs to (NetworkPolicy = cluster, seccomp = container,
image pinning = code/supply chain).

## Attack phases, and where you would SEE each one

1. Recon: probing the apiserver, listing services. Seen in: audit
   logs (anonymous or unusual `list`/`get` storms, 401/403s).
2. Initial access / exploit: vulnerable app or exposed dashboard.
   Seen in: app logs, Falco "shell in container".
3. Persistence: new workloads, cronjobs, mutated images, added
   ClusterRoleBindings. Seen in: audit logs (`create` on
   clusterrolebindings/daemonsets by odd identities),
   `kubectl get events -A`.
4. Privilege escalation / lateral movement: service account token
   abuse, hostPath mounts, exec into other pods. Seen in: audit logs
   (exec, token requests), Falco (`/var/run/secrets` reads by
   unexpected procs).
5. Exfiltration / impact: crypto miners (CPU pegged), data pushed
   out. Seen in: `kubectl top pods -A`, odd egress connections.

## The hunting commands

```bash
kubectl top pods -A --sort-by=cpu | head          # miners float to the top
kubectl get pods -A -o wide --sort-by=.metadata.creationTimestamp
kubectl get events -A --sort-by=.lastTimestamp | tail -30
# on the node:
ps aux --sort=-%cpu | head                        # process behind the pod
ss -tnp | grep -v 6443                            # who talks to whom
ls -lt /usr/bin /usr/local/bin | head             # recently dropped binaries
crictl ps; crictl pods                            # container <-> pod mapping
```

Audit-log side of the hunt: see
[04-audit-logging.md](04-audit-logging.md); Falco side:
[01-falco-behavioral-analytics.md](01-falco-behavioral-analytics.md).

## Trap

When the task says "identify the bad pod and delete it", grade-safe
order is: record what the task asks for FIRST (name/namespace into
the dictated file), then delete. Deleting first loses the evidence
the verifier reads.
