# `status`, `new`, `review`, `next`, and the tracker file contract

## Command: `status`

Read the configured `[paths].state` file (default `data/tasks.json`) directly
for read-only progress. Report the last saved snapshot as described in
[the manager entry point](../SKILL.md). Avoid the CLI during inspection.

Only for an authorized refresh, use `python scripts/task_manager.py status`
or `status --json`. Both sync and may persist state. The same applies to
`graph`, `ready` and `next`. A separate `sync` is redundant.

---

## Command: `new`

Run `python scripts/task_manager.py new <name> "<scope>" --deps "..." --files "..."`
to allocate a letter, register the task and create its template. Complete
the generated spec before launch.

---

## Command: `review`

Use this workflow only to record an authorized campaign decision. For a
critique alone use the separate `review` skill.

1. **Read** the agent spec (`agents/agent-<letter>-<name>.md`) and the agent's
   reported diff/changes (from `result` payload or worktree inspection)
2. **Run verification** steps listed in the spec's `## Verification` section
3. **Assess compliance**: do the changes satisfy the spec's scope and exit
   criteria?
4. **Mark complete** via backend:
   ```bash
   python scripts/task_manager.py complete <letter> -s "<one-line summary>"
   ```
   If the work does not meet criteria, mark failed instead:
   ```bash
   python scripts/task_manager.py fail <letter> -r "<reason>"
   ```
5. **Update the tracker** for verified, completed work if configured.

---

## Command: `next`

```bash
python scripts/task_manager.py next
```

The command reports candidates and syncs state. Reserve and attach ready
workers only when dispatch is authorized and any required review has passed.

---

## Tracker File

The tracker file (configured in `[paths].tracker` in project.toml) is a
markdown file that records completed work across campaigns. It provides
continuity between campaigns so planners and managers can see what was done
recently.

**Format:** Markdown table with these columns:

```markdown
| ID | Status | Owner | Scope | Issue | Update |
|---|---|---|---|---|---|
| PROJ-001 | Done | agent-a | `src/app.py` | Add endpoint | Added /api/foo route |
```

**When to update:**
- After the `review` workflow marks an agent complete (step 5 of review)
- After `verify` passes (append a campaign summary row)
- After `go` completes the full lifecycle

**Who updates:** The manager (or the agent, if the spec includes a
post-completion tracker section). Never update the tracker before the work
is verified — tracker entries represent completed, validated work.

During delivery, apply the project's `[ship].warn` and exclusion settings
to the tracker. Stage only authorized campaign changes.
