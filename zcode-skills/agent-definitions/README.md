# ZCode agent definitions

ZCode loads every Markdown file in the `agents` folder of its home, reads
the frontmatter and takes the body as the system prompt. This folder is the
source of that team. `scripts/Sync-ZCodeAgents.ps1` projects it. The skill
installer, the package generator and the portable manifests leave it alone,
as they do the Grok crew.

Six workers are generated from the
[Claude definitions](../../claude-skills/agent-definitions/README.md), which
also describe each worker's assignment and verdict. `source.json` lists the
exact text that differs for ZCode and may name a worker's model, thought
level and color. Six are authored here because no other tool dispatches
them: the five document workers and the code reviewer, which adapts the Grok
crew's reviewer.

## Assign work

Give each worker its target, criteria or question, allowed writes, delivery
owner and any holds. The lead handles delegation and integration.

| Agent | Assignment | Verdict | Writes | Default model |
|---|---|---|---|---|
| `builder.md` | Implement and verify scoped changes. Commit when assigned delivery. Leave the push to the lead. | DONE/PARTIAL/BLOCKED | yes | GLM-5.4, low |
| `qa-engineer.md` | Check each criterion independently. Write tests or evidence only when assigned. | PASS/FAIL/BLOCKED | assigned tests | GLM-5.4, high |
| `adversarial-critic.md` | Challenge claims against the exact diff and handoff with read-only checks. | ACCEPT/REJECT/BLOCKED | no | GLM-5.4, high |
| `research-scout.md` | Answer a bounded question with cited observations and labeled inferences. | DONE/PARTIAL/BLOCKED | no | GLM-5.3-Flash, high |
| `system-fixer.md` | Diagnose and repair ZCode tooling at its owning source. Report runtime adoption separately. | DONE/PARTIAL/BLOCKED | in scope | GLM-5.4, high |
| `review-specialist.md` | Review one product question using only the assigned role and evidence packet. | DONE/STOP | no | GLM-5.4, high |
| `code-reviewer.md` | Review one diff along one named dimension. At most 8 findings, each with the trigger that fires it. | DONE/PARTIAL/BLOCKED | no | GLM-5.4, high |
| `doc-auditor.md` | Survey a page, folder or tree before anyone edits it. Ranked findings with the source that shows each. | DONE/PARTIAL/BLOCKED | no | GLM-5.4, high |
| `doc-refiner.md` | Revise one living document so it states what holds now. Keeps every anchor, command, limit and hold. | DONE/PARTIAL/BLOCKED | yes | GLM-5.4, high |
| `doc-pruner.md` | Condense a page's history by age and leave a `git show` recovery line. What holds now stays word for word. | DONE/PARTIAL/BLOCKED | yes | GLM-5.4, high |
| `doc-merger.md` | Merge two pages into the one the index favours, once the user, a standing instruction or the owner allowed it. Otherwise a proposal. | DONE/PARTIAL/BLOCKED | yes | GLM-5.4, high |
| `doc-critic.md` | Challenge a documentation edit: prove that a reader lost something. | ACCEPT/REJECT/BLOCKED | no | GLM-5.4, high |

A document pass runs in order. `doc-auditor` chooses the batch. `doc-refiner`,
`doc-pruner` or `doc-merger` edits it. `doc-critic` challenges the diff. The
lead pushes what it accepts. The workers follow the page rules of the
[`refine-doc-tree`](../../skills-src/refine-doc-tree/SKILL.src.md) skill,
which keeps the ledger, the budget and the delivery of a whole tree; the
workers never write that ledger. A merge, a split, a rename and a deletion
are the owner's decisions: without the permission named in its brief,
`doc-merger` changes nothing.

## Frontmatter

ZCode requires `name` and `description`. It also reads `model` with
`thoughtLevel`, `tools`, `color`, `injectAgentsMd`, and `permissionMode`,
`maxTurns`, `memory`, `skills` and `mcpServers`, which no worker sets here.

- Keep `description` on one line without quotes or backslashes. ZCode
  removes the outer quotes and decodes no escapes.
- `tools` names ZCode's own tools. A worker without the line has every tool.
  The read-only workers list `Read`, `Grep`, `Glob` and `Bash` and carry their
  read-only rule in the body.
- `injectAgentsMd: true` gives the worker the user's `AGENTS.md` rules.
- `model` names the Z.AI Individual Coding Plan account, because ZCode
  selects a model by account. On another account change `defaults` in
  `source.json` and the authored files, or pick the model per worker in
  Settings → Subagents.

## Generate and check

From the Ai-Skills repository root:

```sh
python -B scripts/build_zcode_agents.py
python -B scripts/build_zcode_agents.py --check
```

`--check` exits 1 when a committed file differs from the generated output,
an authored worker fails its checks (its name is its file name, a
description, known tools, `injectAgentsMd`) or an unplanned `.md` is present,
and 2 when `source.json` or a source cannot be read. A replacement whose old
text is missing from the source, or occurs more than once, is an error.

To change a shared worker, edit the Claude file, add what differs for ZCode
to `source.json`, regenerate and commit both. To change a ZCode-only worker,
edit its file here.

## Project and compare

```powershell
pwsh scripts/Sync-ZCodeAgents.ps1          # check, exit 1 on drift
pwsh scripts/Sync-ZCodeAgents.ps1 -Apply   # project
```

The target is the ZCode home's `agents` folder: on DevHome
`%MACHINE_CODE_ROOT%DevHome\state\zcode\agents`, elsewhere
`~\.zcode\agents`. Check mode reports each missing or changed worker and
exits 0 only when every source file matches; line endings do not count.
`-Apply` copies every source file over the target and removes nothing, so a
worker created in the ZCode settings survives as `unmanaged`. To retire a
worker, remove its file here and delete the installed copy. ZCode reads the
folder when a session starts; the refresh button in Settings → Subagents
shows the list.

The projection contracts and the generator's checks run in the release
readiness suite.
