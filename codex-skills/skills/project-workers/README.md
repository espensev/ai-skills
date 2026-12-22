# Project workers for Codex

Use [`$project-workers`](SKILL.md) to share one change among named workers.
The lead chooses the roles, checks evidence and handles Git delivery.
For a tracked campaign use `manager`. For an ordinary diff use `review`.

## Try it in one project

1. Set `$project` to the intended checkout. From the Ai-Skills root, preview the copy.

   ```powershell
   $selection = @{
       Provider = 'Codex'
       CodexTargets = Join-Path $project '.agents/skills'
       SkillNames = 'project-workers'
       AllowSourceOnly = $true
   }
   ./scripts/Install-AgentSkills.ps1 @selection -DryRun
   ```

2. Remove `-DryRun` to copy the skill. Repeat with `-Check` to compare the installed files.
   Full installs and portable exports omit this skill.
   [The invocation policy](agents/openai.yaml) requires explicit selection.
3. Start a fresh Codex session in the project. Try this read-only request.

   ```text
   $project-workers Check whether every public format has a parser at HEAD. Read only.
   Have inventory list distinct formats and researcher trace parser registration.
   Compatible read-only substitutes are fine. Recount and cite the revision.
   ```

## Choose how to assign a role

The [five TOML templates](workers/) stay inside the skill.
The installer never registers them or changes the standing agents.

- **With existing agents**, the lead can brief a compatible worker from the selected template.
  For example, an available `explorer` can perform a read-only inventory.
  State the substitution and preserve the original scope.
- **With named project agents**, review the templates and the project's existing definitions first.
  Copy selected TOMLs into `.codex/agents/` without overwriting local files.
  Check for duplicate names, including names declared in differently named files.
  Compare the selected copies separately and confirm the roles in a fresh session.
  These roles can serve other requests even when the skill is inactive.

Each file defines only `name`, `description` and `developer_instructions`.
The templates leave model and effort selection to Codex and the lead.
[Codex subagents](https://learn.chatgpt.com/docs/agent-configuration/subagents) inherit the parent's permissions.
If enforced isolation matters, verify it before dispatch. A read-only brief alone cannot provide it.
Keep repository commands, release limits and identity checks in the project's instructions and runbook.

## Check the lead's decisions

| Input | Expected result |
|---|---|
| A reviewer finds five blockers but describes only one. | Require all five in the reply, each with its path:line, trigger and impact. |
| A worker reports only a count for a requested list. | Ask for the items, filters and recount method in the reply. |
| Inventory lists `csv`, `tsv` and `tab` as an alias for `tsv`. | Confirm two distinct formats. Withhold totals if the list was truncated. |
| Only the patch author can review. | Report independent review blocked. Continue unrelated work. |
| A reviewer accepted A. A fix and another commit produced C. | Supply matching evidence and recheck both changes through C. |
| A required check was skipped despite a green summary. | Withhold acceptance until the lead obtains the missing evidence. |
| A preview exits zero and reports refusal. | Stop the action. Report the refusal. Require fresh authorization for a refused write. |

Use the [optional scorecard](references/pilot.md) for real assignments only.
