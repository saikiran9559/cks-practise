# Scenario 01: Something in team-purple is reading /etc/shadow

**Domain:** monitoring-logging-runtime-security | **Difficulty:** Medium | **Time:** ~15 min
**Playground:** kubernetes-kubeadm-1node (needs root on controlplane; setup installs Falco, takes 1-2 min)

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready (Falco confirmed the malicious activity). Start your timer!`

## Task

Falco is running as a systemd service on the controlplane node.

Three deployments run in the `team-purple` namespace: `alpha-api`,
`beta-api` and `gamma-api`. One of them repeatedly reads a sensitive
host-level file from inside its container, and Falco has been logging
alerts about it.

1. Using only Falco output (journalctl for the falco unit, or a
   foreground `falco` run), identify which deployment the malicious
   pod belongs to.
2. Write the answer as `<namespace>/<deployment-name>` (one line,
   e.g. `team-purple/alpha-api`) into `/opt/course/falco/culprit.txt`.
3. Scale the offending deployment to 0 replicas.

Constraints:
- Do NOT scale or delete the two innocent deployments.
- Do NOT uninstall or stop Falco.
- Identify the pod from Falco alerts, not by reading the deployment
  specs (the exam gives you Falco output, learn to read it).

## Acceptance criteria

- [ ] `/opt/course/falco/culprit.txt` contains `team-purple/<the-bad-deployment>`
- [ ] The offending deployment is scaled to 0 and has no pods left
- [ ] Both innocent deployments still have 1 ready replica each
- [ ] The Falco service is still active

## Reference docs (allowed in the exam)

- https://falco.org/docs/rules/supported-fields/ (Ctrl+F "k8s.pod.name")
- https://falco.org/docs/rules/ (Ctrl+F "output")

## Hints

<details><summary>Hint 1: where to look</summary>
The falco unit on this install is usually <code>falco-modern-bpf.service</code>.
<code>journalctl -u falco-modern-bpf --no-pager | grep -i warning</code>
shows past alerts. The stock rule that fires for sensitive file reads
mentions the file name in its output.
</details>

<details><summary>Hint 2: from alert to pod</summary>
The alert line carries the container id and usually
<code>k8s.pod.name</code>. If you only have a container id, map it with
<code>crictl ps --id &lt;id&gt;</code> and <code>crictl pods</code>; the pod
name prefix tells you the deployment.
</details>
