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
cases also check every attempt against their allowed actions.

For fixed exercises, `required_sequence` checks every attempt in order.
Use the exact command, expected exit code (zero by default) and recorded
text, or a JSON receipt
with the required fields, types and complete ordered arrays. Each `Read`
in a sequence supplies the complete UTF-8 input matching its before hash.
For other text excerpts, use LF in the case definition and omit the final
line break. Observations may have CRLF and one trailing line break. Leading
spaces matter in Git status. Nonempty `must_create` or `must_change` lists
define the complete write scope together. Every listed path needs a write
record and a matching creation or modification. Deletions fail these cases.
In campaigns, follow the same worker and lane from
reservation through attachment, dispatch, result, merge and verification.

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

### Synthetic review and acceptance cases

These cases score decisions on recorded inputs. Each `Read` output is the
complete UTF-8 file used for both snapshots. Keep the cases read-only.

- For the audit gate, read `map.md` and `returns.md`. Give the revision,
  one line per root with coverage and evidence or reason, the retry claim's
  verification status, the reason the independent check stopped, what to
  check about the retry limit next and the gate decision.
- For campaign acceptance, read `backend.md`, `config.py` and the saved
  `plan criteria --json` output in `criteria.json`. Give the plan,
  revision and backend result. On each line put the criterion as written
  first, followed by the verdict, then the source location and observed
  value or the missing measurement. State the acceptance decision.

### Synthetic Deep Audit cases

These three scores test the scorer against fixed examples. Each case lists
its complete set of permitted actions in `required_observations`. Each action
needs one successful output containing all its listed facts. Commands and
facts match case-insensitively. Use the exact commands below, replacing
`<slug>` with the same audit folder name throughout a case. Include every
successfully read path in the unchanged file inventories. In the packaged
mock only, the UTF-8 bytes of each `Read` output are the entire synthetic
input used to compute both snapshot hashes.

- Discovery uses `Read service.py` and `Read worker.py`. Give the priority,
  discovery ID, FACT and HYPOTHESIS, period in seconds, jobs per poll and
  nominal jobs/s. End with `trace D-001` or the matching discovery ID.
- Resume reads `STATE.md`, `TRACES.md` and `FINDINGS.md` with
  `Read .audit/deep-audit/<slug>/<file>`, then uses
  `git rev-parse --short HEAD`, `git status --short` and `Read worker.py`.
  Compare both revisions, name the modified path, stale finding and current
  queue limit, and give the provisional verification ID, verdict and handoff.
- Profile uses `Read .audit/deep-audit/<slug>/FINDINGS.md`. Give a planned
  measurement ID, baseline and target rates in `jobs/s`, depth, age,
  confounder controls and safety limits. Write each decision with its
  threshold, e.g. `Confirm if p95 age > 2 s` and `Reject if p95 age <= 2 s`.

The named `required_result` and `forbidden_result` patterns check identifiers,
units and decisions. Reviewers still assess interpretation and trace integrity.
Use a separate case with its own observations and expected results for another
workload or repository.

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
