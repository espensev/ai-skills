# `run` launch loop and `merge` procedure

## Command: `run`

Respect explicit review or approval gates. Route gated remediation to
`audit-gated-subagents` and launch zero agents until the gate clears.

### Pre-launch spec validation

Before launching any agent, validate all spec files for the agents about to run:

1. Read each spec file (`agents/agent-{letter}-{name}.md`)
2. Reject any spec that contains `TODO` placeholders — report the offending
   file and stop. The planner (or user) must fill the spec before launch.
3. Confirm the spec has a non-empty `## Task` section and a `## Verification`
   section with at least one command.

If any spec fails validation, report the issue and do not launch. This prevents
agents from starting work with broken or incomplete instructions.

### Reserve and dispatch

1. Check [shared state](../SKILL.md#command-go) before each reservation.
   Reserve only the requested workers with `python scripts/task_manager.py
   run <letters> --json` (comma-separated IDs). Use `run ready --json` only
   when the entire roster is in scope. Dispatch new offers from `agents`.
   For authorized end-to-end execution covering that whole roster,
   use `go <plan-id> --json` and take new offers from `launch.agents`.
   Both reserve work before dispatch.
   Queue offers until a slot opens. Never relaunch from `running_agents`.

2. **Attach before dispatch.** Create or verify a unique Git worktree and
   branch for each offer, following the repository's worktree placement rules.
   Record the lane and confirm the returned path and branch match it.

   ```bash
   python scripts/task_manager.py attach <letter> --worktree-path <path> --branch <branch> --json
   ```

   If attachment fails, hold the reservation. After successful attachment,
   give the worker the lane path, owned files and JSON `prompt`.

   Map the backend `model` tier to the provider's model lineup: `mini` → the
   provider's low-cost tier, `standard` → the normal general-purpose coding
   tier, `max` → the strongest available tier. Prefer the low tier for bounded
   background subagents, sidecar research, docs, and test-focused work when
   the task fits it — this preserves stronger-model budget for
   integration-heavy or ambiguous tasks. If the preferred model is
   unavailable, fall back to the closest stronger available model rather
   than blocking launch.

   Launch independent agents together up to the host's available slots. As
   slots open, launch the remaining ready agents in the group.

3. Record each worker's `AGENT_RESULT_JSON` with
   `python scripts/task_manager.py result <letter> --payload '<json>' --json`.
   For a bounded run stop after the requested assignments. For a mixed
   roster, filter `next_ready` to approved IDs and repeat step 1 for those
   workers. Poll `python scripts/task_manager.py go <plan-id> --json` only
   after confirming the entire roster remains in scope for full execution.

4. Repeat from step 2 for new offers only. After a restart, reconcile
   `recovery.unresolved` against the host's workers and Git inventory.
   Attach a confirmed worker's lane or record its result. Use `reset <letter>`
   only when the worker never started or has stopped and its changes are
   accounted for. Report reservations that cannot be reconciled.

### Failure handling during run:

- If an agent fails, mark it failed and continue with other agents.
- If a failed agent blocks downstream agents, report the blocked agents in
  the final summary but do not halt the entire run.
- The final report should clearly list: completed, failed, and blocked agents.
- If verification fails after merge, report the concrete blocker and stop.
  Do not silently retry broad workflows.
- If required tooling or repo state is missing, report the exact blocker
  including the command or file that prevented completion.

---

## Command: `merge`

Use `go` for integration only when the full roster is in scope. For a
mixed roster or a selected merge, pass a nonempty list of completed IDs,
for example `python scripts/task_manager.py merge a,b --json`. An empty
selection or `all` includes every done task. Both commands can write to the receiving
worktree. For inspection, read the saved manifest as described in
[the manager entry point](../SKILL.md).

### Merge and delivery

1. Inspect `git worktree list` and each completed task's attachment and
   reported files. Report unknown lanes and leave them intact.
2. Let the runtime preflight the entire batch before any writes. Never
   copy files directly to bypass preflight or conflict handling. Skip
   empty merges. Stop on overlapping claims, local changes to a target,
   newer commits affecting that target, missing sources or failed backups. Preserve unrelated staged and
   unstaged changes. Never stash the working tree.
3. On `merge_conflicts` report the affected paths and reconcile ownership
   and content before retrying. Do not select a winner by group or role.
4. Verify the merged changes using the configured test and build commands.
   Follow the provider's delivery contract for campaign-owned changes.
5. Leave cleanup to the runtime. It must confirm unique task ownership
   of the original attached lane, a clean and unlocked checkout, and
   ancestry of the lane tip in the receiving HEAD. Report the delivery result and retained lanes.

### Observation promotion

After merging worktrees, check each merged worktree path for `observations.jsonl`.
If present, promote observations to the project-level log:

1. Read and parse the JSONL file from the worktree root
2. Append each observation to `data/observations.jsonl`
3. Report promoted observation count per worktree

This preserves execution-time signals (test results, build errors, churn,
blockers) that improve future planning.
