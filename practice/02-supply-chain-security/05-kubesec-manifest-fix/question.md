# Scenario 05: Raise this manifest's kubesec score

**Domain:** supply-chain-security | **Difficulty:** Medium | **Time:** ~12 min

Runs on the controlplane node; kubesec is installed by setup (falls
back to the hosted v2.kubesec.io API if the binary download fails).

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready`

## Task

A teammate's pod manifest at `/opt/labs/supply/insecure-pod.yaml`
(pod `hardened-app`, namespace `hardened`) fails static analysis.

1. Scan it: `kubesec scan /opt/labs/supply/insecure-pod.yaml` and
   read the findings.
2. Edit the manifest IN PLACE until:
   - there are **zero critical** findings, and
   - the kubesec **score is at least 5**.
   Keep the pod name, namespace, image, and sleep command unchanged.
3. Apply the fixed manifest; the pod must reach Running in namespace
   `hardened`.

The hardening must be real, not cosmetic: the running pod is graded
on its securityContext too.

## Acceptance criteria

- [ ] `kubesec scan` of the file reports score >= 5 and no critical
      findings
- [ ] pod `hardened-app` is Running in namespace `hardened`
- [ ] running pod is not privileged and does not share host
      namespaces
- [ ] running pod has runAsNonRoot and a read-only root filesystem

## Reference docs (allowed in the exam)

- https://kubesec.io/ (Ctrl+F "Example output")
- https://kubernetes.io/docs/tasks/configure-pod-container/security-context/ (Ctrl+F "runAsNonRoot")

## Hints

<details><summary>Hint 1: where to look</summary>
The critical entries in the scan output name the exact fields to
remove. The advise entries are the menu for RAISING the score: each
one you implement adds points.
</details>

<details><summary>Hint 2: the mechanism</summary>
Remove: `privileged: true`, `hostPID: true`. Add (inside the
container's securityContext unless noted): `runAsNonRoot: true`,
`runAsUser: 10001`, `readOnlyRootFilesystem: true`,
`allowPrivilegeEscalation: false`, `capabilities: {drop: ["ALL"]}`,
plus CPU/memory requests and limits, and a `serviceAccountName`.
busybox + sleep runs fine as a non-root user with a read-only root.
</details>
