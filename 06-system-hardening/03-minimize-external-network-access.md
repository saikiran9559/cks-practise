# Minimize external access to the node network

When it shows up: "only ports 22, 6443, 10250 may be reachable on
this node", "block external access to service port X with a host
firewall". Tool on exam nodes: ufw (iptables frontend); raw iptables
only if the task says so.

## Audit first: what is actually listening

```bash
ss -tlnp                 # tcp listeners + process
ss -ulnp                 # udp
```

Loopback-only listeners (127.0.0.1:x) are fine; 0.0.0.0/:: listeners
are the exposure. Stop the service behind an unneeded port (see
[01-minimize-host-os-footprint.md](01-minimize-host-os-footprint.md))
BEFORE reaching for the firewall; a dead service beats a filtered one.

## ufw (write from memory)

```bash
ufw status verbose            # is it even on; current rules
ufw default deny incoming     # the hardening baseline
ufw default allow outgoing
ufw allow 22/tcp              # NEVER forget before enable, it is your ssh
ufw allow 6443/tcp            # apiserver (control plane node)
ufw allow 10250/tcp           # kubelet (apiserver -> kubelet)
ufw allow from 10.0.0.0/24 to any port 9100 proto tcp   # source-scoped allow
ufw deny 8080/tcp             # explicit deny when dictated
ufw enable
ufw status numbered           # verify; delete by number: ufw delete 3
```

Order of operations that keeps you logged in: write all allow rules
FIRST (including 22), set defaults, THEN `ufw enable`.

## Ports a kubeadm node legitimately needs

Control plane: 6443 (apiserver), 2379-2380 (etcd, localhost/peers),
10250 (kubelet), 10257/10259 (controller-manager/scheduler, loopback).
Worker: 10250, NodePort range 30000-32767 (only if NodePorts used),
CNI ports (cilium/calico specific). Anything else listed in `ss` is a
candidate finding.

## Traps

- ufw on a Kubernetes node does not usually affect pod-to-pod traffic
  (CNI bypasses INPUT for forwarded traffic); it protects the HOST's
  listeners. Pod traffic rules = NetworkPolicy, not ufw.
- "Make port X unreachable from outside" grades as: rule present AND
  the service still running locally works (curl from the node ok,
  from elsewhere refused/filtered).
- iptables if demanded:
  `iptables -A INPUT -p tcp --dport 8080 -j DROP` and
  `iptables -L -n --line-numbers` to verify.
