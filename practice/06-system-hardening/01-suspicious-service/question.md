# Scenario 01: Unknown listener on tcp/61337

**Domain:** system-hardening | **Difficulty:** Easy | **Time:** ~8 min

Runs on the controlplane node of a KillerCoda `kubernetes-kubeadm-1node`
playground (root shell). No Kubernetes objects involved; this is a host
task.

## Setup

```bash
bash lab.sh setup
```

Wait for: `✅ Environment ready (listener confirmed on tcp/61337). Start your timer!`

## Task

A port scan of this node reported an unexpected listener on
`tcp/61337`. The security team suspects a planted service.

1. Identify the process listening on port 61337 and the systemd unit
   that manages it.
2. Stop the unit, disable it, and mask it so it can never be started
   again, not even manually.
3. Delete the executable the unit was running.
4. Write the full unit name (including the `.service` suffix) to
   `/opt/course/05-01/unit.txt`.

Do not reboot the node.

## Acceptance criteria

- [ ] Nothing listens on tcp/61337
- [ ] The unit is not active
- [ ] The unit is masked
- [ ] The executable is removed from disk
- [ ] `/opt/course/05-01/unit.txt` contains the exact unit name

## Reference docs (allowed in the exam)

- No doc site needed; man pages on the node (`man ss`, `man systemctl`)
  are the reference.

## Hints

<details><summary>Hint 1: where to look</summary>
`ss -ltnp 'sport = :61337'` prints the pid and process name behind the
port. `systemctl status <pid>` maps a pid to the unit that started it.
</details>

<details><summary>Hint 2: the mechanism</summary>
`systemctl stop` ends it now, `disable` removes it from boot, `mask`
points the unit at /dev/null so even `systemctl start` fails. The unit
file's ExecStart line tells you which executable to delete.
</details>
