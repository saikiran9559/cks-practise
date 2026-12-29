# Kernel hardening: AppArmor and seccomp

When it shows up: "load this AppArmor profile and apply it to the
deployment", "run the pod with the RuntimeDefault seccomp profile",
"this pod crashloops under a profile, find the denial". Docs: search
"apparmor" and "seccomp" on kubernetes.io (both have task pages with
copyable YAML).

Both confine what a process can DO at the kernel line: AppArmor by
resource (files, caps, network), seccomp by SYSCALL.

## AppArmor

Profiles live ON THE NODE in `/etc/apparmor.d/` and must be loaded on
EVERY node the pod can schedule to.

```bash
aa-status                                   # loaded profiles, enforce vs complain
apparmor_parser -q /etc/apparmor.d/k8s-deny-write    # load a profile
apparmor_parser -r <file>                   # reload after editing
```

A profile file you can read (name is the `profile` line, not the
filename):

```
profile k8s-deny-write flags=(attach_disconnected) {
  file,            # allow all file access...
  deny /** w,      # ...except ANY write
}
```

Attach to a pod, modern field (v1.30+; the annotation
`container.apparmor.security.beta.kubernetes.io/<ctr>: localhost/<profile>`
is the deprecated spelling, still seen in older tasks):

```yaml
spec:
  containers:
  - name: app
    image: busybox:1.36
    command: ["sh", "-c", "sleep 1d"]
    securityContext:
      appArmorProfile:
        type: Localhost          # or RuntimeDefault / Unconfined
        localhostProfile: k8s-deny-write
```

Verify: `kubectl exec <pod> -- touch /tmp/x` -> Permission denied;
pod stuck Blocked/CreateContainerError with "profile not found" =
profile not loaded on THAT node.

## seccomp

DEFAULT when nothing is set: `Unconfined` (all syscalls allowed)
unless the kubelet runs with seccompDefault. The always-right
baseline:

```yaml
securityContext:
  seccompProfile:
    type: RuntimeDefault
```

Custom profiles are JSON files under the kubelet's seccomp root
`/var/lib/kubelet/seccomp/` (again: on the node, every schedulable
node):

```json
{
  "defaultAction": "SCMP_ACT_ERRNO",
  "architectures": ["SCMP_ARCH_X86_64"],
  "syscalls": [
    { "names": ["read","write","exit","exit_group","futex","nanosleep"],
      "action": "SCMP_ACT_ALLOW" }
  ]
}
```

```yaml
securityContext:
  seccompProfile:
    type: Localhost
    localhostProfile: profiles/audit.json   # path RELATIVE to /var/lib/kubelet/seccomp
```

Pod dies instantly / weird "operation not permitted" errors = the
profile blocks a syscall the app needs; `SCMP_ACT_LOG` as
defaultAction audits instead of blocking (denials land in
`dmesg`/`journalctl` as audit lines).

## Traps

- Both tools are per-NODE files; multi-node cluster + no nodeSelector
  = profile must exist everywhere.
- AppArmor attaches per CONTAINER (or pod-level securityContext);
  seccomp can sit at pod or container level, container wins.
- `localhostProfile` for seccomp is relative to the seccomp root; an
  absolute path fails.
- Deployment tasks: the securityContext goes in the POD TEMPLATE
  (`spec.template.spec...`), then wait for the rollout.
