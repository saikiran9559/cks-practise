# Supply Chain Security (20%)

One file per topic in this folder; the checklist below links to each
topic's notes.

## Checklist

- [ ] Minimize base image footprint (distroless, multi-stage builds,
  pinned tags, non-root users in Dockerfiles):
  [01-minimize-base-image-footprint.md](01-minimize-base-image-footprint.md)
- [ ] Understand your supply chain (SBOM generation with bom/trivy,
  CI/CD, artifact repositories):
  [02-sbom-and-your-supply-chain.md](02-sbom-and-your-supply-chain.md)
- [ ] Secure your supply chain (permitted registries via admission
  control, sign and validate artifacts, ImagePolicyWebhook):
  [03-secure-supply-chain.md](03-secure-supply-chain.md)
- [ ] Perform static analysis of user workloads and container images
  (Kubesec, KubeLinter, Trivy for image scanning):
  [04-static-analysis-and-image-scanning.md](04-static-analysis-and-image-scanning.md)
