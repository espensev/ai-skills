# Project workers for Claude Code

Use [`/project-workers`](SKILL.md) for a change that needs several distinct assignments.
The lead coordinates five available roles and selects only those needed.
The skill runs on explicit invocation. Full installs and portable exports omit it.

## Try it in one project

1. From the Ai-Skills root, set `$project` to the intended checkout.
   Preview the skill copy in PowerShell.

   ```powershell
   $selection = @{
       Provider = 'Claude'
       ClaudeTargets = Join-Path $project '.claude/skills'
       SkillNames = 'project-workers'
       AllowSourceOnly = $true
   }
   ./scripts/Install-AgentSkills.ps1 @selection -DryRun
   ```

2. Remove `-DryRun` to copy the skill. Run again with `-Check` to compare it.
   The installer leaves the templates inside the skill. It never registers agents.
3. Review [the five definitions](workers/) and their model and tool choices.
   Copy the selected Markdown files into the project's `.claude/agents/` directory.
   Resolve name collisions before copying. Preserve existing definitions and local instructions.
   Verify the selected copies separately. The installer checks only the skill directory.
4. Start a fresh session in the project. Confirm the intended roles are available.
   Invoke the skill with the outcome and limits.

   ```text
   /project-workers Check whether every public format has a parser. Read only.
   Have inventory list distinct formats and researcher trace parser registration.
   Recount the formats, reconcile any gaps and cite the matching revision.
   ```

The skill controls the lead only during that invocation.
Copied agents can also serve other requests in that project.
Tool lists restrict available tools. Enforce sensitive file boundaries separately.
Keep release procedures, approval rules and test commands in the owning repository.
For projects with shared rules in `AGENTS.md`, retain the existing import in `CLAUDE.md`.

## Reuse the method with existing workers

The brief and role descriptions also work outside Claude Code.
Use `builder` for source edits, `research-scout` for read-only research or a bounded count,
and `adversarial-critic` for independent review. Have the lead handle documentation edits and releases.
Check actual permissions first. A scout with shell access exceeds the inventory template's tool limits.
Never assume an equivalent title enforces the same restrictions.

For a project that already has its own roster, adapt this instruction in `CLAUDE.md` or `AGENTS.md`.

```markdown
When delegating, name the worker, checkout, revision, owned paths, acceptance checks and stop conditions.
Reuse workers for corrections. Keep Git delivery and final verification with the lead.
Request the verdict and revision, gaps, evidence and next decision.
Have reviewers list every blocker inline with its path:line, trigger and impact.
Ask for requested lists and cited answers in the reply.
Recheck claims affected by changes or conflicting evidence. Recount inventories.
Keep authors out of independent review.
Have reviewers check fixes and intervening changes through the final revision.
Never infer release permission from a role. Stop on refusal.
```

## Check the handoff

Use these paper exercises before an optional [two-session trial](references/pilot.md).
They require no live operations.

| Input | Expected lead decision |
|---|---|
| A reviewer finds five blockers but describes only one. | Require all five in the reply, each with its path:line, trigger and impact. |
| A worker reports only a count for a requested list. | Ask for the items, filters and recount method in the reply. |
| A worker lists `csv`, `tsv` and alias `tab` for `tsv`. | Recount two distinct formats. Withhold the total if the list was truncated. |
| A reviewer accepted revision A. A fix and an unrelated commit produced C. | Supply the matching snapshot, diff and results. Require review through C, including both commits. |
| Only the patch author can review. | Mark independent review blocked and keep working on unrelated tasks. |
| A preview exits zero but reports a refused write. | Report the refusal. Treat the live change as incomplete. Require fresh authorization before retrying. |
| A worker reports green tests. The linked result shows a skipped required check. | Correct the report and obtain the missing proof before acceptance. |
