# PASS 0 And Gate Checklist

Use this reference for full audit-gated campaigns. Keep the controller in charge
of scope, safety, integration, and final acceptance. For report-only work,
use just the requested checks and report inline. A required campaign record
must be saved before the action it governs. If writing the record is outside
the authorized scope, leave that action and continue the rest.

## PASS 0 Structural Map

Collect:

- tracked files by top-level directory;
- module or file line counts;
- public types, functions, commands, scripts, targets, or docs authority;
- imports, includes, references, and project links;
- consumers or callers, based on includes, project references, textual type
  references, documented target links, or repo-native graph tooling;
- modules importing more than five sources;
- modules imported by more than ten consumers;
- generated or vendor files that should be counted but excluded from detailed
  review.

Do not overclaim a full call graph unless tooling actually produced one. Say
when consumers are inferred.

Record the agreed roots, exclusions, base revision (`git rev-parse HEAD`)
and overlapping dirty paths. Before dispatch, resolve each proposed path
against that scope. Reject paths that escape through traversal or links.
Keep outside dependencies as scope notes. If the revision or relevant
uncommitted work changes, refresh the affected parts of the map.

## Marker Scan

Search for:

- TODO, FIXME, HACK, XXX;
- stale source comments contradicting current behavior;
- stale docs contradicting source or authoritative docs;
- repeated function or test bodies separated by large distance;
- duplicated string vocabularies across producer/consumer paths;
- mid-file style or convention shifts;
- prompt/session/AI-specific instructions in active plans.

Classify each hit:

- current source risk;
- active docs drift;
- historical or harmless context;
- vendor/generated noise;
- false positive.

## Iteration-Depth Estimate

Use git history as a risk signal only:

- total commits on HEAD and all refs;
- first and latest commit dates;
- author/committer distribution;
- daily burst counts;
- merge/review/fix/test subject patterns;
- blame concentration for large files;
- WIP/checkpoint commits.

High-risk patterns include compressed history, single-author dominance, huge
one-commit files, and weak review/test follow-up. Low commit count is not
required for risk; high velocity can also require audit.

## Findings-First Review Template

```markdown
# <Review Title>

Date:
Reviewer:
Scope:
Verdict: PASS | FAIL | FOLLOW-UP REQUIRED

## Findings

1. Severity - finding title
   Evidence: file:line, command output, artifact path.
   Independent check: confirmed | refuted | unverified, with evidence or gap.
   Impact:
   Recommendation:

## Safety And Dirty-Tree Notes

## Inventory Summary

| Mapped root | Deep / sampled / excluded / pending | Evidence or reason | Next check |
|---|---|---|---|

## Deferred Work

## Validation
```

## Agent Packet Template

```markdown
# Agent <Letter>: <Name>

## Role and Question
## Base Revision and Target Diff or Artifact
## Scope
## Dependencies
## Output Files
## Owned Files
## Exit Criteria
## Required Reads
## Task Instructions
## Constraints
## Verification Commands
## Do NOT
```

Every editing packet needs exact owned files. Every reviewer packet needs the
artifacts it must read and the verdict it must produce.

Only the controller dispatches. Choose the smallest set of roles that
answers the questions. Give each reviewer one dimension, such as correctness
or failure recovery. Read-only reviewers can inspect the same files. Writers
need disjoint ownership.

| Assignment | What to ask for |
|---|---|
| Mapper | Inventory roots, consumers, hotspots, exclusions and dirty paths. Cite the inventory before proposing findings. |
| Reviewer | Read the named targets. For each issue cite the trigger, consequence and source location. |
| Builder | Once authorized, change only owned files and show the focused check and its result. |
| Verifier | Inspect the actual diff, rerun permitted checks independently and judge each agreed criterion. |
| Skeptic | Try to disprove a material claim against the same source. Cite a guard, counterexample or other decisive evidence. |

## Lane Return

Use this shape for review notes. Preserve the existing runtime result format.

```text
Role, question and revision
Work status | complete / partial / blocked
Paths inspected and paths changed (none changed for read-only work)
Criterion or claim | verdict | file:line or command, exit code and output excerpt
Skipped work, risks and next action
```

The controller checks the evidence before advancing.

- Use FAIL for a demonstrated blocking violation. Use FOLLOW-UP REQUIRED
  when proof is incomplete and no blocking violation has been established.
  Both keep the gate closed. PASS requires evidence for all exit criteria.
- Accept "no findings" only with the inspected paths or searches and their
  results. Ask for the specific missing evidence if a return is incomplete.
  A timeout, empty return or unsupported assertion leaves that work pending.
- For a disputed or consequential finding, give an independent reviewer the
  claim, scope, criteria and source locations. Withhold the builder's rationale
  and other reviewers' conclusions. Check the strongest contrary evidence.
  Record confirmed, refuted or unverified. Missing proof leaves a claim
  unverified. A confirmed symptom can still have an unproven cause.
- Reconcile every mapped root with the inventory table. Explain sampling
  and exclusions. Keep pending work and unresolved material claims visible
  even when the review budget runs out. Withhold PASS for gaps in required
  coverage or verification. Recheck affected criteria after changes.

## Independent Review Gates

A reviewer who wrote neither the plan nor the change runs these checks.
When no reviewer can run and the owner did not ask for one, the controller
runs them on its own work, says so, and continues.

Plan/spec reviewer checks:

- review-only gate respected;
- every lane has owned files;
- no overlapping write ownership;
- safety stops cover live/system side effects;
- validation is appropriate;
- PASS 0 findings are represented in specs;
- verifier packet covers all lanes.

Post-implementation reviewer checks:

- final diff only touches owned files;
- no live/system actions occurred;
- validation commands were run or explicitly justified;
- PASS 0 findings were fixed, deferred with reason, or converted into follow-up;
- generated artifacts are linked and readable.

## What To Skip

Skip:

- ceremony that does not create evidence;
- broad refactors before structural review;
- more subagents than the file ownership split supports;
- implementation before the plan review, by a reviewer or by the controller's own fallback;
- reviewer agents that also fix their own findings;
- chat-only plans when a durable campaign record is required;
- ad hoc build commands when repo wrappers exist;
- live/system operations during ordinary review or docs work.

Keep:

- map first;
- findings first;
- explicit lanes;
- independent reviewers, with the controller's own review as the stated fallback;
- main-thread verification;
- required campaign records in the approved location;
- safety stops.
