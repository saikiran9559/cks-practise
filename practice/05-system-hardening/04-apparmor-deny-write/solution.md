# Scenario 04 walkthrough: confine a deployment with an AppArmor profile

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

AppArmor has two independent halves that must BOTH be in place: the
profile loaded into the NODE's kernel (apparmor_parser; per node, not
per cluster), and the pod referencing that profile by NAME via its
securityContext. Miss the first half and the pod gets stuck at
creation with "apparmor profile not found"; miss the second and the
pod runs unconfined. The name pods reference comes from the `profile`
line INSIDE the file, never from the filename. Since v1.30 the
reference is a first-class field (`securityContext.appArmorProfile`);
the old `container.apparmor.security.beta.kubernetes.io/<ctr>`
annotation is the deprecated spelling of the same thing.

## Step 1: read the profile and extract its name

```bash
cat /etc/apparmor.d/k8s-deny-write
```

Expected: `profile k8s-deny-write flags=(attach_disconnected) { ... }`
with `file,` (allow all file access) followed by `deny /** w,` (deny
every write). The string after `profile` is what the pod will
reference: `k8s-deny-write`. Docs for the Kubernetes side:
kubernetes.io, search "apparmor".

## Step 2: load the profile into the kernel

```bash
apparmor_parser -q /etc/apparmor.d/k8s-deny-write
aa-status | grep k8s-deny-write
```

Expected: aa-status now lists `k8s-deny-write` under profiles in
ENFORCE mode (enforce is the default on load; complain mode would log
instead of block). Until this step succeeds there is no point touching
the deployment; a reference to an unloaded profile just wedges the new
pod. On multi-node clusters this load must happen on EVERY node the
pod can schedule to; this playground has one node.

## Step 3: attach the profile to the deployment's pod template

```bash
kubectl -n secured patch deployment deny-write -p '{
  "spec": {"template": {"spec": {"containers": [{
    "name": "app",
    "securityContext": {"appArmorProfile": {
      "type": "Localhost",
      "localhostProfile": "k8s-deny-write"
    }}
  }]}}}}'
```

The securityContext goes in the POD TEMPLATE
(`spec.template.spec.containers`), not the deployment's top level; the
strategic merge patch targets the container by its `name: app` key.
`type: Localhost` means "a profile loaded on the node", and
`localhostProfile` carries the profile NAME from step 1. `kubectl edit
deployment deny-write -n secured` reaches the same end state if you
prefer the editor.

## Step 4: wait for the rollout

```bash
kubectl -n secured rollout status deployment/deny-write --timeout=120s
```

Changing the template creates a new ReplicaSet and replaces the pod;
the old unconfined pod keeps running until the new one is Ready. If
the rollout hangs, `kubectl -n secured describe pod -l app=deny-write`
shows the reason; "apparmor profile not found" here means step 2 was
skipped or the name is typoed.

## Step 5: prove the confinement works both ways

```bash
kubectl -n secured exec deploy/deny-write -- sh -c 'echo x > /tmp/probe'
kubectl -n secured exec deploy/deny-write -- cat /etc/hostname
```

Expected: the write fails with `Permission denied` (the kernel, not
Kubernetes, rejects it), and the read succeeds. Checking BOTH matters:
a pod that cannot read either is broken, not confined; the profile
says deny writes only.

## Step 6: prove it to the grader

```bash
bash lab.sh verify
```

All green proves the full chain: profile in the kernel in enforce
mode, deployment rolled out referencing it, writes blocked, reads
alive.

## What to remember for the exam

- Two halves, always: apparmor_parser on the node, securityContext in
  the pod template. Each alone does nothing useful.
- The profile NAME lives on the `profile` line inside the file; the
  filename is irrelevant to Kubernetes.
- `aa-status | grep <name>` is the fast "is it loaded" check;
  /sys/kernel/security/apparmor/profiles is the raw list.
- Pod stuck ContainerCreating or Blocked with "profile not found":
  load the profile on the node the pod scheduled to, then let it
  retry.
- v1.30+ field: `securityContext.appArmorProfile: {type: Localhost,
  localhostProfile: <name>}`; recognize the legacy annotation in old
  YAML but write the field.
