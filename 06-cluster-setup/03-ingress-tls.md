# Ingress with TLS

When it shows up: "expose service X over HTTPS at host Y using the
provided cert/key". Docs: search "ingress tls" on kubernetes.io
(`/docs/concepts/services-networking/ingress/#tls`); copy the tls
block from there.

## The three steps

1. TLS secret from the given cert and key (type matters):

```bash
kubectl -n web create secret tls web-tls \
  --cert=/opt/tls/web.crt --key=/opt/tls/web.key
```

2. Ingress with a `tls:` block:

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: web
  namespace: web
  annotations:
    nginx.ingress.kubernetes.io/rewrite-target: /   # only if task asks
spec:
  ingressClassName: nginx
  tls:
  - hosts:
    - web.example.local
    secretName: web-tls
  rules:
  - host: web.example.local
    http:
      paths:
      - path: /
        pathType: Prefix
        backend:
          service:
            name: web-svc
            port:
              number: 80
```

Imperative starter (then edit in the tls block):

```bash
kubectl -n web create ingress web --class=nginx \
  --rule="web.example.local/*=web-svc:80,tls=web-tls" --dry-run=client -o yaml
```

3. Verify through the ingress controller:

```bash
kubectl -n ingress-nginx get svc        # find the NodePort / IP for 443
curl -k https://web.example.local:<port> --resolve web.example.local:<port>:127.0.0.1
# inspect which cert is actually served:
openssl s_client -connect 127.0.0.1:<port> -servername web.example.local </dev/null 2>/dev/null | openssl x509 -noout -subject
```

## Traps

- `hosts` in the tls block and `host` in the rule must MATCH the
  name in the cert, or the controller serves its self-signed
  "Kubernetes Ingress Controller Fake Certificate": that subject in
  openssl output = your secret/host wiring is wrong, not the
  controller.
- Secret must be type `kubernetes.io/tls` (the create command above
  guarantees it) and in the SAME namespace as the Ingress.
- `ingressClassName` is required on exam clusters; find the value
  with `kubectl get ingressclass`.
- Everything is namespaced: secret, ingress, service together.
