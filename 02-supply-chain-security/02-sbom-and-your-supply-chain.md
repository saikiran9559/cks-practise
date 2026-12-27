# Understand your supply chain: SBOMs, CI/CD, artifact repos

When it shows up: "generate an SBOM for image X in SPDX format",
"which packages/licenses are in this image", "scan this SBOM". Docs:
the `bom` tool is at kubernetes-sigs/bom (sigs.k8s.io/bom); trivy docs
(allowed in exam) cover `trivy sbom` and `trivy image --format`.

An SBOM (software bill of materials) lists every component inside an
artifact, so you can answer "are we running the vulnerable version of
liblzma anywhere" without re-scanning the world. Two formats matter:
SPDX and CycloneDX.

## bom (the Kubernetes SIG tool the exam uses)

```bash
# generate an SPDX SBOM for an image
bom generate --image registry.k8s.io/kube-apiserver:v1.33.0 \
  -o /tmp/apiserver.spdx

# inspect / query a generated SBOM
bom document outline /tmp/apiserver.spdx
```

## trivy for SBOMs

```bash
# generate
trivy image --format spdx-json -o /tmp/nginx.sbom.json nginx:1.27
trivy image --format cyclonedx -o /tmp/nginx.cdx.json nginx:1.27

# scan an existing SBOM for vulnerabilities
trivy sbom /tmp/nginx.sbom.json
```

## The supply chain picture (for context questions)

source -> build (CI) -> artifact repo/registry -> deploy (CD) -> run.
Each hop is attackable: poisoned dependency, compromised CI runner,
tag repointed in the registry, admission of unscanned images. The
controls, in order: pin dependencies, generate SBOM at build, sign
the artifact, push to a private registry, verify signature + scan at
admission, allow only that registry in the cluster (see
[03-secure-supply-chain.md](03-secure-supply-chain.md)).

## Traps

- The task dictates the FORMAT (spdx vs spdx-json vs cyclonedx) and
  the output PATH; grading is on those exact values.
- `bom generate` pulls the image; on an airgapped node use the
  already-pulled image or the provided registry.
- Digests pin content, tags do not: `image@sha256:...` in a manifest
  is the only reference an attacker cannot repoint.
