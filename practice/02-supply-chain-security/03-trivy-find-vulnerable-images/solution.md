# Scenario 03 walkthrough: ground the CRITICAL-affected deployments

`solution.sh` runs the fix end to end; this file explains each step
and WHY the next command follows from the previous one's output.

## The mental model first

This is the classic CKS triage shape: inventory what runs, scan each
image, act only on the hits, and report. Two disciplines decide the
grade. First, the VERB is dictated: scale to 0, not delete; exams
grade the exact action because scale preserves the object (and the
evidence) while delete destroys it. Second, the answer must come from
the scan output, not from guessing by image age; the lab even
computes its expected answer by scanning at setup time, so only a
real scan agrees with the grader. The efficient tool pattern:
`--exit-code 1` turns "has findings" into a shell exit code, so a
loop can branch without parsing text.

## Step 1: inventory the deployments and their images

```bash
kubectl -n shipping get deploy \
  -o jsonpath='{range .items[*]}{.metadata.name}{" "}{.spec.template.spec.containers[0].image}{"\n"}{end}'
```

Expected: four lines, `web-old nginx:1.14.2-alpine`,
`cache-old redis:4.0-alpine`, `web-new nginx:1.27-alpine`,
`tools busybox:1.36`. Scanning the IMAGE list is the goal; the
deployment names are just how you act on the results afterwards.

## Step 2: scan each image for CRITICALs only

```bash
trivy image --severity CRITICAL --exit-code 1 -q --no-progress nginx:1.14.2-alpine; echo "exit=$?"
```

Expected: a findings table and `exit=1` for the vulnerable images,
quiet output and `exit=0` for clean ones. `--severity CRITICAL`
filters the noise down to exactly what the policy cares about;
`--exit-code 1` is what makes the next step scriptable. Run it per
image, or loop as solution.sh does.

## Step 3: scale the hits to 0, collect the names

```bash
kubectl -n shipping scale deploy web-old --replicas=0
kubectl -n shipping scale deploy cache-old --replicas=0   # if it scanned dirty
```

Only the deployments whose image exited 1 get scaled. The clean ones
stay untouched: the verifier checks they still have 1 replica, so a
"scale everything to be safe" shortcut fails the grade. Nothing is
deleted and no image is edited; the constraint list in question.md is
also the grading list.

## Step 4: write the answer file, sorted

```bash
printf '%s\n' cache-old web-old | sort > /opt/candidate/shipping-vulnerable.txt
cat /opt/candidate/shipping-vulnerable.txt
```

Expected: one name per line, alphabetical. Order is part of the
grade; piping through `sort` costs nothing and removes the risk.
(Your actual names come from step 2's exit codes; CVE feeds move, so
scan, do not copy this example blindly.)

## Step 5: prove it

```bash
kubectl -n shipping get deploy
bash lab.sh verify
```

Expected: vulnerable deployments showing `0/0`, clean ones `1/1`,
verify all green including "image unchanged" and the answer file
match.

## What to remember for the exam

- `trivy image --severity CRITICAL --exit-code 1 -q <image>` makes
  scan results loopable; severities comma-joined, no spaces.
- Get the image list with jsonpath over the deployments; scan images,
  then act on workloads.
- Do exactly the dictated verb: scale vs delete vs edit are different
  graded outcomes.
- Leave clean workloads alone; over-acting fails checks just like
  under-acting.
- Report files: exact path, one item per line, sorted when asked;
  build them with `sort`, not by hand.
