# Claude agent definitions

Author Claude workers here. The package generator and skill installer leave
these definitions alone. The selected user-level copies live in the `agents`
directory under `CLAUDE_CONFIG_DIR`. Keep the package's own `agents/` directory
for generated campaign task specifications.

The Codex workers in `codex-skills/agent-definitions/` are generated from
these files. After editing one, run `python -B scripts/build_codex_agents.py`.

For project-specific role and tool limits, see [Project Workers](../skills/project-workers/README.md).
Its optional templates live separately from these standing definitions.

## Assign work

Give each worker its target, acceptance criteria or question, allowed writes,
delivery owner and any holds. The lead handles delegation and integration.
A no-commit hold applies to every writer. Name any staging permission separately.

| Agent | Assignment | Verdict | Default model |
|---|---|---|---|
| `builder.md` | Implement and verify scoped changes. Commit when assigned delivery. Leave the push to the lead. | DONE/PARTIAL/BLOCKED | sonnet |
| `qa-engineer.md` | Check each criterion independently. Write tests or evidence only when assigned. Leave product fixes to the builder. | PASS/FAIL/BLOCKED | sonnet |
| `adversarial-critic.md` | Challenge claims against the exact diff and handoff using read-only checks. | ACCEPT/REJECT/BLOCKED | sonnet |
| `research-scout.md` | Answer bounded questions with cited observations and labeled inferences. Read only. | DONE/PARTIAL/BLOCKED | sonnet |
| `system-fixer.md` | Diagnose and repair Claude tooling at its owning source. Report runtime adoption separately. | DONE/PARTIAL/BLOCKED | sonnet |
| `review-specialist.md` | Review one product question using only the assigned role and evidence packet. Read only. | DONE/STOP | sonnet |

Use BLOCKED when a missing target, input, permission or required check prevents
a decision. A demonstrated failure or defect takes precedence in QA or critique.
Keep unresolved blockers in the handoff. For product verification, use
UNVERIFIABLE for an inconclusive claim and STOP for a blocked assignment.

The lead checks the returned evidence before closing work. A launch receipt
only confirms dispatch. Campaign `result` accepts `done` or `failed`. Keep
worker verdicts in the handoff and resolve blockers before claiming completion.

## Choose the model

Each definition names a default model, which applies only when a launch
names none. The lead picks the model for each launch from the difficulty
and risk of the work, and a model named on the launch overrides the default.
Sonnet is the default for every worker. None uses `inherit`, so a lead on a
costlier model does not pass that cost to its workers by default. For hard or
risky work, the lead names opus on that launch.
Verdicts return to the lead, which decides.

The defaults steer the lead to a cheaper model. They do not stop it using
its own. The launch tool offers only sonnet, opus, haiku and fable, so a
lead on another model cannot name that model on a launch. That lead forks
itself or launches the general-purpose agent with the role's brief. A fork
always runs on the lead's model. A general-purpose launch does too, unless
a default subagent model is configured.

Grok lists these agents too. Its spawn tool takes no model, so it runs them
on its own worker model.

## Compare the selected copies

From the Ai-Skills repository root, run the read-only check with the current
`CLAUDE_CONFIG_DIR` set to an existing absolute directory.

```sh
python -B scripts/compare_claude_agents.py
```

It prints a status and filename for each authored definition. Exit 0 means
all match, 1 means changed or missing files, and 2 means a configuration
or comparison error. A missing `agents` directory counts as missing files.
The check ignores CRLF differences, this README and extra local files.
It neither installs files nor verifies which definitions a session loaded.
