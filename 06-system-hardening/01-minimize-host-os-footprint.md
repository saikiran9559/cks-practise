# Minimize host OS footprint

When it shows up: "a suspicious process is running on node X, stop it
and prevent it from starting again", "remove/disable the unneeded
service", "find the process listening on port N". Pure Linux, done
over ssh to the node.

## Services

```bash
systemctl list-units --type=service --state=running
systemctl status nginx            # what is it, who started it, the unit file path
systemctl stop nginx
systemctl disable nginx           # no start on boot
systemctl mask nginx              # cannot be started at all (strongest)
```

"Disable AND stop" means both commands (`disable --now` does both).

## Packages

```bash
apt list --installed | grep -i <name>
apt show <pkg>                    # confirm what it is before removing
apt-get remove -y <pkg>           # or purge to drop config too
```

Remove exactly the package named in the task; on exam nodes removing
the wrong thing (containerd, kubelet deps) ends the cluster.

## Hunting processes and ports

```bash
ss -tlnp                          # listeners + owning pid/program
ss -tlnp | grep ':8080'           # who owns this port
ps aux --sort=-%cpu | head        # cpu hogs (miners)
ls -l /proc/<pid>/exe             # the ACTUAL binary behind the pid
cat /proc/<pid>/cmdline | tr '\0' ' '
lsof -p <pid>                     # files it holds open
```

Kill-and-prevent pattern: find pid -> `ls -l /proc/<pid>/exe` ->
check if a systemd unit or cron started it
(`systemctl status <pid>` names the unit) -> stop/disable the unit
(or remove the cron entry: `crontab -l`, `/etc/cron.*/`) ->
`kill <pid>` -> remove/chmod the binary if the task says so.

## Other footprint checks tasks name

```bash
find / -perm -4000 -type f 2>/dev/null     # setuid binaries
find / -perm -o+w -type f 2>/dev/null      # world-writable files
lsmod | grep <module>                      # loaded kernel modules
echo 'blacklist sctp' >> /etc/modprobe.d/blacklist.conf   # block a module
```

## Traps

- `kill` alone is not a complete answer when the task says "ensure it
  does not run again": the unit/cron that spawned it must be
  disabled/masked too.
- A process inside a CONTAINER shows up in node `ps`; check
  `cat /proc/<pid>/cgroup` before "fixing" it on the host; the fix
  then belongs in Kubernetes (delete pod / scale to 0), not systemd.
