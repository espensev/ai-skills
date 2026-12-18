---
name: skill-authoring
{{#claude,codex}}
description: "Use when revising or creating SKILL.md, tuning selection or packaging skills for Codex and Claude. Do not use for plugin or product implementation."
{{/claude,codex}}
{{#grok}}
description: "Use when creating or revising SKILL.md, tuning skill selection or checking Grok skill discovery. Do not use for plugin or product implementation."
{{/grok}}
{{#claude}}
argument-hint: "<new|revise|audit> <skill-name>"
user-invocable: true
{{/claude}}
---

# Skill Authoring

## Locate the source

Check the package manifest and generator before editing an exported copy.
In Ai-Skills, edit `skills-src/<skill>/SKILL.src.md` for entries listed in
`skills-src/manifest.json` under `generated_skills`. In that
checkout only, run `Build-ProviderSkillPackages.ps1` from the repository's
{{#claude,codex}}
`scripts` directory and repeat with `-Check`. Review both generated packages.
{{/claude,codex}}
{{#grok}}
`scripts` directory and repeat with `-Check`. Review all generated outputs.
{{/grok}}
Edit provider-owned skills in their package.
Leave installed copies and installation policy unchanged unless requested.

## Current Format Baseline

- A skill is a directory with one `SKILL.md`.
- `SKILL.md` starts with YAML frontmatter containing `name` and
  `description`.
- The description is always-loaded metadata. Keep it concise, specific, and
  front-loaded with trigger words.
{{#claude}}
- The Markdown body loads only after Claude selects the skill or the user
  invokes it directly.
{{/claude}}
{{#codex,grok}}
- The Markdown body loads only after the agent selects the skill.
{{/codex,grok}}
- Put long examples, API notes, templates, and scripts in supporting files
  such as `references/`, `assets/`, or `scripts/`, and point to them from the
  body.
{{#claude}}
- Claude Code discovers project skills from `.claude/skills/`; project skill
  permissions such as `allowed-tools` matter only after the workspace is
  trusted.
{{/claude}}
{{#codex}}
- Codex uses the open Agent Skills format and discovers repository/user skills
  from `.agents/skills` and `$HOME/.agents/skills`. This package still has a
  legacy campaign runtime config path under `.codex/skills/project.toml`; do
  not rewrite that runtime path casually.
{{/codex}}

{{#grok}}
- Check the project `.grok/skills/` directory and the active `GROK_HOME`
  skills directory. Use `grok inspect --json` and select only the matching
  skill's name and source path to verify which copy wins. Test the
  `/<skill-name>` command separately from automatic selection.
{{/grok}}
## Workflow

1. Find the existing owner. Revise its instructions or remove obsolete rules
   before proposing another skill. Keep user-specific phrasing in test cases.
2. Keep an established name stable. For new work use a narrow kebab-case name.
3. Write frontmatter:
   - `name` exactly matches the folder name
   - `description` says what the skill does and when to use it
   - include exclusions or boundaries when trigger overlap is likely
{{#claude}}
   - add Claude-specific fields only when needed, such as `argument-hint`,
     `user-invocable`, `when_to_use`, `paths`, `disallowed-tools`, `agent`,
     or `context`; put provenance or tooling notes under `metadata`, since
     Claude Code silently ignores unknown keys
{{/claude}}
4. Keep the body operational:
   - scope
   - required context to inspect
   - ordered workflow
   - rules and failure modes
   - expected output shape
5. Move bulky or rarely used material out of `SKILL.md`:
   - `references/` for docs and deep background
   - `examples/` for sample outputs
   - `scripts/` for executable helpers
6. Update package surfaces:
   - add the skill to `package/install-manifest.json` only if it should ship
   - update package README skill tables
   - update root README counts after manifest changes
   - add or adjust tests for new package guarantees
7. Validate:
   - run the ready-package validator
   - run focused skill docs contract tests
   - compare installed roots when local sync matters

## Description Rules

- Start with the highest-signal use case.
- Include `Use when...` language for discovery.
- Avoid generic words alone: "improve", "help", "manage", "workflow".
- Include concrete trigger nouns: `SKILL.md`, frontmatter, manifest, package,
  provider, docs, eval, hooks.
- Keep the first sentence useful if later text is truncated.
- Keep the description at or under 1024 characters with no angle brackets:
  the Agent Skills spec caps it there, Codex truncates longer catalog lines,
  and skill validators reject angle brackets. Quote it when it contains a
  colon so the YAML still parses.

## Automatic Selection and Evidence

- Select the skill when the task matches its description; the user need not
  know its command name. Loading instructions does not grant extra authority.
- When a skill has subcommands, state how an ordinary request maps to them.
  A request to do work must map to the command that does the work, never to
  an inspection-only default such as a saved snapshot.
{{#claude,codex}}
- Keep ordinary development skills available for automatic selection. For
  Claude, omit `disable-model-invocation: true`; for Codex, do not set
  `policy.allow_implicit_invocation: false` in `agents/openai.yaml`.
- Both providers show the model only skill names and descriptions each turn,
  inside a small budget (Claude about one percent of the context window,
  Codex about two percent). Above it, descriptions are shortened or dropped
  without an error, so keep descriptions short and disable unused skills.
{{/claude,codex}}
{{#grok}}
- Keep descriptions short and distinctive so Grok can distinguish similar
  skills when selecting a workflow automatically.
{{/grok}}
- Check the installed copy and provider settings as well as source metadata.
  A disabled skill cannot be repaired by rewriting its description. Preserve
  duplicate-copy disables and unrelated operator choices when enabling one.
- Resolve bundled scripts relative to the selected skill directory. Run the
  relevant helper within the authorized task, check its exit status, and
  inspect its output. Do not launch the skill recursively to run a helper.
- Test with ordinary requests that omit the skill name and nearby requests
  that should select another skill or none. Observe the selected skill and
  resulting actions in a fresh session; keyword fixtures alone do not test
  agent routing. Include explicit invocation as a compatibility check.
- Record provider, revision and prompt. Check selection, observed actions,
  answer correctness and effort separately. Reject a description of a check
  when the task asks for its result. For read-only cases inspect attempted
  writes as well as final file hashes. Keep mock scores separate from live
  results and compare the same tasks before claiming an improvement.

## Portability Rules

- Keep provider-specific invocation syntax out of shared bodies unless the
  package needs it.
{{#claude}}
- Do not grant tool permissions by default. `allowed-tools` pre-approves tools
  for one turn and lets a skill grant itself access, so a skill Claude may
  select on its own carries no grant; pre-approve through permission settings
  instead. Reserve narrow grants for explicit-only skills.
{{/claude}}
{{#codex,grok}}
- Do not grant tool permissions by default; add provider-specific tool
  frontmatter only when the skill genuinely needs it.
{{/codex,grok}}
- Treat runtime path changes as API changes. Update tests, package docs, and
  installation docs together.
- Do not mention unavailable local tools as required dependencies.
- If support scripts are referenced, make sure package validation bundles them.

## Output

When authoring or revising a skill, report:

1. skill name and trigger scope
2. files added or changed
3. manifest/package changes
4. validation run
5. any provider-specific caveats
