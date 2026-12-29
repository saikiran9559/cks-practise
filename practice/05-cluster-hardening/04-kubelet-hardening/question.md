# Scenario 04: the kubelet answers to anyone

**Domain:** cluster-hardening | **Difficulty:** Medium | **Time:** ~10 min
**Node access:** edits the kubelet config on the controlplane node.

## Setup

```bash
bash lab.sh setup
```

Wait for: `✅ Environment ready. Start your timer!`

## Task

A scan of the controlplane node found the kubelet wide open. Both of
these currently succeed without any credentials:

```bash
curl -s  http://localhost:10255/pods   | head -c 120; echo
curl -ks https://localhost:10250/pods  | head -c 120; echo
```

Fix the kubelet configuration in `/var/lib/kubelet/config.yaml`:

1. Disable anonymous authentication.
2. Set the authorization mode to `Webhook` (it is currently
   `AlwaysAllow`).
3. Disable the read-only port (10255).

Restart the kubelet and confirm: port 10255 refuses connections, and
an unauthenticated request to port 10250 is rejected with 401.

Constraints: change only those three settings; do not restore the
config from a backup; the node must be Ready at the end.

## Acceptance criteria

- [ ] `authentication.anonymous.enabled` is `false`
- [ ] `authorization.mode` is `Webhook`
- [ ] Read-only port disabled (`readOnlyPort: 0` or removed)
- [ ] `curl http://localhost:10255/pods` can no longer connect
- [ ] Anonymous `curl -ks https://localhost:10250/pods` returns 401
- [ ] Node is Ready

## Reference docs (allowed in the exam)

- https://kubernetes.io/docs/reference/access-authn-authz/kubelet-authn-authz/ (Ctrl+F "anonymous")
- https://kubernetes.io/docs/reference/config-api/kubelet-config.v1beta1/ (Ctrl+F "readOnlyPort")
- https://kubernetes.io/docs/tasks/administer-cluster/kubelet-config-file/ (Ctrl+F "--config")

## Hints

<details><summary>Hint 1: where to look</summary>
The kubelet's config file is <code>/var/lib/kubelet/config.yaml</code>
(KubeletConfiguration). The three settings are
<code>authentication.anonymous.enabled</code>,
<code>authorization.mode</code>, and the top-level
<code>readOnlyPort</code>. Config changes apply only after
<code>systemctl restart kubelet</code>.
</details>

<details><summary>Hint 2: the mechanism</summary>
10255 is the legacy read-only port: zero auth, full pod dump;
<code>readOnlyPort: 0</code> disables it. 10250 is the real API:
anonymous=false makes unauthenticated calls fail authentication (401),
Webhook mode makes authenticated calls go through the apiserver for
authorization. If a flag in
<code>/etc/systemd/system/kubelet.service.d/10-kubeadm.conf</code>
conflicts with the file, the flag wins; on this lab only the file is
used.
</details>
