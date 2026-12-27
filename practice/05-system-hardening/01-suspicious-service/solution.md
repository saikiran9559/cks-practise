# Scenario 01 walkthrough: unknown listener on tcp/61337

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

A listening port is the symptom; the systemd unit is the disease. The
chain you always walk is port -> pid -> unit -> ExecStart binary, and
only then do you start removing things. Killing the pid alone is never
a complete answer: `Restart=always` respawns it, and the unit starts
again on boot. "Gone for good" on a systemd host means stopped (now),
disabled (not on boot), masked (not startable even by hand), and the
binary deleted. One more exam habit this scenario drills: record the
answer file BEFORE destroying the evidence it describes.

## Step 1: identify the process behind the port

```bash
ss -ltnp 'sport = :61337'
```

Expected: one LISTEN line on `127.0.0.1:61337` with
`users:(("python3",pid=NNN,...))`. Note the process NAME is python3,
not anything miner-like; process names prove nothing. The pid is the
only trustworthy lead, so the next command maps pid to unit.

## Step 2: map the pid to its systemd unit

```bash
systemctl status NNN
```

`systemctl status` with a PID resolves which unit owns that process.
Expected: the header names `kdevtmpfsi.service`. That is the unit to
remove, and the string the answer file needs.

## Step 3: record the answer before touching anything

```bash
mkdir -p /opt/course/05-01
echo "kdevtmpfsi.service" > /opt/course/05-01/unit.txt
```

Graders read the file, not your shell history. Write it now: after the
unit and binary are deleted, re-deriving the exact name means digging
through journal logs under time pressure.

## Step 4: find the executable from the unit definition

```bash
systemctl cat kdevtmpfsi.service
```

Expected: the `ExecStart=` line points at `/usr/local/bin/kdevtmpfsi`.
Read this BEFORE stopping or masking; `systemctl cat` on a masked unit
shows `/dev/null` and the path is gone.

## Step 5: stop, disable, mask

```bash
systemctl stop kdevtmpfsi.service
systemctl disable kdevtmpfsi.service
systemctl mask kdevtmpfsi.service
```

Three different guarantees: stop ends it now, disable removes the boot
symlink, mask links the unit name to /dev/null so even
`systemctl start` fails. Trap at this exact step: mask creates its
symlink IN /etc/systemd/system, so if the real unit file lives there
(instead of /usr/lib/systemd/system, as here), mask errors with "file
exists" and you must delete the unit file first.

## Step 6: remove the binary and prove it

```bash
rm -f /usr/local/bin/kdevtmpfsi
ss -ltn 'sport = :61337'
bash lab.sh verify
```

Expected: ss prints nothing (no listener), and verify is all green:
port silent, unit inactive and masked, binary gone, unit.txt exact.
All green proves the service cannot return by respawn, by boot, or by
hand.

## What to remember for the exam

- The investigation chain is always port -> pid (`ss -ltnp`) -> unit
  (`systemctl status <pid>`) -> binary (`ExecStart` via
  `systemctl cat`).
- `kill` is not an answer on systemd hosts; `Restart=always` undoes it
  in seconds. Stop + disable + mask is the full set.
- Mask fails on unit files living directly in /etc/systemd/system;
  delete the file first, then mask.
- Write dictated answer files BEFORE deleting what they describe.
- Process names in ss output are cosmetic; trust pids, not names.
