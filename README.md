# CKS Practise

Study notes and practice for the Certified Kubernetes Security
Specialist exam, following the same structure as
[CKA-Notes](https://github.com/saikiran9559): one folder per exam
domain, checklists to track progress, notes written after doing the
thing on a cluster.

Exam: 2 hours, hands-on tasks, 67% to pass, a valid CKA is a
prerequisite, open book (official docs plus the tool docs allowed by
the exam policy: Trivy, Falco, AppArmor, etc.).

## Layout

One folder per exam domain, ordered by weight. Each folder's README
holds the topic checklist from the current curriculum; each topic gets
its own numbered `.md` file next to it once there are notes for it
(`01-`, `02-`, ... = suggested reading order inside the folder),
linked from the checklist.

| Folder | Domain | Weight |
|---|---|---|
| `01-minimize-microservice-vulnerabilities/` | Minimize Microservice Vulnerabilities | 20% |
| `02-supply-chain-security/` | Supply Chain Security | 20% |
| `03-monitoring-logging-runtime-security/` | Monitoring, Logging, and Runtime Security | 20% |
| `04-cluster-setup/` | Cluster Setup | 15% |
| `05-cluster-hardening/` | Cluster Hardening | 15% |
| `06-system-hardening/` | System Hardening | 10% |

Weights follow the official CNCF curriculum
(github.com/cncf/curriculum, CKS_Curriculum.pdf).

A `practice/` folder will collect hands-on drills and mock exam runs,
mirroring the CKA-Notes repo.

## Conventions

- Notes are written after doing the thing on a cluster, not while
  watching a video. If there is no command output to paste, it was not
  practiced yet.
- Mark each checklist item: `[ ]` not started, `[~]` revised,
  `[x]` practiced hands-on.
- When a note documents a config field or flag, it also states the
  DEFAULT used when the field is omitted; defaults are what exam
  questions probe.
