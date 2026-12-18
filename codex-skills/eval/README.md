# Light Skill Eval

This is the lightweight eval harness for the Codex skill package.

It does not run Codex automatically. It scores saved skill outputs against a
small deterministic rubric so the package can track basic quality without
building a full judge system first.

## Evidence and scoring

Record each observed command or tool call in `verification_commands` with
`command`, integer `exit_code` and a nonempty `output` excerpt. Include failed
attempts. The scorer reads saved data and never executes the commands. Only
successful observations count toward required command prefixes. Restricted
cases also check every attempt against their allowed actions. Ordered campaign
cases check the first successful reservation, attachment, dispatch, merge and
verification in sequence.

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

## Usage

From the Codex package root, create a response file for the run.

```bash
python scripts/eval_skills.py --write-template eval/responses.run.json
```

After recording the evidence, score the run.

```bash
python scripts/eval_skills.py --responses eval/responses.run.json --out eval/results/run.json
```

To print the packaged mock fixture scores, run the following.

```bash
python scripts/eval_skills.py --responses eval/responses.mock.json
```

After changing the cases or mock responses, refresh the committed snapshot:

```bash
python scripts/eval_skills.py --responses eval/responses.mock.json --out eval/results/latest.json
```

The package contract tests reject a stale committed snapshot.

## Starter Workflow

1. Run or simulate one output per eval case.
2. Paste the outputs into a response file.
3. Record the skill observed in the run under `selected_skill` and the reviewer's
   label under `acceptability`. Leave fields blank when the evidence is missing.
4. Run the scorer.
5. Review the failures list before changing the skills.

## Feedback-Driven Workflow

Use the light eval harness as the durable end of the feedback loop:

1. Capture high-signal failures in `data/observations.jsonl` when the repo uses
   observer artifacts.
2. Turn recurring regressions or blockers into eval cases:

```bash
python scripts/observe_to_eval.py --observations data/observations.jsonl --merge eval/cases/light-skill-cases.json
```

3. Re-score the package after skill edits.
4. Rank the next skill fixes with:

```bash
python scripts/skill_feedback_loop.py --observations data/observations.jsonl --eval eval/results/latest.json --out docs/skill-improvement-report.md
```

The eval contribution to priority is `40 * (1 - average_score / 5)`. Adding
cases with the same average leaves this contribution unchanged; perfect eval
scores do not cancel priority from observed regressions or blockers.
