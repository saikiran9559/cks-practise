# Upgrade Kubernetes to avoid vulnerabilities

When it shows up: "upgrade the control plane / this worker to
v1.XX.Y". Same mechanics as CKA; CKS asks it because old versions
carry CVEs. Docs: search "kubeadm upgrade" on kubernetes.io
(`/docs/tasks/administer-cluster/kubeadm/kubeadm-upgrade/`); the page
has every command to copy in order.

## Version rules

- One MINOR at a time with kubeadm (1.32 -> 1.33, never -> 1.34
  directly).
- Skew: components may trail the apiserver (kubelet up to three
  minors older) but never LEAD it; upgrade order is always control
  plane first, workers after.

## Control plane node

```bash
# packages are usually apt-mark hold; the docs page shows the dance:
apt-mark unhold kubeadm && apt-get update && \
  apt-get install -y kubeadm=1.33.1-1.1 && apt-mark hold kubeadm

kubeadm upgrade plan                 # shows available target versions
kubeadm upgrade apply v1.33.1

kubectl drain controlplane --ignore-daemonsets
apt-mark unhold kubelet kubectl && \
  apt-get install -y kubelet=1.33.1-1.1 kubectl=1.33.1-1.1 && \
  apt-mark hold kubelet kubectl
systemctl daemon-reload && systemctl restart kubelet
kubectl uncordon controlplane
```

## Worker node

On the worker (ssh in): same package dance for kubeadm, then

```bash
kubeadm upgrade node                 # NOT 'apply' on workers
```

From wherever kubectl works: `kubectl drain worker1 --ignore-daemonsets`.
Back on the worker: upgrade kubelet+kubectl packages, restart
kubelet. Then `kubectl uncordon worker1`.

Verify: `kubectl get nodes` shows the new version on each node
(VERSION column = kubelet version).

## Traps

- `kubeadm upgrade apply` only on the FIRST control plane node;
  additional control planes and all workers use `kubeadm upgrade node`.
- Drain BEFORE touching kubelet packages, uncordon after; graders
  check the node is schedulable again.
- The apt package version string needs the full suffix
  (`1.33.1-1.1`); tab-complete it.
- If apt cannot see the new minor, the k8s apt repo in
  `/etc/apt/sources.list.d/kubernetes.list` is pinned per-minor
  (`.../core:/stable:/v1.33/...`); bump it, apt-get update, retry.
