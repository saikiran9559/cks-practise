# Scenario 03: Two rogue listeners and no host firewall

**Domain:** system-hardening | **Difficulty:** Medium | **Time:** ~10 min

Runs on the controlplane node of a KillerCoda `kubernetes-kubeadm-1node`
playground (root shell). Host task, no Kubernetes objects.

## Setup

```bash
bash lab.sh setup
```

Wait for: `✅ Environment ready (both listeners confirmed). Start your timer!`

## Task

A network scan found this node listening on `tcp/1234` and `tcp/5678`,
neither of which is an approved port, and the host firewall is off.

1. Identify the services behind ports 1234 and 5678. Stop both and
   disable them so they do not return on boot. Afterwards nothing may
   listen on either port.
2. Configure ufw on this node:
   - default: deny incoming, allow outgoing
   - allow incoming `22/tcp`, `6443/tcp`, and `10250/tcp`
   - enable the firewall

CAUTION (exam habit): always add the allow rule for 22/tcp BEFORE
running `ufw enable`; on a real ssh session enabling first cuts you
off. The KillerCoda web terminal does not ride on ssh, but practise the
safe order anyway.

## Acceptance criteria

- [ ] Nothing listens on tcp/1234 or tcp/5678
- [ ] Both rogue units are stopped and not enabled
- [ ] ufw is active
- [ ] ufw defaults: deny (incoming), allow (outgoing)
- [ ] ufw allows 22/tcp, 6443/tcp, 10250/tcp

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/reference/networking/ports-and-protocols/
  (Ctrl+F "Control plane") for which ports a kubeadm node legitimately
  needs
- Otherwise no doc site needed; man pages on the node (`man ufw`,
  `man ss`) are the reference.

## Hints

<details><summary>Hint 1: where to look</summary>
`ss -ltnp 'sport = :1234'` names the pid; `systemctl status <pid>`
names the unit. Repeat for 5678.
</details>

<details><summary>Hint 2: the mechanism</summary>
`systemctl disable --now <unit>` does stop + disable in one step. For
the firewall: `ufw default deny incoming`, `ufw default allow outgoing`,
three `ufw allow <port>/tcp` lines, then `ufw enable`, and read back
`ufw status verbose`.
</details>
