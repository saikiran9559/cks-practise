# Scenario 04 walkthrough: sandbox a workload with gVisor

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

Normal containers share the host KERNEL; a kernel exploit in any
container owns the node. gVisor inserts a user-space kernel (`runsc`)
between the app and the real kernel. Kubernetes reaches it through a
chain of three names that must line up, and mixing them up is the
entire difficulty of the task: containerd defines a runtime HANDLER
(here `runsc`), the RuntimeClass's `handler:` field must equal that
string, and the pod's `runtimeClassName:` must equal the
RuntimeClass's `metadata.name` (here `gvisor`). Pod -> RuntimeClass
-> handler -> binary.

## Step 1: confirm what the node provides

```bash
runsc --version
grep -A1 'runtimes.runsc' /etc/containerd/config.toml
```

Expected: a runsc version line, and a containerd section
`[plugins."io.containerd.grpc.v1.cri".containerd.runtimes.runsc]`
with `runtime_type = "io.containerd.runsc.v1"`. Setup planted this;
in the real exam this step tells you the handler NAME to put in the
RuntimeClass, so always look before writing YAML.

## Step 2: create the RuntimeClass

```bash
kubectl apply -f - <<'EOF'
apiVersion: node.k8s.io/v1
kind: RuntimeClass
metadata:
  name: gvisor
handler: runsc
EOF
```

Docs search term: "runtimeclass" on kubernetes.io; the example is
copy-paste ready. Two facts worth noticing: RuntimeClass is
cluster-scoped (no namespace), and `handler:` sits at the TOP level,
not under spec. `metadata.name` is what pods will reference;
`handler` is the containerd string from step 1. Swapping them
produces a RuntimeClass that applies cleanly and a pod that dies at
container creation.

## Step 3: run the deployment under the sandbox

```bash
kubectl apply -f - <<'EOF'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: untrusted
  namespace: sandbox
spec:
  replicas: 1
  selector:
    matchLabels: {app: untrusted}
  template:
    metadata:
      labels: {app: untrusted}
    spec:
      runtimeClassName: gvisor
      containers:
      - name: app
        image: busybox:1.36
        command: ["sleep", "1d"]
EOF
kubectl -n sandbox rollout status deploy/untrusted --timeout=120s
```

`runtimeClassName` goes in the POD TEMPLATE spec. If the pod sticks
in ContainerCreating with an event like "failed to get runtime
handler", the handler name is typo'd or runsc is missing on the node
the pod landed on; on multi-node clusters that is the cue for a
nodeSelector.

## Step 4: prove the pod is actually sandboxed

```bash
kubectl -n sandbox exec deploy/untrusted -- dmesg > /root/gvisor-dmesg.txt
grep -i gvisor /root/gvisor-dmesg.txt
```

Expected: lines like `Starting gVisor...` followed by gVisor's fake
boot messages. Why dmesg works as proof: inside gVisor the pod talks
to gVisor's own kernel, so the kernel ring buffer is gVisor's, not
the host's. A non-sandboxed pod would print the host kernel's dmesg
(or permission-fail). `uname -r` inside the pod is the backup proof;
it reports gVisor's version string, not the node kernel.

## Step 5: prove it to the grader

```bash
bash lab.sh verify
```

All green proves handler wiring, the template field, a ready
replica, gVisor visible in dmesg from INSIDE the pod, and the proof
file at the dictated path.

## What to remember for the exam

- The name chain: pod.runtimeClassName -> RuntimeClass.metadata.name;
  RuntimeClass.handler -> containerd runtime name. Read the handler
  from /etc/containerd/config.toml, never guess it.
- RuntimeClass is cluster-scoped and `handler:` is top-level.
- Sandbox proof commands: `dmesg` (mentions gVisor) and `uname -r`
  inside the pod.
- Pod stuck ContainerCreating with "failed to get runtime handler" =
  handler typo or runtime not installed on that node.
- gVisor exists because containers share the host kernel; that
  one-liner answers the "why sandbox" part of any question.
