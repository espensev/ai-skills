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
