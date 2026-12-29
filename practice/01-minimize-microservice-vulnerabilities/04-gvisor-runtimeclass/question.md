# Scenario 04: Run an untrusted workload in a gVisor sandbox

**Domain:** minimize-microservice-vulnerabilities | **Difficulty:** Medium | **Time:** ~8 min
**Playground:** touches the controlplane node (setup installs runsc + containerd handler; needs internet)

## Setup
```bash
bash lab.sh setup
```
Wait for: `Environment ready`

## Task

The node has been prepared with the gVisor runtime (`runsc`) wired
into containerd under the handler name `runsc` (setup did this).

1. Create a RuntimeClass named `gvisor` that uses the `runsc`
   handler.
2. Create a deployment `untrusted` in namespace `sandbox`
   (1 replica, image `busybox:1.36`, command `sleep 1d`) whose pod
   runs under that RuntimeClass.
3. Prove the sandbox: save the output of `dmesg` from INSIDE the
   running pod to `/root/gvisor-dmesg.txt` on the node.

## Acceptance criteria
- [ ] RuntimeClass `gvisor` exists with handler `runsc`
- [ ] deployment `sandbox/untrusted` has 1 ready replica using runtimeClassName gvisor
- [ ] `dmesg` inside the pod mentions gVisor
- [ ] `/root/gvisor-dmesg.txt` contains that gVisor line

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/concepts/containers/runtime-class/ (Ctrl+F "handler")

## Hints
<details><summary>Hint 1: where to look</summary>
kubernetes.io docs: search "runtimeclass". Two fields matter:
`handler` (must match the containerd runtime name: runsc) and the
pod's `spec.runtimeClassName` (must match the RuntimeClass
metadata.name: gvisor). They are not interchangeable.
</details>
<details><summary>Hint 2: the mechanism</summary>
gVisor is a user-space kernel, so inside the pod `dmesg` prints
gVisor's own boot lines instead of the host kernel's:
`kubectl -n sandbox exec deploy/untrusted -- dmesg`. Redirect that to
the dictated file.
</details>
