# Scenario 01: Enforce the restricted profile and bring the app back

**Domain:** minimize-microservice-vulnerabilities | **Difficulty:** Medium | **Time:** ~10 min

## Setup
```bash
bash lab.sh setup
```
Wait for: `Environment ready`

## Task

The `payroll` namespace runs a deployment `payslip-web` that was
written with no security hardening at all. Security has mandated the
`restricted` Pod Security Standard for this namespace.

1. Label the `payroll` namespace so that the `restricted` profile is
   ENFORCED, and also emits warnings (`warn` mode) at the same level.
2. The existing deployment violates `restricted`. Edit
   `payslip-web` so its pod complies with the restricted profile and
   reaches Running state again. Keep the image (`busybox:1.36`), the
   command, the replica count and the deployment name unchanged.
3. Run as UID `10001`.

Do NOT delete the namespace or recreate the deployment under another
name.

## Acceptance criteria
- [ ] ns `payroll` has `pod-security.kubernetes.io/enforce=restricted`
- [ ] ns `payroll` has `pod-security.kubernetes.io/warn=restricted`
- [ ] deployment `payslip-web` has 1 ready replica
- [ ] pod runs as UID 10001 with runAsNonRoot
- [ ] privileged mode is gone, allowPrivilegeEscalation is false
- [ ] all capabilities dropped, seccompProfile is RuntimeDefault

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/concepts/security/pod-security-standards/ (Ctrl+F "restricted")
- https://kubernetes.io/docs/concepts/security/pod-security-admission/ (Ctrl+F "enforce")
- https://kubernetes.io/docs/tasks/configure-pod-container/security-context/ (Ctrl+F "capabilities")

## Hints
<details><summary>Hint 1: where to look</summary>
`kubectl label ns ... pod-security.kubernetes.io/...` is all the
enforcement needs. After that, check why no new pod appears:
`kubectl -n payroll describe rs` shows the admission error listing
every violation by name.
</details>
<details><summary>Hint 2: the mechanism</summary>
Labeling does not evict the already-running pod. The violations are
fixed in the container securityContext: runAsNonRoot + runAsUser,
allowPrivilegeEscalation false, capabilities drop ALL, seccompProfile
RuntimeDefault, and the privileged flag removed. Editing the
deployment triggers a new ReplicaSet whose pod must pass admission.
</details>
