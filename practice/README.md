# CKS practice scenarios

Graded, self-contained drills organized by exam domain, same format as
the CKA-Notes practice folder: setup plants a situation, you solve it
against the clock, verify grades it, cleanup resets it.

| Folder | Domain | Weight |
|---|---|---|
| [01-minimize-microservice-vulnerabilities/](01-minimize-microservice-vulnerabilities/) | Minimize Microservice Vulnerabilities | 20% |
| [02-supply-chain-security/](02-supply-chain-security/) | Supply Chain Security | 20% |
| [03-monitoring-logging-runtime-security/](03-monitoring-logging-runtime-security/) | Monitoring, Logging, and Runtime Security | 20% |
| [04-cluster-setup/](04-cluster-setup/) | Cluster Setup | 15% |
| [05-cluster-hardening/](05-cluster-hardening/) | Cluster Hardening | 15% |
| [06-system-hardening/](06-system-hardening/) | System Hardening | 10% |

## How to run a scenario

1. Open a KillerCoda playground (below) and get the repo onto it:
   `git clone <this repo url>` (or copy the one scenario folder).
2. `cd practice/<domain>/<scenario>/`
3. `bash lab.sh setup` and wait for "Environment ready".
4. Read `question.md`, start a timer, solve the task.
5. `bash lab.sh verify`: per-check pass/fail, exit 0 = all green.
6. `bash lab.sh cleanup` before the next drill.

`solution.sh` is the runnable worked answer; `solution.md` is its
prose walkthrough explaining the diagnosis path and the why behind
each step. Read them after verify, not instead of trying.

## Playground: KillerCoda works for almost everything

Use killercoda.com -> Playgrounds -> `Kubernetes 1-node kubeadm`
(`kubernetes-kubeadm-1node`). You get a root shell on the controlplane
with internet access, which covers the CKS toolbox: setups install
what they need (trivy, kube-bench, falco, kubesec, gVisor) when it is
missing. Sessions are time-limited (about an hour), so run one or two
scenarios per session; heavier setups (falco, ingress-nginx) eat a few
of those minutes.

Known gaps, and what to use instead:

- Cilium features (pod-to-pod WireGuard encryption): the kubeadm
  playground's CNI is not Cilium. Use KillerCoda's Cilium playground
  (if available) or any kubeadm cluster installed with Cilium; the
  scenario's setup detects Cilium and refuses politely otherwise.
- Full mock-exam endurance runs: the session time limit gets in the
  way. The killer.sh CKS simulator (two sessions are included with the
  exam purchase) is the realistic end-to-end rehearsal.
- Offline/local alternative: two Ubuntu VMs (multipass or Vagrant)
  with kubeadm give an unrestricted lab; kind/minikube are NOT
  suitable for CKS practice because node-level tasks (AppArmor,
  kubelet config, falco, static pod manifests) do not behave like a
  real host there.

Also free and worth doing: the "Killer Shell CKS" scenario collection
on KillerCoda itself, by the killer.sh author.

## Sources and credits

Scenario ideas were cross-checked against public CKS prep repos
(notably moabukar/CKS-Exercises, Apache 2.0, and
D00D33/cks-practice-exam, MIT) plus the course repos listed in the
project notes; all question text, scripts, and graders here are
original to this repo.
