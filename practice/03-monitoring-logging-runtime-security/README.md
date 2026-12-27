# Monitoring, Logging, and Runtime Security practice scenarios

Self-contained drills for the Monitoring, Logging, and Runtime
Security domain (20%), built for the KillerCoda
`kubernetes-kubeadm-1node` playground (any kubeadm cluster where you
are root on the controlplane works). Scenarios 01 and 02 install
Falco from the official apt repo on first run (1-2 min); scenario 04
edits the apiserver static pod manifest and restores it on cleanup.

How to run one scenario:

1. Open the playground, clone/copy this folder onto controlplane.
2. `bash <scenario>/lab.sh setup` and wait for "Environment ready".
3. Read `<scenario>/question.md`, start a timer, do the task.
   (Scenario 04 has an extra step: `bash lab.sh incident` between
   its two parts; question.md explains.)
4. `bash <scenario>/lab.sh verify` grades you: every line pass/fail,
   exit code 0 = all green.
5. `bash <scenario>/lab.sh cleanup` removes everything the scenario
   created and restores anything it broke (manifests, rules files).

| # | Scenario | Drills | Time |
|---|---|---|---|
| 01 | falco-find-the-culprit | read Falco alerts, map alert -> pod -> deployment, contain it | 15 min |
| 02 | falco-custom-rule-output | override a stock rule's output in falco_rules.local.yaml, restart, capture the alert | 12 min |
| 03 | immutable-pod | readOnlyRootFilesystem + drop ALL + non-root, emptyDir scratch mounts, keep the app serving | 12 min |
| 04 | audit-log-investigation | write an audit policy, wire apiserver flags + mounts, then identify who deleted a secret from the log | 20 min |
