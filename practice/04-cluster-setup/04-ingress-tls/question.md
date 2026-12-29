# Scenario 04: Serve the web app over HTTPS through the ingress

**Domain:** cluster-setup | **Difficulty:** Medium | **Time:** ~15 min
(setup itself needs 2-3 min to install ingress-nginx)

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready`

## Task

Namespace `web` runs a deployment `web` behind service `web-svc` on
port 80. An ingress-nginx controller is installed. A certificate and
key for the host `secure.example.com` are on the controlplane node:

- certificate: `/root/tls/secure.crt`
- key: `/root/tls/secure.key`

1. Create a TLS secret named exactly `web-tls` in namespace `web`
   from that certificate and key.
2. Create an Ingress named exactly `web-ing` in namespace `web`:
   - ingressClassName: `nginx`
   - routes host `secure.example.com`, path `/` (Prefix) to
     `web-svc` port 80
   - terminates TLS for `secure.example.com` using secret `web-tls`

Do not modify the deployment, the service, or anything in the
`ingress-nginx` namespace.

## Acceptance criteria

- [ ] secret `web-tls` exists in `web` with type `kubernetes.io/tls`
- [ ] ingress `web-ing` routes secure.example.com -> web-svc:80 with
      ingressClassName nginx
- [ ] an HTTPS request for secure.example.com through the controller
      returns the app (HTTP 200)
- [ ] the certificate SERVED is the provided one (subject contains
      secure.example.com), not the controller's fake default cert

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/concepts/services-networking/ingress/#tls (Ctrl+F "tls" for the tls block next to rules)
- https://kubernetes.io/docs/concepts/configuration/secret/ (Ctrl+F "kubernetes.io/tls" for the required secret type)

## Hints

<details><summary>Hint 1: where to look</summary>
"kubectl create secret tls" handles step 1 in one line. For step 2,
search "ingress tls" on kubernetes.io; the example shows exactly
where the tls block sits relative to rules.
</details>

<details><summary>Hint 2: the mechanism</summary>
If curl -k shows "Kubernetes Ingress Controller Fake Certificate",
the controller could not use your secret: the tls.hosts entry must
equal the rule's host exactly, and the secret must live in the SAME
namespace as the Ingress.
</details>
