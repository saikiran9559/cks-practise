# Scenario 06 walkthrough: find the tampered binary without running it

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

A binary's provenance is its hash, nothing else. Filenames, sizes,
timestamps and even `--version` output are attacker-controlled (and
checking `--version` EXECUTES the suspect, which is exactly what you
must not do). The vendor publishes sha256/sha512 checksums; recompute
locally, compare, and trust only a match. `sha256sum --check` does the
whole comparison loop in one command when the checksum file uses the
standard `<hash>  <filename>` format.

## Step 1: look at what you were given

```bash
ls -l /opt/binaries/
cat /opt/binaries/checksums.sha256
```

Expected: `kubeadm`, `kubectl`, `kubelet` plus `checksums.sha256`
containing three lines of hash-space-space-filename. Note the hashes
are 64 hex characters: that length says sha256, so `sha256sum` is the
tool (128 chars would mean sha512sum). Sizes in `ls` look plausible
for all three; size alone proves nothing, a one-byte append is
invisible there.

## Step 2: verify all three in one command

```bash
cd /opt/binaries
sha256sum --check checksums.sha256
```

Expected output shape:

```
kubeadm: OK
kubectl: OK
kubelet: FAILED
sha256sum: WARNING: 1 computed checksum did NOT match
```

(The FAILED name varies per setup run; it is chosen randomly.) The
`--check` mode reads each listed file, recomputes its hash and
compares; the relative filenames in the list are why the `cd`
matters, running it from elsewhere reports "No such file".

## Step 3: record the answer exactly as dictated

```bash
sha256sum --check checksums.sha256 2>/dev/null | awk -F: '/FAILED/{print $1}'
printf '%s' "kubelet" > /root/tampered.txt    # use YOUR failed name
```

The awk line extracts the bare filename from the FAILED line, which
is handy when scripting; writing it by hand is equally fine. The task
dictated "just the name, no path": graders (and this verifier) match
the content exactly after trimming whitespace, so `printf '%s'` avoids
surprises. Do NOT "fix" the binary, delete it, or re-download: the
task said identify, and the verifier checks the evidence is intact.

## Step 4: grade it

```bash
bash lab.sh verify
```

All green proves: the answer file names the one true mismatch and the
staged files were left untouched (the verifier re-runs the checksum
comparison itself and compares against setup's record).

## What to remember for the exam

- `sha256sum --check <file>` (or sha512sum, judged by hash length) is
  the entire verification workflow; run it in the directory the
  checksum file's names are relative to.
- Two spaces between hash and filename is the standard format, worth
  knowing when writing a checksum line by hand:
  `echo "<hash>  kubectl" | sha256sum --check`.
- Never execute a suspect binary; hashes are the only honest witness.
- Answer files are graded byte-exactly: write what was dictated, name
  only, no extra path or decoration.
