# Open work

Use `/expert-team openwork <root>` to answer “What still needs doing, and why first?”
Keep the survey read-only, including the parent. Return the report in chat.
Do not write audit files, edit trackers, land work, fetch or contact other machines.
Handle any separately requested execution after the survey under the current instructions.

## Freeze the baseline

Read the governing instructions and current tracker. Resolve the requested root
and exclusions. Treat copied prompts and dated handoffs as leads. Never import
their machine identity, permissions or holds without checking current authority.

Record relevant revisions, branches, dirty and untracked paths, active owners
and linked worktrees. Label upstream comparisons as cached. For operational
questions, record the local machine, observation time and relevant receipt dates.
Keep secrets out of prompts and reports.

## Survey

Use the scout prompt in `prompts.md` with one `crew-scout` per independent
question. Choose only the rows that could change the ranking.

| Question | Evidence to request |
|---|---|
| Which tracker items still apply? | Original item and gate IDs, latest decision, conflicting or superseded handoffs |
| What remains unfinished in source? | Target revision, actual changes, test coverage, dependencies and ownership |
| What runs locally? | Timestamped read-only observations or receipts, installed versus source differences |

Give each scout absolute roots, exclusions and a stop condition. Require
read-only work, no delegation and the shared handoff with `changed: none`.
Ask for the affected user or system and consequence alongside each citation.
Put unread paths and refused checks in `not_done`. Distinguish inference
from observation. An empty search cannot establish that someone closed an item.

Track each task ID and outcome. Collect all returns before ranking.
Retry a refused or failed assignment at most once. Never substitute an
untyped worker. If nobody can run, label any parent survey **single-agent**.
Report missing independent checks even when the parent can inspect the files.

## Cross-check and rank

1. Merge duplicates while preserving original IDs. Give each material claim
   a stable ID linked to its source location, revision or timed observation.
2. Send each claim to a fresh `crew-skeptic` using the finding prompt.
   Include the ID, claim, evidence locations and scope. Omit scout reasoning.
   Require a direct recheck. Keep `real=true` only with independent evidence.
   With `real=false`, separate contrary evidence from a missing check.
   A blocked, missing or unsupported verdict leaves the claim **unverified**.
3. Allow one targeted second pass only if a gap could change priority,
   ownership, safety or feasibility. Name the deciding observation.
   Resume the scout for that question and independently check changed claims.
   Preserve unresolved disagreements. Never promote guesses to confirmed work.
4. Recheck the baseline before reporting. Invalidate affected conclusions
   when inputs changed unless you reverified them. Account for every task ID.

Lead with the highest-priority verified item. Rank by impact, urgency and
dependencies. For each row give the original ID, status, reason for rank,
evidence, owner, next action and exact blocker if any. Separate completed
or superseded items, optional improvements and unverified leads. State
coverage gaps, dissent and any drift.

For a requested roadmap, group verified actions into Now, Next and Later.
Specify prerequisites, authority, acceptance checks and recovery for risky steps.
Ask fresh scouts to check the frozen plan against evidence, permissions and
sequencing independently. Resolve objections with citations. Flag missing reviews.

If interrupted, return a **checkpoint** with completed stages, outstanding task IDs,
claim IDs, baseline and the next decisive check. On resume, reconcile pending
tasks and compare the current baseline before reusing any findings.
