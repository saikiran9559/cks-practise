# Scenario 03: Ground every deployment shipping CRITICAL CVEs

**Domain:** supply-chain-security | **Difficulty:** Medium | **Time:** ~12 min

Runs on the controlplane node; needs internet (trivy DB + image
scans). Setup takes a minute or two: it pre-downloads the trivy DB.

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready`

## Task

Namespace `shipping` runs four deployments: `web-old`, `cache-old`,
`web-new`, `tools`. Security policy: no image with **CRITICAL**
vulnerabilities may run.

1. Scan the image of each deployment in `shipping` with trivy for
   CRITICAL vulnerabilities.
2. Scale every deployment whose image has one or more CRITICAL
   findings to **0 replicas**. Leave the clean deployments untouched.
3. Write the names of the deployments you scaled down to
   `/opt/candidate/shipping-vulnerable.txt`, one name per line, in
   alphabetical order.

Do not delete any deployment, do not change any image, and do not
touch other namespaces.

## Acceptance criteria

- [ ] every CRITICAL-affected deployment has 0 replicas
- [ ] every clean deployment still has its original replica count
- [ ] no deployment was deleted and no image was changed
- [ ] `/opt/candidate/shipping-vulnerable.txt` lists exactly the
      scaled-down names, one per line, sorted

## Reference docs (allowed in the exam)

- https://trivy.dev/latest/docs/scanner/vulnerability/ (Ctrl+F "severity")
- https://trivy.dev/latest/docs/configuration/filtering/ (Ctrl+F "exit-code")

## Hints

<details><summary>Hint 1: where to look</summary>
Get the image list first:
`kubectl -n shipping get deploy -o jsonpath=...` or
`kubectl -n shipping get deploy -o wide`. Then scan one image at a
time; `--severity CRITICAL` keeps the noise down and the exit code
quiet reading easy with `--exit-code 1`.
</details>

<details><summary>Hint 2: the mechanism</summary>
`trivy image --severity CRITICAL --exit-code 1 -q <image>` exits 1
when CRITICALs exist; that makes a clean shell loop. Scale with
`kubectl -n shipping scale deploy <name> --replicas=0`. Build the file
with `sort` to guarantee order.
</details>
