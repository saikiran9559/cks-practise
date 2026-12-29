# Scenario 02: Produce SBOMs in two formats, then scan one

**Domain:** supply-chain-security | **Difficulty:** Easy | **Time:** ~10 min

Runs on the controlplane node; needs internet (image layer pulls and
the vulnerability DB download).

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready`

## Task

Compliance needs software bills of materials for two images, plus a
vulnerability report, all under `/opt/candidate/sbom/` (the directory
exists):

1. Generate an SBOM in **SPDX JSON** format for the image
   `nginx:1.27-alpine` and save it to
   `/opt/candidate/sbom/sbom1.spdx.json`.
2. Generate an SBOM in **CycloneDX** format for the image
   `busybox:1.36` and save it to
   `/opt/candidate/sbom/sbom2.cdx.json`.
3. Scan the SPDX SBOM from step 1 for **HIGH and CRITICAL**
   vulnerabilities and save the scan output in JSON format to
   `/opt/candidate/sbom/scan-result.json`.

Use `trivy` for all three steps (it is installed). The file paths and
formats are graded exactly.

## Acceptance criteria

- [ ] `sbom1.spdx.json` exists, is valid JSON, and declares an SPDX
      version
- [ ] `sbom2.cdx.json` exists, is valid JSON, and declares
      `bomFormat: CycloneDX`
- [ ] `scan-result.json` exists, is valid JSON trivy output, and was
      produced by scanning the SBOM (not the image directly)

## Reference docs (allowed in the exam)

- https://trivy.dev/latest/docs/supply-chain/sbom/ (Ctrl+F "spdx-json")
- https://trivy.dev/latest/docs/target/sbom/ (Ctrl+F "trivy sbom")

## Hints

<details><summary>Hint 1: where to look</summary>
`trivy image --help` lists the output formats under `--format`; the
SBOM formats are listed right there. Scanning an existing SBOM is a
different subcommand: `trivy sbom --help`.
</details>

<details><summary>Hint 2: the mechanism</summary>
Format names are exact strings: `spdx-json` and `cyclonedx`. Output
goes to a file with `-o <path>`. For step 3 the input is the sbom1
FILE path, with `--severity HIGH,CRITICAL --format json -o <path>`.
</details>
