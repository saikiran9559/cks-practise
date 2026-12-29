# Scenario 03 walkthrough: two rogue listeners and no host firewall

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

Two layers of "close the port", in order: first kill the SERVICE
behind it (a dead service beats a filtered one, and a filtered-but-
running service is still a finding), then raise the FIREWALL as the
backstop with default deny and explicit allows. ufw rules are written
first, enabled last; the one unforgivable ordering mistake is
`ufw enable` with default deny before the 22/tcp allow exists, which
cuts off a real ssh session mid-exam. Also know what ufw does NOT do
on a Kubernetes node: pod-to-pod traffic largely bypasses the INPUT
chain, so ufw protects the host's own listeners; pod traffic policy is
NetworkPolicy's job.

## Step 1: identify both listeners

```bash
ss -ltnp 'sport = :1234'
ss -ltnp 'sport = :5678'
```

Expected: each shows a LISTEN on `0.0.0.0` with a python3 pid. Binding
0.0.0.0 is what makes these an exposure (loopback-only listeners would
be a lesser finding). Pids in hand, next map them to units.

## Step 2: map pids to units and remove the services

```bash
systemctl status <pid>        # once per pid
systemctl disable --now cks-reportd.service
systemctl disable --now cks-scratchd.service
ss -ltn 'sport = :1234'; ss -ltn 'sport = :5678'
```

Expected: `systemctl status <pid>` names `cks-reportd.service` and
`cks-scratchd.service`; `disable --now` is stop + disable in one
command. The two ss checks must print nothing; if a listener survives,
`Restart=always` respawned it because you killed the pid instead of
stopping the unit.

## Step 3: set the firewall defaults

```bash
ufw default deny incoming
ufw default allow outgoing
```

Defaults first, while the firewall is still DISABLED: nothing is
enforced yet, so the order inside this step is safe. Deny incoming is
the hardening baseline; allow outgoing keeps the node's own traffic
(image pulls, apiserver calls) working.

## Step 4: write every allow rule BEFORE enabling

```bash
ufw allow 22/tcp          # ssh: THE rule that must exist before enable
ufw allow 6443/tcp        # kube-apiserver
ufw allow 10250/tcp       # kubelet API (apiserver -> kubelet)
```

Trap at this exact step: on a real server, enabling a default-deny
firewall without the 22/tcp rule kills your ssh session and the exam
task with it. The allow list is written down completely first; enable
is always the LAST firewall command.

## Step 5: enable and read back the result

```bash
ufw --force enable
ufw status verbose
```

`--force` skips the interactive y/N prompt (scripts and muscle memory
both prefer it). Expected in the readback: `Status: active`, defaults
`deny (incoming), allow (outgoing)`, and three ALLOW IN rows for
22/tcp, 6443/tcp, 10250/tcp. If a rule is missing here, it does not
exist, whatever you typed.

## Step 6: prove it

```bash
bash lab.sh verify
```

All green proves both layers: the rogue units are stopped and off the
boot sequence (service layer), and the firewall is active with deny-by-
default plus exactly the dictated allows (network layer).

## What to remember for the exam

- Close ports by stopping the owning unit (`ss -ltnp` -> pid ->
  `systemctl status <pid>` -> `disable --now`), never by killing pids.
- ufw order: defaults, then ALL allows (22 first), `ufw enable` last.
- `ufw status verbose` is the only truth about defaults and rules;
  read it back after enabling.
- 0.0.0.0 listeners are the exposure; 127.0.0.1 listeners usually are
  not the finding.
- ufw guards the host's listeners; pod-to-pod restrictions belong to
  NetworkPolicy, not the node firewall.
