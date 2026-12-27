# Isolation techniques: RuntimeClass, gVisor, Kata, multi-tenancy

When it shows up: "run this pod in a sandbox", "create a RuntimeClass
for runsc and use it", "prove the pod runs under gVisor". Docs:
search "runtimeclass" on kubernetes.io
(`/docs/concepts/containers/runtime-class/`).

## Why sandboxes

Normal containers share the host KERNEL; a kernel exploit in one
container owns the node. Sandboxes put a boundary in between:

- gVisor (`runsc`): a user-space kernel intercepts syscalls; the app
  talks to gVisor, gVisor talks (minimally) to the real kernel.
- Kata Containers: each pod inside a lightweight VM with its own
  kernel. Stronger isolation, more overhead.

Both plug into containerd as a RUNTIME HANDLER; the handler must be
configured on the node (in `/etc/containerd/config.toml`,
`plugins."io.containerd.grpc.v1.cri".containerd.runtimes.runsc`) for
the RuntimeClass to work. On the exam the handler is usually already
installed; your job is the RuntimeClass and the pod.

## RuntimeClass + pod (write from memory)

```yaml
apiVersion: node.k8s.io/v1
kind: RuntimeClass
metadata:
  name: gvisor
handler: runsc            # must match the containerd handler name
---
apiVersion: v1
kind: Pod
metadata:
  name: sandboxed
spec:
  runtimeClassName: gvisor
  containers:
  - name: app
    image: nginx:1.27
```

Verify it is really sandboxed:

```bash
kubectl exec sandboxed -- dmesg | head -3
# gVisor prints "Starting gVisor..." in its fake dmesg
kubectl exec sandboxed -- uname -r   # gVisor reports its own version
```

## Traps

- `handler:` is the containerd name (`runsc`), the RuntimeClass
  `metadata.name` is what pods reference; the task dictates both, do
  not swap them.
- Pod stuck ContainerCreating with "failed to get runtime handler" =
  handler name typo or runtime not installed on that node; add a
  nodeSelector if only some nodes have runsc.
- RuntimeClass is cluster-scoped, no namespace.

## Multi-tenancy in one cluster (the checklist's other half)

Layered, one mechanism per layer:
- Namespace per tenant, with ResourceQuota and LimitRange.
- NetworkPolicy default-deny per namespace so tenants cannot reach
  each other (see
  [../06-cluster-setup/01-network-policies.md](../06-cluster-setup/01-network-policies.md)).
- RBAC scoped to the tenant namespace only.
- PSA `restricted` label on tenant namespaces.
- Sandboxed runtime (above) for untrusted workloads; taints or
  separate node pools for hard scheduling isolation.
