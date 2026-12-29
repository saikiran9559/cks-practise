# Scenario 02: Rewrite the shell-alert output format

**Domain:** monitoring-logging-runtime-security | **Difficulty:** Medium | **Time:** ~12 min
**Playground:** kubernetes-kubeadm-1node (needs root on controlplane; setup installs Falco if missing)

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready. Start your timer!`

## Task

Falco runs as a systemd service on the controlplane. The security team
wants the stock rule `Terminal shell in container` to produce a custom,
machine-parsable alert line.

1. Override the rule `Terminal shell in container` in
   `/etc/falco/falco_rules.local.yaml` (do NOT edit
   `/etc/falco/falco_rules.yaml`) so that its output is exactly:

   ```
   FALCO_CKS time=%evt.time user=%user.name container_id=%container.id pod=%k8s.pod.name
   ```

   Keep the rule's original condition and priority.
2. Restart Falco so the override takes effect.
3. Trigger the rule: open an interactive shell in the pod
   `shell-target` in namespace `team-silver` (`kubectl exec -it`) and
   exit again.
4. Save ONE matching alert line (the full journal line is fine, as
   long as it contains the custom output) into
   `/opt/course/falco/shell-alert.txt`.

Constraints:
- `/etc/falco/falco_rules.yaml` must remain unmodified.
- The override must live in `/etc/falco/falco_rules.local.yaml` and
  keep the exact rule name.

## Acceptance criteria

- [ ] falco_rules.local.yaml overrides `Terminal shell in container` with the dictated output string
- [ ] The stock rules file is untouched
- [ ] Falco service is active (restarted with the override loaded)
- [ ] `/opt/course/falco/shell-alert.txt` contains a fired alert with `FALCO_CKS`, `container_id=` and `pod=shell-target`

## Reference docs (allowed in the exam)

- https://falco.org/docs/rules/ (Ctrl+F "falco_rules.local.yaml")
- https://falco.org/docs/rules/supported-fields/ (Ctrl+F "user.name")

## Hints

<details><summary>Hint 1: how overrides work</summary>
Copy the ENTIRE rule block (rule, desc, condition, output, priority)
from /etc/falco/falco_rules.yaml into the .local.yaml file, then change
only the output line. Same rule name = override. A bare output-only
snippet is not a valid rule.
</details>

<details><summary>Hint 2: nothing fires?</summary>
The rule requires an attached terminal (proc.tty != 0), so plain
<code>kubectl exec pod -- sh -c exit</code> does NOT trigger it; you
need <code>-it</code>. Check what falco loaded with
<code>journalctl -u falco-modern-bpf | grep -i "loading rules"</code>
and look for syntax errors after your restart.
</details>
