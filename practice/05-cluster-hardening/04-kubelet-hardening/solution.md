# Scenario 04 walkthrough: the kubelet answers to anyone

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

The kubelet is a second, often forgotten API on every node. Port
10250 is its real API (exec into containers, read logs, list pods);
port 10255 is a legacy READ-ONLY port with no authentication at all.
The kubelet has its own authentication and authorization config,
independent of the apiserver's, in `/var/lib/kubelet/config.yaml`:
`authentication.anonymous.enabled` decides whether credential-less
requests get an identity, and `authorization.mode` decides what any
identity may do (`AlwaysAllow` means everything, `Webhook` means ask
the apiserver per request). Three planted values, three fixes, and
one operational rule: the config file is only read at startup, so
nothing changes until `systemctl restart kubelet`.

## Step 1: confirm both exposures

```bash
curl -s  http://localhost:10255/pods  | head -c 120; echo
curl -ks https://localhost:10250/pods | head -c 120; echo
sudo grep -nE 'anonymous|mode:|readOnlyPort' /var/lib/kubelet/config.yaml
```

Expected: BOTH curls dump a PodList (pod specs, env var names, image
names) to an unauthenticated caller. The grep shows the three planted
values: `enabled: true` under `anonymous:`, `mode: AlwaysAllow`,
`readOnlyPort: 10255`.

## Step 2: disable anonymous authentication

```bash
sudo sed -i '/anonymous:/,/enabled:/ s/enabled: true/enabled: false/' /var/lib/kubelet/config.yaml
```

Trap: the file contains TWO `enabled:` lines close together; the one
under `webhook:` must STAY `true` (it is how the kubelet
authenticates callers via the apiserver). The sed range anchors on
`anonymous:` so only the first `enabled:` after it flips; editing by
hand in vim is just as good, only touch the anonymous block. Docs
search term: "kubelet configuration file".

## Step 3: authorization back to Webhook

```bash
sudo sed -i 's/^\(\s*mode:\s*\)AlwaysAllow/\1Webhook/' /var/lib/kubelet/config.yaml
```

`AlwaysAllow` means even properly authenticated but unprivileged
callers (or, combined with anonymous=true, ANY caller) can use the
full kubelet API. `Webhook` makes the kubelet send a
SubjectAccessReview to the apiserver for each request, so RBAC
governs kubelet access too.

## Step 4: close the read-only port

```bash
sudo sed -i 's/^readOnlyPort:.*/readOnlyPort: 0/' /var/lib/kubelet/config.yaml
```

`0` means disabled, which is also the kubelet DEFAULT when the field
is absent; deleting the line would work too, the explicit 0 just
documents intent. There is no auth option for this port, closing it
is the only hardening.

## Step 5: restart and verify behavior, not just config

```bash
sudo systemctl restart kubelet
sleep 5
curl -s --max-time 3 http://localhost:10255/pods || echo "10255 refused (good)"
curl -ks -o /dev/null -w '%{http_code}\n' https://localhost:10250/pods   # 401
kubectl get node "$(hostname)"
```

Expected: 10255 refuses the connection outright, 10250 answers 401
(the request now fails AUTHENTICATION; with anonymous off there is no
identity to authorize), and the node reports Ready again after the
restart. Trap: if a fixed setting does not take effect, a flag in
`/etc/systemd/system/kubelet.service.d/10-kubeadm.conf` may be
overriding the file; flags always win over the config file.

## Step 6: prove it

```bash
bash lab.sh verify
```

All green proves: the three config values are right, both network
behaviors changed (connection refused on 10255, 401 on 10250), and
the kubelet came back healthy.

## What to remember for the exam

- Kubelet config: `/var/lib/kubelet/config.yaml`; changes apply only
  after `systemctl restart kubelet`.
- The hardening triple: `authentication.anonymous.enabled: false`,
  `authorization.mode: Webhook`, `readOnlyPort: 0`.
- Two `enabled:` fields live near each other; webhook stays true,
  anonymous goes false.
- 401 vs 403 tells you WHICH gate rejected: 401 = authentication
  (anonymous off), 403 = authorization (identity known, action
  denied).
- Systemd drop-in flags override the config file; check
  `/etc/systemd/system/kubelet.service.d/` when an edit seems
  ignored.
