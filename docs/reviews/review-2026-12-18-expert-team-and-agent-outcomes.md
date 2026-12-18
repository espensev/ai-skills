# Expert-team, agent and skill outcomes, 2026-12-18

This review measures what the Grok `expert-team` crew, the Claude standing
agents and the Claude skills did in recorded sessions. It follows the
[same-day evidence review](review-2026-12-18-skills-agents.md), which covered
the scorers and fixtures. Two source changes came out of it at first. The
expert-team changes followed the same day, once the owner approved them,
and so did the `verify` rename, the generated Codex agents, the model
defaults, the Codex effort default and the `alt` agent refresh. The rest
is open.

## What changed in source

| Change | Evidence |
|---|---|
| `verify` now opens with a scope check and sends other work to the project's own checks or `qa`. | 7 of 14 main-session requests were for work outside DevHome `shell/powershell`. Two of those said so in their own arguments. The installed copy matched HEAD, so this describes the current text. |
| `qa-engineer` must confirm a path was clean before `git restore`, `git checkout --` or `git stash`. | 18 of 26 QA runs issued those commands 48 times. Eight were `git restore -- .` and most touched product source during mutation checks. A builder under a hold leaves its work unstaged on the same paths. Whether any work was lost was not examined. |
| The DevHome recipe is renamed `devhome-shell-verify`, and `verify` is registered as retired. | Claude Code ships its own `verify` skill. A personal skill with that name replaces it and is run before each commit in every repository. See decision 3. |
| The Codex agent files are generated from the Claude definitions. | The August files had no source here and still routed to the retired `chief-operator`. Codex ran the scout 51 times and the builder 15 in 30 days. See decision 5. |
| Every Claude worker names a default model below the top tier. | Under `inherit`, builder and critic ran nine times on Mythos in 30 days. The owner asked for cost-careful defaults with the lead deciding. See decision 4. |

Routing gave no reason to change the other skills. What happened after a
skill loaded was not examined.

| Skill | Requests in 30 days |
|---|---:|
| `handoff` | 41 |
| `review` | 14 |
| `verify` | 9 |
| `memory-management` | 7 |
| `land` | 5 |
| `browser-control` | 2 |
| `usage-stats`, `deep-audit` | 1 each |
| `qa`, `diagnosing-bugs`, `docs-sync`, `skill-authoring` | 0 |

These are the `scripts/measure_hook_cost.py --days 30` figures. Every request
was model-selected and loaded without error. The prompts before `handoff`,
`review`, `land` and `memory-management` requests matched their descriptions.
Four skills had no requests. `diagnosing-bugs` and `docs-sync` are switched
off in the selected Claude `skillOverrides`, which explains two of them. For
`qa` and `skill-authoring` these records cannot show whether a need was
missed.

## Method and limits

All counts come from local session records under `GROK_HOME`, `CLAUDE_CONFIG_DIR`
and `CODEX_HOME` as selected on this machine at review time.

- Grok: every `subagents/<id>/meta.json` under `sessions/`, joined to its
  `output.json`, the child's `events.jsonl` and `usage.json`, and the parent's
  `chat_history.jsonl`. A launch counts only when a child record exists. A skill
  name in a catalog reminder does not count.
- Claude: every `agent-*.meta.json` and its transcript in sessions modified in
  the last 30 days, and every `Skill` request in those sessions. Long sessions
  bring in some older rows, so these counts are larger than the 30-day figures
  from `scripts/measure_hook_cost.py`.
- Codex: the `agent_role` in the first record of each subagent session.

The measured text is the installed text. 179 of the 180 crew launches predate
the rewrite of the crew files at 05:30 UTC on 2026-12-18, and the description
changed at least once inside the window. One scout ran afterwards. Eleven
installed Claude skills and all six Claude agents are older than HEAD, so
their counts describe earlier wording. `verify` is the exception. Token
figures include cached input. Verdict accuracy was not checked against the
target repositories. The analysis scripts were one-off and
are not in the repository. No raw transcript was copied.

## Grok expert-team

Sixteen parent sessions launched 180 crew children between 2026-10-08 and
2026-12-18. One of the sixteen was a session about the skill itself.

| Type | Launches | Mean tokens per child, where recorded |
|---|---:|---:|
| `crew-skeptic` | 114 | 203,000 |
| `crew-scout` | 37 | 556,000 |
| `crew-reviewer` | 10 | 1,638,000 |
| `crew-auditor` | 8 | 1,546,000 |
| `crew-builder` | 6 | 2,680,000 |
| `crew-verifier` | 5 | 694,000 |

