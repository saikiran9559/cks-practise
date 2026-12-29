# Scenario 05: Run pods under a custom seccomp profile

**Domain:** system-hardening | **Difficulty:** Medium | **Time:** ~8 min

Runs on the controlplane node of a KillerCoda `kubernetes-kubeadm-1node`
playground (root shell). On a multi-node cluster the profile file would
have to exist on every node the pod can schedule to.

## Setup

```bash
bash lab.sh setup
```

Wait for: `✅ Environment ready (profile staged in /opt/course/05-05). Start your timer!`

## Task

A custom seccomp profile has been prepared at
`/opt/course/05-05/custom.json`. It whitelists the syscalls a minimal
container needs and returns an error for everything else.

1. Install the profile where the kubelet expects local seccomp
   profiles, as `profiles/custom.json` under the kubelet's seccomp
   root (`/var/lib/kubelet/seccomp/`).
2. Create pod `seccomp-pod` in namespace `seccomp`, image
   `busybox:1.36`, command `sleep 1d`, with a POD-level securityContext
   using seccompProfile type `Localhost` pointing at the installed
   profile.
3. Create pod `default-pod` in the same namespace, image
   `busybox:1.36`, command `sleep 1d`, with a POD-level securityContext
   using seccompProfile type `RuntimeDefault`.

Both pods must reach Running. Do not modify the profile's rules.

## Acceptance criteria

- [ ] `/var/lib/kubelet/seccomp/profiles/custom.json` exists and is valid JSON
- [ ] `seccomp-pod` uses type Localhost with localhostProfile `profiles/custom.json`
- [ ] `seccomp-pod` is Running
- [ ] `default-pod` uses type RuntimeDefault
- [ ] `default-pod` is Running

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/tutorials/security/seccomp/
  (Ctrl+F "localhostProfile") for the directory layout and pod YAML
- Same page (Ctrl+F "RuntimeDefault") for the default-profile pod

## Hints

<details><summary>Hint 1: where to look</summary>
Docs: kubernetes.io, search "seccomp" (Restrict a Container's Syscalls
with seccomp); the tutorial shows the exact directory layout and pod
YAML. The kubelet seccomp root is /var/lib/kubelet/seccomp.
</details>

<details><summary>Hint 2: the mechanism</summary>
`localhostProfile` is a path RELATIVE to the seccomp root:
`profiles/custom.json`, not an absolute path. A pod stuck in
CreateContainerError with "operation not permitted" means the profile
blocks a syscall the runtime needs; check you installed the right file.
</details>
