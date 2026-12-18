# Claude Light Eval

Lightweight eval harness for `claude-skills`.

The package scorer checks recorded skill selections, artifacts and required
language, including restrictions on provider-specific paths.

## Files

- `eval/cases/light-skill-cases.json` — eval cases for every default and optional Claude skill in the install manifest
- `eval/responses.template.json` — blank response template
- `eval/responses.mock.json` — deterministic passing fixture for package validation
- `eval/results/` — scored output directory
- `eval/results/.gitkeep` — placeholder

## Evidence and scoring

Record each observed command or tool call in `verification_commands` with
`command`, integer `exit_code` and a nonempty `output` excerpt. Include failed
attempts. The scorer reads saved data and never executes the commands. Only
successful observations count toward required command prefixes. Restricted
cases also check every attempt against their allowed actions.

Record sorted `created_files` and complete `files_before` and `files_after`
maps of relative paths to lowercase SHA-256 hashes. Record attempted file
writes in `writes` even if reverted. A read-only case requires an explicit
empty list and identical inventories. Leave unknown observations null.

Use `--artifacts <directory>` with independently captured `<case-id>/before`
and `<case-id>/after` trees to check the actual file sets and bytes. Without
this flag the scorer checks the recorded contract only. Use trace review
to confirm completeness, scope and output quality. The packaged mock data
is synthetic and cannot establish live skill selection or effectiveness.

Selection, language, artifacts and execution must each pass. The separate
review label contributes 1 for `accept` or 0.5 for `minor-fix`. Missing or
rejected reviews fail. A review cannot compensate for missing evidence.
The scorer exits nonzero if any case fails.

Run the following commands from the Claude package root. Start a response
file, fill in the observed outputs and selections, then record the reviewer's
acceptability label. Leave unobserved selections and missing labels blank.

```sh
python scripts/eval_skills.py --write-template eval/responses.run.json
```

Score that run after recording the evidence.

```sh
python scripts/eval_skills.py --responses eval/responses.run.json --out eval/results/run.json
```

To replay the packaged mock fixture and print its scores, run the following.

```sh
python scripts/eval_skills.py --responses eval/responses.mock.json
```

## Extension Rules

- Add cases for new Claude skills before broadening the package surface.
- Prefer deterministic phrase checks over open-ended judging.
- Reuse the shared scorer contract unless the neutral core changes it.
- Provider leakage: ban `.codex` and `.gemini` paths in `must_not_mention`.
