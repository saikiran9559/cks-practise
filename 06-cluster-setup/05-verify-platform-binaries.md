# Verify platform binaries before deploying

When it shows up: "verify the kubelet binary on node X matches the
official release", "check whether this downloaded kubectl is
genuine". Pure checksum work; the trick is knowing where official
hashes live.

## Where the official checksums are

Per binary (sha256):
`https://dl.k8s.io/release/v1.33.0/bin/linux/amd64/kubectl.sha256`
(same pattern for kubeadm, kubelet). Release TARBALLS on the GitHub
releases page ship .sha512 files. The exam usually just hands you a
hash or a URL; match the tool (sha256sum vs sha512sum) to the hash
LENGTH if unsure (64 hex chars = sha256, 128 = sha512).

## The three command shapes

```bash
# 1. compare two hashes by eye (error-prone, fine for one file)
sha256sum kubectl
curl -sL https://dl.k8s.io/release/v1.33.0/bin/linux/amd64/kubectl.sha256; echo

# 2. let the tool compare (exit 0 / "OK" = match)
echo "$(curl -sL https://dl.k8s.io/release/v1.33.0/bin/linux/amd64/kubectl.sha256)  kubectl" \
  | sha256sum --check

# 3. compare a RUNNING node binary against the official one
sha256sum /usr/bin/kubelet
# vs the hash for the version the node claims:
kubelet --version        # or: kubectl get node <n> -o jsonpath='{.status.nodeInfo.kubeletVersion}'
```

Mind the two spaces in `"<hash>  <file>"` for `--check`.

## The classic scenario

Several binaries in a folder, "find the one that was tampered with":
hash each, fetch official hashes for the stated version, the mismatch
is the answer; record the filename at the dictated path, do NOT run
the binary.

```bash
for f in /opt/binaries/*; do echo "$(sha256sum $f)"; done
```

## Traps

- Version must match EXACTLY (v1.33.0 vs v1.33.1 hashes differ);
  take the version string from the task or from `--version`.
- A tampered binary can still print the right `--version`; only the
  hash is trustworthy.
- Compare against dl.k8s.io/the provided hash file, never against a
  hash you computed from another local copy.
