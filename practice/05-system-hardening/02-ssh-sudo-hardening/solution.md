# Scenario 02 walkthrough: root can ssh in and devuser can sudo everything

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

sshd has two views of its configuration: the files, and the EFFECTIVE
config (`sshd -T`). They disagree more often than you expect, because
Ubuntu's `/etc/ssh/sshd_config` begins with
`Include /etc/ssh/sshd_config.d/*.conf` and sshd honors the FIRST
occurrence of every keyword. A drop-in therefore beats anything you
write lower in the main file. The grading (and any real audit) only
believes `sshd -T`, so that is where diagnosis starts and ends. The
sudo half drills least privilege: a sudoers rule is narrowed by
replacing the command list, and every sudoers edit gets validated with
visudo before you rely on it, because one syntax error can break sudo
for the whole host.

## Step 1: read the effective sshd values

```bash
sshd -T | grep -Ei 'permitrootlogin|passwordauthentication'
```

Expected: `permitrootlogin yes` and `passwordauthentication yes`.
These are the values sshd actually runs with. The files must now tell
us WHERE they come from, so next we search all of them.

## Step 2: find which file sets them

```bash
grep -riE 'permitrootlogin|passwordauthentication' /etc/ssh/sshd_config /etc/ssh/sshd_config.d/
```

Expected: the hits are in
`/etc/ssh/sshd_config.d/99-lab-relaxed.conf`. Trap at this exact step:
editing only /etc/ssh/sshd_config and restarting changes NOTHING here,
because the Include at the top of the main file pulls the drop-in in
first and first occurrence wins. Fix the drop-in itself.

## Step 3: fix the drop-in and validate before restarting

```bash
cat > /etc/ssh/sshd_config.d/99-lab-relaxed.conf <<'EOF'
PermitRootLogin no
PasswordAuthentication no
EOF
sshd -t
```

Deleting the file would also work; overwriting it is more explicit.
`sshd -t` syntax-checks the whole config BEFORE the restart: a broken
config kills sshd on restart and locks you out of a real server. Only
restart after `sshd -t` is silent.

## Step 4: restart and re-read the effective config

```bash
systemctl restart ssh 2>/dev/null || systemctl restart sshd
sshd -T | grep -Ei 'permitrootlogin|passwordauthentication'
```

Expected: both now `no`, and the service is active. On a real ssh
session, keep your current session open and test a second login before
closing it; a web terminal like KillerCoda does not depend on sshd, but
practise the habit.

## Step 5: see what devuser can currently sudo

```bash
sudo -l -U devuser
```

Expected: `(ALL) NOPASSWD: ALL`, granted by `/etc/sudoers.d/devuser`.
Unrestricted root, which the task says to narrow to exactly one
command.

## Step 6: replace the grant with a single-command rule

```bash
cat > /etc/sudoers.d/devuser <<'EOF'
devuser ALL=(root) NOPASSWD: /usr/bin/systemctl restart kubelet
EOF
chmod 440 /etc/sudoers.d/devuser
visudo -cf /etc/sudoers.d/devuser
```

The command must be the FULL path; sudoers matches absolute paths, not
bare names. `visudo -cf` validates just this file; skipping it risks a
typo that makes sudo refuse ALL rules for everyone. The account itself
is untouched: shell stays /bin/bash, no lock, as the task demands.

## Step 7: prove it

```bash
sudo -l -U devuser
bash lab.sh verify
```

Expected: the listing shows only the kubelet restart command and no
line ending in ALL; verify all green proves the effective sshd config
is hardened, sshd survived the restart, the sudo surface is one
command, and devuser still has a working shell.

## What to remember for the exam

- Only `sshd -T` shows what sshd really uses; grep the config FILES
  only to find which one to edit.
- Drop-ins in /etc/ssh/sshd_config.d override the main file because
  the Include is at the TOP and sshd keeps the first value it sees.
- `sshd -t` before every restart; `visudo -cf` after every sudoers
  edit. Both exist to stop you from locking yourself out.
- Sudoers command rules need absolute paths
  (/usr/bin/systemctl, not systemctl).
- "Restrict, do not remove": read whether the task wants the account
  locked, the shell removed, or only the privileges narrowed; they are
  graded differently.
