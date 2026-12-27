# Scenario 04 walkthrough: TLS through the ingress, and proving which cert is served

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

Ingress TLS is a three-piece chain: a secret of type
`kubernetes.io/tls` holding cert+key, a `tls:` block in the Ingress
naming that secret and the host, and a `rules:` entry for the SAME
host pointing at the service. The controller matches the TLS
handshake's SNI name against `tls.hosts`; any mismatch (typo, missing
entry, secret in the wrong namespace) and it silently falls back to
its self-signed "Kubernetes Ingress Controller Fake Certificate".
That fake cert is the diagnostic symptom to know: it means YOUR
wiring is wrong, not the controller.

## Step 1: create the TLS secret from the provided files

```bash
kubectl -n web create secret tls web-tls \
  --cert=/root/tls/secure.crt --key=/root/tls/secure.key
kubectl -n web get secret web-tls
```

Expected: `TYPE kubernetes.io/tls, DATA 2`. The `create secret tls`
subcommand guarantees the type; building the same thing with
`create secret generic` would store the bytes but fail the type check
and, with some controllers, be ignored. The secret must live in the
INGRESS's namespace (`web`), not where the controller runs.

## Step 2: write the Ingress with the tls block

```bash
kubectl apply -f - <<'EOF'
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: web-ing
  namespace: web
spec:
  ingressClassName: nginx
  tls:
  - hosts:
    - secure.example.com
    secretName: web-tls
  rules:
  - host: secure.example.com
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: web-svc
            port:
              number: 80
EOF
```

The skeleton is on kubernetes.io, search "ingress tls"; the docs
example shows `tls:` sitting NEXT TO `rules:`, not inside it. The
trap that bites here: `tls.hosts[0]` must equal `rules[0].host`
EXACTLY (`secure.example.com` both times). `ingressClassName: nginx`
is required on clusters with no default class; find valid values with
`kubectl get ingressclass`.

## Step 3: find the controller's HTTPS entry point

```bash
kubectl -n ingress-nginx get svc ingress-nginx-controller
```

Expected: a NodePort service; note the port mapped from 443 (call it
NP). On a baremetal/playground install there is no LoadBalancer IP,
so the NodePort on 127.0.0.1 is how you reach the controller.

## Step 4: request the host and inspect the served certificate

```bash
curl -k --resolve secure.example.com:NP:127.0.0.1 https://secure.example.com:NP/
echo | openssl s_client -connect 127.0.0.1:NP -servername secure.example.com 2>/dev/null \
  | openssl x509 -noout -subject
```

Expected: the nginx welcome page (HTTP 200), and
`subject=CN = secure.example.com`. The `--resolve` flag fakes DNS so
curl sends the right Host/SNI; `-servername` does the same for
openssl. If the subject says "Kubernetes Ingress Controller Fake
Certificate", go back to step 2: host mismatch between tls block and
rule, or wrong secret name/namespace. Give the controller a few
seconds after applying the Ingress; it reloads config asynchronously.

## Step 5: grade it

```bash
bash lab.sh verify
```

All green proves: secret type correct, every dictated Ingress field
exact (class, host, backend service and port, tls secret and host),
a live HTTPS 200 through the controller, and the served cert is the
provided one, not the fake.

## What to remember for the exam

- `kubectl create secret tls <name> --cert --key` is the only secret
  command you need; it sets the required type for free.
- tls.hosts must mirror rules.host exactly; the fake-certificate
  subject in openssl output is the mismatch alarm.
- Secret and Ingress share a namespace; the controller's namespace is
  irrelevant to your objects.
- `curl -k --resolve host:port:ip` plus
  `openssl s_client -servername` are the two verification tools; the
  exam expects you to PROVE the right cert is served, not just that
  something answers.