What held up:

- 17 sessions had team wording in a prompt and 14 of them read the skill.
  The other three were a slash invocation and two pasted prompts for other
  workflows. The wording was "super groks", "grok superteams", "swarm" and
  "use ur teams".
- 178 of 180 final messages carried all eight handoff fields. No child ended
  without output. 18 put a sentence before the block, including 5 of 10
  reviewers. No parent resumed a child for a reformat.
- Launches were batched, up to 19 calls in one assistant turn. No launch set
  `isolation` or `model`, so removing those options in the rewrite cost
  nothing observed.
- The pipeline loop worked when it ran. One verifier returned FAIL on a named
  criterion, the builder was resumed, and the next verifier returned PASS.

### Findings

1. **The skeptic's `real` flag flips meaning in pipeline mode.** The prompt
   says `real=true` means evidence supports the claim. For a builder's diff the
   claim is "this change works". All five pipeline skeptics used the opposite
   sense. Four confirmed the builder and returned `real=false`. One found a
   defect and returned `real=true`. Step 4 of the skill reads it that second
   way too. The default is `real=false`, so a skeptic that cannot inspect a
   diff reports the passing value. Findings fail closed. Diffs fail open.
2. **The shell rule contradicts the work.** Agent files allow only three or four
   git subcommands. Fourteen of the sixteen parents ran in the DevHome tree or
   its `operations/home` workspace, mostly to list open work, where the facts
   are scheduled tasks, registry values and file listings. Auditors and
   skeptics opened 27 commands with `Get-ScheduledTask` or
   `Get-ScheduledTaskInfo`. Nine confirmed verdicts rest on
   command output alone. The rewrite tightened the scout prompt to the same
   git-only rule.
3. **Headless runs refuse shell calls.** 20 calls returned "No user is
   available to approve this command". All 20 were under headless parents,
   which launched 87 of the 180 children. Primary sessions had none.
4. **The catalog cuts off the exclusions.** Grok's catalog entry is 409
   characters, 394 of them description. It stops at "for /imp…". The exclusions for `review` and
   `chief-operator` never reach the model. `chief-operator` is retired and does
   not exist in Grok. Grok now also has `deep-audit` and `review` installed,
   and this skill claims "deep audit" and "PASS 0" as triggers.
5. **One builder result shipped without a verify wave.** In the 2026-10-19
   run the third builder launch, a test-only fix, had no verifier or skeptic.
   The closeout reported three build-and-review passes.
6. **Skeptics confirmed 100 of 109 findings and refuted 7.** Two returned no
   verdict line. That is about 22 million tokens for seven refutations. The
   2026-12-18 review board confirmed 19 of 19. Either the reviewers are
   precise or the skeptic is lenient. These records cannot tell which.
7. **Two specifications for the skeptic's `next`.** The agent file allows
   `keep`, `drop` or `inspect-further`. The shared handoff asks for one action.
   44 of 114 used free text, and 2 paired `real=true` with `drop`.
8. **Unrelated files ship with the skill.** `references/unzip-skill.md` is a
   ChatGPT unzip skill. It is 42% of the directory's bytes and nothing refers
   to it. `expert-team.zip` in the skills root holds the pre-rewrite copy. The
   skill and the six agents are ignored by the DevHome repository and have no
   source here.
9. **One of two auditor runs wrote no audit state.** The 2026-10-19 run used
   four auditors and wrote nothing under `.audit/crew/`.

### Changes applied

The owner approved these on 2026-12-18. The skill and its agents now live in
`grok-skills/`. Commit `1a72cda` holds the text as it was installed and
`ef67d58` holds the changes. The files were copied to `GROK_HOME` from
`ef67d58`, and each installed file matched it byte for byte. `grok inspect`
lists the skill once, with a 369-character description, and all six agents.
No crew run has used the new text, and the catalog rendering can only be
confirmed at the next session start. The previous files, the zip and the
unzip reference are in `archived-skills/expert-team-20261218` under
`GROK_HOME`.

- A builder's change is judged with `holds: true | false | unverified`, which
  defaults to `unverified`. An unverified or blocked skeptic is not a pass.
  `real` stays for findings and claims.
- Read-only children may run git reads, `Get-*` and `Test-Path`. They may not
  run `Set-`, `New-`, `Remove-`, `Start-`, `Stop-` or `Register-` commands,
  redirect output or install anything. A refused command goes in `not_done`.
