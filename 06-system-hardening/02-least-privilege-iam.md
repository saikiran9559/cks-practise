# Least-privilege identity and access on the node

When it shows up: "user X must not log in", "remove X from the sudo
group", "harden sshd: no root login, no passwords". Linux users and
ssh, over ssh to the node.

## Users and groups

```bash
id jane                         # uid, gid, groups
getent passwd | tail            # local users (real ones have /home + shell)
getent group sudo               # who can sudo

usermod -L jane                 # lock password login
usermod -s /usr/sbin/nologin jane   # no interactive shell at all
usermod -e 1 jane               # expire the account entirely
deluser jane sudo               # out of the sudo group (or: gpasswd -d jane sudo)
userdel -r jane                 # delete user + home (only when dictated)
```

"Must not be able to log in" = lock AND nologin shell is the safe
double; locking alone still allows ssh-key logins.

## sudoers

```bash
visudo                          # edits /etc/sudoers with syntax check
ls /etc/sudoers.d/              # per-user drop-ins live here; delete the bad one
```

Red flags to remove when auditing: `jane ALL=(ALL) NOPASSWD:ALL`,
whole-group grants nobody asked for. Least privilege form if a task
wants one command: `jane ALL=(root) NOPASSWD:/usr/bin/systemctl restart kubelet`.

## sshd hardening (/etc/ssh/sshd_config)

```
PermitRootLogin no            # DEFAULT prohibit-password (keys still work!)
PasswordAuthentication no     # keys only
```

Apply: `systemctl restart sshd` (or ssh). Check effective values,
including drop-ins under /etc/ssh/sshd_config.d/ which OVERRIDE the
main file:

```bash
sshd -T | grep -Ei 'permitrootlogin|passwordauthentication'
```

## Traps

- Edited sshd_config but `sshd -T` shows the old value: a drop-in in
  `sshd_config.d/*.conf` wins; edit or remove it.
- Keep your own session open while restarting sshd; verify with a
  second ssh before closing the first.
- `PermitRootLogin no` vs `prohibit-password`: the task saying "root
  must not log in via ssh AT ALL" wants `no`.
