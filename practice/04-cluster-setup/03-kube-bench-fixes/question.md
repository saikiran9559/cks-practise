# Scenario 03: kube-bench reports two failures, fix them

**Domain:** cluster-setup | **Difficulty:** Medium | **Time:** ~20 min

This scenario edits control plane and kubelet config on the
controlplane node. Run everything AS ROOT on the controlplane.

## Setup

```bash
bash lab.sh setup
```

Wait for: `Environment ready`

## Task

Your security team ran the CIS benchmark and flagged this node. Use
kube-bench to confirm and remediate exactly these two findings:

1. API server: the `--profiling` argument must be set to `false`
   (check family 1.2.x, target `master`).
2. Kubelet: the `--authorization-mode` argument must NOT be set to
   `AlwaysAllow` (check family 4.2.x, target `node`); it should use
   Webhook authorization.

Run kube-bench with:

```bash
kube-bench run --targets=master
kube-bench run --targets=node
```

Fix only these two findings, restart what needs restarting, and
re-run kube-bench until both report PASS. Leave every other setting
alone, and make sure the cluster is healthy afterwards.

## Acceptance criteria

- [ ] kube-bench master target shows PASS for the 1.2.x --profiling
      check
- [ ] kube-bench node target shows PASS for the 4.2.x
      --authorization-mode check
- [ ] apiserver answers /readyz with ok
- [ ] node is Ready and kubelet uses Webhook authorization

## Reference docs (allowed in the exam)

- https://github.com/aquasecurity/kube-bench (Ctrl+F "running kube-bench" for targets and flags)
- https://kubernetes.io/docs/tasks/administer-cluster/kubelet-config-file/ (Ctrl+F "config.yaml" for where kubelet settings live)

## Hints

<details><summary>Hint 1: where to look</summary>
Every kube-bench FAIL prints a remediation block below the summary:
it names the exact file and the exact line to add or change. The
apiserver is a static pod: /etc/kubernetes/manifests/kube-apiserver.yaml.
The kubelet config file is /var/lib/kubelet/config.yaml.
</details>

<details><summary>Hint 2: the mechanism</summary>
Adding --profiling=false to the manifest makes kubelet restart the
apiserver automatically; wait ~30s and watch with
"kubectl get --raw=/readyz". The kubelet change is
authorization.mode: Webhook in config.yaml, then
"systemctl restart kubelet".
</details>
