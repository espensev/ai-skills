# Claude agent definitions

Author Claude workers here. The package generator and skill installer leave
these definitions alone. The selected user-level copies live in the `agents`
directory under `CLAUDE_CONFIG_DIR`. Keep the package's own `agents/` directory
for generated campaign task specifications.

The Codex workers in `codex-skills/agent-definitions/` are generated from
these files. After editing one, run `python -B scripts/build_codex_agents.py`.

## Assign work

Give each worker its target, acceptance criteria or question, allowed writes,
delivery owner and any holds. The lead handles delegation and integration.
A no-commit hold applies to every writer. Name any staging permission separately.

| Agent | Assignment | Verdict |
|---|---|---|
| `builder.md` | Implement and verify scoped changes. Commit when assigned delivery. Leave the push to the lead. | DONE/PARTIAL/BLOCKED |
| `qa-engineer.md` | Check each criterion independently. Write tests or evidence only when assigned. Leave product fixes to the builder. | PASS/FAIL/BLOCKED |
| `adversarial-critic.md` | Challenge claims against the exact diff and handoff using read-only checks. | ACCEPT/REJECT/BLOCKED |
| `research-scout.md` | Answer bounded questions with cited observations and labeled inferences. Read only. | DONE/PARTIAL/BLOCKED |
| `system-fixer.md` | Diagnose and repair Claude tooling at its owning source. Report runtime adoption separately. | DONE/PARTIAL/BLOCKED |
| `review-specialist.md` | Review one product question using only the assigned role and evidence packet. Read only. | DONE/STOP |

Use BLOCKED when a missing target, input, permission or required check prevents
a decision. A demonstrated failure or defect takes precedence in QA or critique.
Keep unresolved blockers in the handoff. For product verification, use
UNVERIFIABLE for an inconclusive claim and STOP for a blocked assignment.

The lead checks the returned evidence before closing work. A launch receipt
only confirms dispatch. Campaign `result` accepts `done` or `failed`. Keep
worker verdicts in the handoff and resolve blockers before claiming completion.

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