- The parent passes resolved paths. Headless runs refused 20 of 322 shell
  calls, and 10 of the 67 that read an environment variable. Grok's
  permission rules cause the refusals and were left alone.
- The description fits the 394 characters the catalog showed. It drops
  `chief-operator`, leaves runtime audits to `deep-audit`, and keeps "crew
  audit of a root". No recorded prompt said "deep audit" or "PASS 0".
- Every builder result gets a verify wave, including test-only fixes. The
  skeptic's `next` has one specification. Audit state is written before the
  first spawn.
- The "exactly this shape" rule is unchanged. A leading sentence did no harm.
- `crew-run.rhai` is unchanged and is not versioned here. Its skeptics judge
  findings and still answer `real`.

## Claude standing agents

604 subagent transcripts fell in the window.

| Agent | Runs | Last message was the 8-field handoff | `StructuredOutput` calls |
|---|---:|---:|---:|
| `adversarial-critic` | 181 | 29 | 90 |
| `research-scout` | 124 | 11 | 58 |
| `builder` | 55 | 13 | 26 |
| `qa-engineer` | 26 | 2 | 3 |
| `review-specialist` | 2 | 0 | 0 |
| `system-fixer` | 0 | | |

- Most runs did not end in the 8-field handoff, and many returned through
  `StructuredOutput`. The installed definitions demand "exactly this shape".
  HEAD already says "use the requested format when supplied". A keyword match
  found a format request in only 5 critic, 12 builder and 2 QA briefs. It
  probably undercounts.
- Builders requested `verify` 15 times, two of them in the DevHomeAgent
  repository. The
  installed definition tells every builder to use it. HEAD limits it to
  DevHome shell work.
- No QA run used the `qa` skill, although both versions suggest it. No
  main session requested `qa` either.
- QA and scout declare `model: sonnet`. Leads launched them on Opus in 23 of
  26 and 100 of 124 runs.
- One critic removed a git worktree. HEAD already forbids repairs.
- No agent launched a child.
- The installed `system-fixer` describes a OneDrive layout this machine no
  longer has. It had no runs. HEAD corrects it.

The HEAD definitions answer the failures seen here. The installed `builder`
also carried a local edit that told it to use `verify` for every change. That
edit was in no commit.

## Codex

`expert-team` is not installed for Codex. The Codex records that mention it
are one 2026-12-17 session and the session that generated the Grok skills.
Its nearest Codex analogs, `audit-gated-subagents` and `manager`, were not
evaluated here.

Of 449 subagent sessions in `CODEX_HOME`, 319 had no role, 46 used
`research-scout`, 41 `explorer`, 22 `worker`, 15 `builder`, 5 `guardian`
and one `adversarial-critic`. The five agent files there date from
2026-08-13 and have no source here. Three of them route `next` to the
retired `chief-operator`. Two account homes under `codex-accounts` hold the
same five files. Over 30 days across the three homes, the scout ran 51
times, the builder 15, the critic 6, the fixer 3 and QA once.

## Open decisions

1. Decide whether `crew-run.rhai` joins the skill in `grok-skills/`, and
   whether Grok's permission rules should allow read-only queries in headless
   runs.
2. Done on 2026-12-18 from `41c60e1`. `Install-AgentSkills.ps1 -Force`
   refreshed 11 Claude and 17 Codex skills, `verify` went to its two roots,
   and the six agent definitions were copied by hand. The installer check, the
   root comparison and `compare_claude_agents.py` all passed. None of the 56
   replaced files had local edits. The replaced files are in a `backups`
   folder under `CLAUDE_CONFIG_DIR` and in `archived-skills` under
   `CODEX_HOME`. The Codex agent files were left alone. Sessions already
   running keep the agents they started with.
3. Decided on 2026-12-18: the DevHome recipe is renamed
   `devhome-shell-verify`, and `verify` is registered as retired. Claude Code
   ships its own `verify` skill. Its skills page says a personal skill with a
   bundled skill's name replaces it, and that a session starting with a skill
   named `verify` in place is told to run it before each commit, except for
   docs or tests. So the recipe had replaced the bundled skill and was the
   target of that instruction in every repository. The bundled `verify` is
   left on. Codex read the old path in 20 `CODEX_HOME` sessions over 45
   days. Fourteen were sent there by the August `builder.toml` and six took
   the path from the skill catalog, so neither depends on the old name once
   those files are replaced. The `alt` home had two more reads, one of them
   of the repository's own copy. Installed on 2026-12-18 from
   `a038090`. The new name went to the Claude, shared agents and Grok skill
   roots, and the three old `verify` folders were removed after a backup.
   `Sync-SharedSkillLock.ps1` reconciled the shared `.skill-lock.json`. It
   also dropped four stale entries: `cc-workflow-builder`, `chief-operator`,
   `docs-clean` and `ship`.
