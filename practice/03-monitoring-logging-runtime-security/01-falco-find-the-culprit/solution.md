# Scenario 01 walkthrough: find the culprit with Falco

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

Falco watches syscalls on the NODE and fires rules; it does not know
or care about deployments. The chain you must walk is: rule output ->
pod identity -> owning deployment. Stock rules already cover
sensitive-file reads (/etc/shadow), so this scenario needs no rule
writing at all; it drills READING Falco output under time pressure
and mapping it back to a Kubernetes object. The alert stream is on
the node (journald for the falco unit), not in any kubectl output.

## Step 1: find where Falco logs

```bash
systemctl list-units | grep -i falco
```

Expected: one active unit, usually `falco-modern-bpf.service` (newer
packages ship one unit per driver; `falco.service` on older ones).
You need the unit name for journalctl, which is why this comes first.

## Step 2: read the alerts

```bash
journalctl -u falco-modern-bpf --no-pager | grep -i shadow | tail -5
```

Expected: a Warning line repeating every ~5 seconds from the stock
sensitive-file rule, naming `/etc/shadow`, the reading process, the
container id, and (on current Falco) `k8s.pod.name`. The repetition
matters: one-off alerts can be an admin's exec, a steady drumbeat is
a workload doing it by design. If nothing greps, drop the filter and
read the last 30 lines; the rule wording can differ between rule-file
versions.

## Step 3: map alert to pod to deployment

The alert shows a pod name like `beta-api-7d9c6bf4b-x2m4p`. Strip the
two trailing hashes and you have the deployment: `beta-api`. If your
alert only carries a container id:

```bash
crictl ps --id <container-id>
```

Expected: the row names the container and its pod. Trap that bites
here: crictl talks to the local runtime, so it must run on the node
where the container runs; on this 1-node playground that is always
controlplane.

## Step 4: record the answer BEFORE containing

```bash
mkdir -p /opt/course/falco
echo "team-purple/beta-api" > /opt/course/falco/culprit.txt
```

Write the evidence first, exactly in the dictated
`<namespace>/<deployment>` form. Containment deletes the pods, and
with them the easy way to re-derive the answer; in graded
environments the answer file is a check of its own.

## Step 5: contain

```bash
kubectl -n team-purple scale deploy beta-api --replicas=0
```

Scale to zero, exactly as dictated; do not delete the deployment and
do not touch `alpha-api` or `gamma-api`. The grader checks the
innocents still run, which mirrors the real exam's habit of grading
what you did NOT change.

## Step 6: prove it

```bash
bash lab.sh verify
```

All green proves: the answer file names the right deployment, the
culprit has zero pods, both innocents still have one ready replica,
and Falco is still running (you investigated without breaking the
sensor).

## What to remember for the exam

- Falco output lives on the node: `journalctl -u <falco unit>`, or
  `falco -M 45` for a fresh 45 second sample window.
- The modern package's unit is `falco-modern-bpf.service`; check with
  `systemctl list-units | grep falco` instead of guessing.
- Pod name minus the last two dash-segments = deployment name.
- `crictl ps --id <cid>` is the container-id-to-pod bridge when the
  alert lacks `k8s.pod.name`.
- Record evidence before containing; scale innocents never.
