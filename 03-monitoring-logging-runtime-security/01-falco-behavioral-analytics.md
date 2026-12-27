# Falco: behavioral analytics at runtime

When it shows up: "find which pod is running the suspicious process
and note its name", "change the output format of rule X", "make rule
Y log at a different priority". Docs: falco.org/docs is ALLOWED in
the exam; search "rules" and "supported fields" there.

Falco watches syscalls on the node and fires RULES: "a shell was
spawned in a container", "/etc/shadow was read", "outbound connection
to a miner pool". It runs as a systemd service (or DaemonSet) on the
nodes; on the exam it is a service on the node you ssh into.

## Operating it

```bash
systemctl status falco
journalctl -u falco | grep -i "shell"        # past events
falco                                        # run in foreground
falco -M 45                                  # run for 45s then exit (great for sampling)
falco -r /etc/falco/falco_rules.yaml -M 30   # specific rules file
```

Config: `/etc/falco/falco.yaml` (outputs: stdout/file/syslog, and
`rules_file:` list, loaded IN ORDER; later files override earlier).
Rules: `/etc/falco/falco_rules.yaml` (stock, do not edit),
`/etc/falco/falco_rules.local.yaml` (yours: copy a stock rule here
with the same `rule:` name to OVERRIDE it).

## Rule anatomy + the output-format task

```yaml
- rule: Terminal shell in container
  desc: A shell was used as the entrypoint/exec point
  condition: >
    spawned_process and container
    and shell_procs and proc.tty != 0
  output: >
    Shell spawned (user=%user.name container_id=%container.id
    image=%container.image.repository pod=%k8s.pod.name ns=%k8s.ns.name)
  priority: WARNING
```

"Change the output of rule X to show time, container id and pod":
copy the whole rule from falco_rules.yaml into
falco_rules.local.yaml, edit ONLY `output:` (and `priority:` if
asked), restart: `systemctl restart falco`.

Fields you will actually use: `%evt.time`, `%user.name`,
`%proc.name`, `%proc.cmdline`, `%container.id`, `%container.name`,
`%container.image.repository`, `%k8s.pod.name`, `%k8s.ns.name`.
Full list: `falco --list` or docs "supported fields".

## From alert to pod (the investigation chain)

Falco gives a container id; map it to the pod:

```bash
crictl ps --id <container-id>          # name + pod
crictl pods --id $(crictl ps --id <cid> -o json | jq -r '.containers[0].podSandboxId')
# or the reverse: find everything about a pod's containers
crictl ps --name <container-name>
```

Then do whatever the task says: scale the deployment to 0, delete the
pod, record the name in a file at the EXACT path given.

## Traps

- Overriding in .local.yaml needs the FULL rule (condition included),
  not just the changed line; same `rule:` name is what makes it an
  override.
- `falco -M 45` beats staring at journalctl when asked "watch for 45
  seconds and report": deterministic sample window.
- Restart after every rules change; falco does not hot-reload by
  default.
