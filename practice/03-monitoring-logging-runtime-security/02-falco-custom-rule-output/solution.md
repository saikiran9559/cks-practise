# Scenario 02 walkthrough: rewrite the shell-alert output

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

Falco loads rule files in the order listed in `/etc/falco/falco.yaml`:
the stock `falco_rules.yaml` first, then `falco_rules.local.yaml`. A
rule in the local file with the SAME `rule:` name replaces the stock
one entirely. That is the whole override mechanism, and it has two
consequences this scenario drills: you must copy the WHOLE rule block
(a floating `output:` line is not a rule), and nothing takes effect
until Falco restarts, because rules are compiled at startup.

## Step 1: find the stock rule

```bash
grep -n -B2 -A12 'rule: Terminal shell in container' /etc/falco/falco_rules.yaml
```

Expected: the full block with `desc`, a multi-line `condition`
(including `proc.tty != 0`, remember that for the trigger step),
`output`, and `priority: NOTICE`. You copy from here so the override
keeps the original condition and priority, exactly as the task
demands.

## Step 2: write the override

```bash
vim /etc/falco/falco_rules.local.yaml
```

Paste the whole rule, change ONLY the output line:

```yaml
- rule: Terminal shell in container
  desc: A shell was used as the entrypoint/exec point into a container with an attached terminal (custom output)
  condition: >
    <the original condition, verbatim>
  output: >
    FALCO_CKS time=%evt.time user=%user.name container_id=%container.id pod=%k8s.pod.name
  priority: NOTICE
EOF
```

The field names come from the Falco docs (allowed in the exam):
falco.org, search "supported fields". Trap at this step: the stock
rules file must stay untouched; the grader compares its checksum.

## Step 3: restart and confirm the load

```bash
systemctl restart falco-modern-bpf.service
journalctl -u falco-modern-bpf --no-pager | tail -5
```

Expected: lines loading both rule files and no validation errors. A
YAML or filter-syntax error does not always kill the unit; it can
skip your file and keep the stock rule, so the restart alone proves
nothing. Read the log.

## Step 4: trigger the rule

```bash
kubectl exec -it shell-target -n team-silver -- sh
exit
```

The `-it` matters: the condition requires `proc.tty != 0`, so a
non-interactive `kubectl exec ... -- sh -c exit` never fires it. This
is the single most common "my rule does not work" dead end.
(`solution.sh` wraps the exec in `script -qec` purely because scripts
have no tty; by hand, `-it` is enough.)

## Step 5: capture one alert line

```bash
journalctl -u falco-modern-bpf --no-pager | grep FALCO_CKS | tail -1 \
  > /opt/course/falco/shell-alert.txt
cat /opt/course/falco/shell-alert.txt
```

Expected: one line containing `FALCO_CKS time=... user=...
container_id=... pod=shell-target`. If the grep is empty, the rule
did not fire: recheck step 3 (did your file load?) and step 4 (was
there a tty?).

## Step 6: prove it

```bash
bash lab.sh verify
```

All green proves: the local file overrides the right rule name with
every dictated token, the stock file is byte-identical to before,
Falco restarted AFTER your edit (mtime vs service start time), and a
real alert for the right pod landed in the answer file.

## What to remember for the exam

- Override = full rule block in `falco_rules.local.yaml`, same
  `rule:` name, stock file untouched.
- Rules compile at startup; `systemctl restart falco...` after every
  edit, then read the journal for load errors.
- `Terminal shell in container` needs a tty: trigger with
  `kubectl exec -it`.
- Output fields are `%field.name` tokens; the list is on falco.org
  under "supported fields" (`falco --list` offline).
- The falco unit name on modern installs: `falco-modern-bpf.service`.
