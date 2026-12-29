# Scenario 06: One of these binaries was tampered with

**Domain:** cluster-setup | **Difficulty:** Easy | **Time:** ~8 min

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready`

## Task

The directory `/opt/binaries/` on the controlplane node contains
three Kubernetes binaries staged for a node rollout:

- `kubeadm`
- `kubectl`
- `kubelet`

The vendor's checksum list is at `/opt/binaries/checksums.sha256`
(sha256, standard `sha256sum` format). Exactly one binary does not
match its published checksum.

1. Verify all three binaries against the checksum list.
2. Write the FILENAME of the tampered binary (just the name, e.g.
   `kubectl`, no path, no newline padding) into `/root/tampered.txt`.

Do not execute any of the staged binaries and do not modify the files
in `/opt/binaries/`.

## Acceptance criteria

- [ ] `/root/tampered.txt` contains exactly the name of the one
      binary whose sha256 does not match
- [ ] the staged binaries themselves are unmodified

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/ (Ctrl+F "checksum" for the sha256sum --check pattern and dl.k8s.io hash URLs)

## Hints

<details><summary>Hint 1: where to look</summary>
`sha256sum --check checksums.sha256` run INSIDE /opt/binaries checks
every listed file in one go and prints OK or FAILED per line.
</details>

<details><summary>Hint 2: the mechanism</summary>
The checksums file format is "&lt;hash&gt;  &lt;filename&gt;" (two
spaces). The FAILED line names the tampered file; echo that name into
/root/tampered.txt. echo -n avoids a trailing newline, though the
grader trims whitespace.
</details>
