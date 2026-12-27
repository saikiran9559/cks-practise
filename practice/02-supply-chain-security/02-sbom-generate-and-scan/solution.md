# Scenario 02 walkthrough: SBOMs in two formats, then scan one

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

An SBOM is the ingredient list of an image: every package and
library inside it, in a standard format (SPDX or CycloneDX) that
other tools can read later. The workflow has two distinct moves that
this scenario forces you to keep apart: GENERATING an SBOM from an
image (`trivy image --format <sbom-format>`) and SCANNING an existing
SBOM file for vulnerabilities (`trivy sbom <file>`). The second one
is the whole point of having SBOMs: you can re-check yesterday's
inventory against today's CVE feed without touching the image. Using
`trivy image` for step 3 would rescan the registry image instead,
and the verifier catches that because trivy records what it scanned
(`ArtifactName`) in its JSON output.

## Step 1: find the exact format names

```bash
trivy image --help | grep -A3 'format'
```

Expected: the format list `table, json, ..., cyclonedx, spdx,
spdx-json, ...`. The task says "SPDX JSON" and "CycloneDX", which map
to the literal strings `spdx-json` and `cyclonedx`. Format names are
exact; `spdx` alone would produce tag-value text, not JSON, and fail
the JSON parse check.

## Step 2: generate the SPDX JSON SBOM

```bash
trivy image --format spdx-json -o /opt/candidate/sbom/sbom1.spdx.json nginx:1.27-alpine
head -c 300 /opt/candidate/sbom/sbom1.spdx.json
```

Expected: JSON starting with `"spdxVersion": "SPDX-2.x"`. The `-o`
flag writes to the dictated path; both the path and the format are
graded exactly, so copy them from the task, never retype from memory.

## Step 3: generate the CycloneDX SBOM

```bash
trivy image --format cyclonedx -o /opt/candidate/sbom/sbom2.cdx.json busybox:1.36
head -c 300 /opt/candidate/sbom/sbom2.cdx.json
```

Expected: JSON containing `"bomFormat": "CycloneDX"`. Same command
shape, different format string and image; the verifier reads
`bomFormat` and the component name, so the right image matters, not
just a valid file.

## Step 4: scan the SBOM file, not the image

```bash
trivy sbom --severity HIGH,CRITICAL --format json \
  -o /opt/candidate/sbom/scan-result.json /opt/candidate/sbom/sbom1.spdx.json
```

The subcommand switches from `image` to `sbom` and the argument is
the FILE path from step 2. Severities are comma-joined with no
spaces (`HIGH,CRITICAL`). `--format json` matters too: the default
table output would not parse as JSON. In the result,
`ArtifactName` is the sbom file path, which is how grading tells an
SBOM scan from an image rescan.

## Step 5: prove it

```bash
ls -la /opt/candidate/sbom/
bash lab.sh verify
```

Expected: three files present, verify all green: sbom1 declares an
spdxVersion, sbom2 declares CycloneDX, and scan-result shows the
SBOM file as its scan input with a `Results` array.

## What to remember for the exam

- Generate: `trivy image --format spdx-json|cyclonedx -o <path> <image>`.
  Scan an SBOM: `trivy sbom [--severity ...] [--format json] -o <path> <sbom-file>`.
- Format strings are literal: `spdx-json` is not `spdx`, and
  severities are `HIGH,CRITICAL` with no space.
- Output paths and formats are graded exactly; copy-paste them from
  the question.
- The `bom` tool (kubernetes-sigs) is the other sanctioned SBOM
  generator: `bom generate --image <img> -o <path>`; know it exists
  in case the task names it.
