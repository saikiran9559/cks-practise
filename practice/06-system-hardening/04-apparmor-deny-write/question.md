# Scenario 04: Confine a deployment with an AppArmor profile

**Domain:** system-hardening | **Difficulty:** Medium | **Time:** ~10 min

Runs on the controlplane node of a KillerCoda `kubernetes-kubeadm-1node`
playground (root shell). On a multi-node cluster the profile would have
to be loaded on every node the pod can schedule to.

## Setup

```bash
bash lab.sh setup
```

Wait for: `✅ Environment ready (profile staged but NOT loaded). Start your timer!`

## Task

The file `/etc/apparmor.d/k8s-deny-write` contains an AppArmor profile
named `k8s-deny-write` that allows reads but denies ALL file writes. It
is not loaded yet.

1. Load the profile into the kernel and confirm it is loaded in
   enforce mode.
2. The deployment `deny-write` in namespace `secured` (container name
   `app`) must run under this profile. Attach it using the pod
   securityContext field for AppArmor (type `Localhost`), and wait for
   the rollout to finish.
3. Prove the confinement: writing any file inside the container must
   fail, reading must still work.

Do not change the profile file's rules and do not delete the
deployment; modify it in place.

## Acceptance criteria

- [ ] Profile `k8s-deny-write` loaded in enforce mode
- [ ] Deployment `deny-write` is ready (1/1) and references the profile
- [ ] A write inside the container fails with Permission denied
- [ ] Reads inside the container still work

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/tutorials/security/apparmor/
  (Ctrl+F "Localhost") for the securityContext field and pod YAML
- https://gitlab.com/apparmor/apparmor/-/wikis/Documentation
  (Ctrl+F "deny") for profile rule syntax

## Hints

<details><summary>Hint 1: where to look</summary>
`apparmor_parser -q /etc/apparmor.d/k8s-deny-write` loads the profile;
`aa-status | grep k8s-deny-write` confirms it. Note the profile NAME
comes from the `profile` line inside the file, not the filename.
</details>

<details><summary>Hint 2: the mechanism</summary>
Since v1.30 AppArmor is a first-class field:
`securityContext.appArmorProfile: {type: Localhost, localhostProfile: k8s-deny-write}`
on the container (or pod) in the POD TEMPLATE of the deployment. Edit
or patch the deployment; the rollout replaces the pod.
</details>
