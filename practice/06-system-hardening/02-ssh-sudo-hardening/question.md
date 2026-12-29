# Scenario 02: Root can ssh in and devuser can sudo everything

**Domain:** system-hardening | **Difficulty:** Medium | **Time:** ~10 min

Runs on the controlplane node of a KillerCoda `kubernetes-kubeadm-1node`
playground (root shell). Host task, no Kubernetes objects.

## Setup

```bash
bash lab.sh setup
```

Wait for: `✅ Environment ready (relaxed sshd config confirmed). Start your timer!`

## Task

An audit of this node found two identity problems:

1. The effective sshd configuration allows root login and password
   authentication. Change the EFFECTIVE configuration so that:
   - `PermitRootLogin` is `no`
   - `PasswordAuthentication` is `no`
   The sshd service must be running afterwards. Verify your result with
   `sshd -T`; editing a file that is later overridden does not count.
2. The user `devuser` currently has passwordless sudo for ALL commands.
   Reduce it to exactly one allowed command, passwordless:
   `/usr/bin/systemctl restart kubelet`.
   `devuser` must keep a working login shell; do not delete or lock the
   account.

## Acceptance criteria

- [ ] `sshd -T` reports `permitrootlogin no`
- [ ] `sshd -T` reports `passwordauthentication no`
- [ ] The ssh service is active
- [ ] `sudo -l -U devuser` lists only the kubelet restart command, no ALL
- [ ] `devuser` still has a valid login shell

## Reference docs (allowed in the exam)

- No doc site needed; man pages on the node (`man sshd_config`,
  `man sudoers`, `man visudo`) are the reference.

## Hints

<details><summary>Hint 1: where to look</summary>
`sshd -T | grep -Ei 'permitrootlogin|passwordauthentication'` shows the
EFFECTIVE values. If your edit does not show up there, look at
/etc/ssh/sshd_config.d/ : the main config Includes that directory at the
TOP, and in sshd the FIRST occurrence of a keyword wins.
</details>

<details><summary>Hint 2: the mechanism</summary>
Fix the drop-in that sets the relaxed values (edit or delete it), then
restart sshd. For sudo, replace the content of the devuser file in
/etc/sudoers.d/ with a single-command rule and validate it with
`visudo -cf <file>` before trusting it.
</details>
