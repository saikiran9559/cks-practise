# System Hardening practice scenarios

Self-contained drills for the System Hardening domain (15%), built for
the KillerCoda `kubernetes-kubeadm-1node` playground (root shell on the
controlplane node; any kubeadm Ubuntu node works). Scenarios 01-03 are
pure host tasks; 04-05 also touch the cluster.

How to run one scenario:

1. Open the playground, clone/copy this folder onto controlplane.
2. `bash <scenario>/lab.sh setup` and wait for "Environment ready".
3. Read `<scenario>/question.md`, start a timer, do the task.
4. `bash <scenario>/lab.sh verify` grades you: every line pass/fail,
   exit code 0 = all green.
5. `bash <scenario>/lab.sh cleanup` removes everything the scenario
   created and restores host files it changed (ssh config, firewall,
   AppArmor profile, systemd units).

Run ONE scenario at a time and cleanup before starting the next; some
scenarios share host state (ufw, sshd) and namespaces.

| # | Scenario | Drills | Time |
|---|---|---|---|
| 01 | suspicious-service | trace a listening port to its systemd unit, stop/disable/mask, remove binary | 8 min |
| 02 | ssh-sudo-hardening | sshd drop-in override trap (sshd -T), least-privilege sudoers rule | 10 min |
| 03 | close-open-ports | stop rogue listeners, ufw default deny + explicit allows, safe enable order | 10 min |
| 04 | apparmor-deny-write | load a profile with apparmor_parser, attach via securityContext.appArmorProfile | 10 min |
| 05 | seccomp-localhost-profile | install profile under the kubelet seccomp root, Localhost vs RuntimeDefault | 8 min |