4. Decided on 2026-12-18 by the owner. Defaults are sane and the stronger
   lead decides. Grok may run at its highest setting to use its quota.
   Claude and Codex stay careful with cost.
   - Claude: every worker names a default below the top tier. Builder,
     critic and review-specialist use opus, and QA, scout and fixer use
     sonnet. A model named on the launch overrides the default. Under
     `inherit`, builder and critic ran nine times on Mythos in 30 days,
     about 3.9M output tokens. Of 63 QA and scout launches in that time, 51
     asked for Opus, 9 for Sonnet and 3 used the default. The launch tool
     offers sonnet, opus, haiku and fable, so a Mythos lead cannot name
     Mythos on a launch. The owner wants the lead strongly encouraged to use
     other models and never blocked. The defaults are that encouragement. The
     way to the lead's own model stays open: a fork, or a general-purpose
     launch with the role's brief. The agent README says so.
   - Codex: a `model` or `model_reasoning_effort` in an agent file
     overrides the parent's spawn, so the generated files carry neither. A
     worker inherits the parent's model and effort unless the spawn names
     them. Parents named a model on 222 of 947 spawns across the four Codex
     homes in 30 days. Children with no role, `explorer` and `worker` mostly
     ran at the parent's `ultra`. The cost-careful default is now set;
     see decision 7.
   - Grok: its config runs sessions on `grok-4.7-build-fast` at `xhigh` and
     passes the model to subagents. All 237 recorded children ran on that
     model, including three launches of the Claude `research-scout`. The
     spawn tool takes no model.
5. Decided on 2026-12-18: the Codex agent files are generated from the Claude
   definitions by `scripts/build_codex_agents.py` and versioned in
   `codex-skills/agent-definitions/`. They replace the August files in
   `CODEX_HOME` and two account homes, fifteen copies of five files. Those
   still forced the handoff shape, sent every builder change to `verify` and,
   in three files, routed to the retired `chief-operator`.
   `review-specialist` is not generated. Installed on 2026-12-18 in all
   three homes, and the package skills in the two account homes were
   refreshed. The account homes are operator state and were changed without
   a separate OK. Every replaced file there was an old committed version,
   and the copies are in `archived-skills` under `CODEX_HOME`. No Codex run
   has used the new text.
6. Rerun this measurement after the crew has runs on the current text.
   Provider CLI trials remain opt-in.
7. Done on 2026-12-18 with the owner's go. Every Codex home's `config.toml`
   now sets `agents.default_subagent_reasoning_effort = "high"`. A worker
   whose spawn names no effort runs at `high`. An effort named on the spawn
   still wins, so the parent keeps the choice.
   - DevHome's `provider-config` owns the setting, not the launcher. The
     launcher reaches only sessions started through it, and Codex marks `-c`
     overrides as deprecated. `Sync-ProviderConfig.ps1` owned top-level TOML
     keys only, so DevHome PR 319 extended it to a key one table deep.
   - The sync added one line to each of the four configs. It also restored
     `check_for_update_on_startup = false` in the main home, which that
     home had lost. Codex 0.178.0 loads all four, and rejects a wrong type
     for the key by name.
   - Observed minutes after the sync: a `CODEX_HOME` parent at `ultra`
     spawned three `worker` children, naming no model and no effort. All
     three ran at `high`. The account homes had no new child yet.
   - Two costs. A spawn that names a cheap model but no effort used that
     model's own default, often `low` or `medium`, and now runs at `high`.
     A parent at `low` or `medium` now gets `high` children.
   - DevHome's Codex config drift check already reported drift before this
     change, mostly security-class keys in the main home. Its baseline was
     left alone.
8. Done on 2026-12-18 with the owner's go. The `alt` Claude home under
   `claude-accounts` had six agent files dated 2026-09-25 to 2026-11-22. Each
   matched an old committed version, so none carried local edits. They were
   replaced with the current definitions after a backup into that home's
   `backups` folder, and `compare_claude_agents.py` reports all six as
   matching. That home ran 1,217 transcripts in 30 days. A session was live
   there at the time and keeps the agents it started with.
