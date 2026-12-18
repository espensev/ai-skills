---
name: qa
description: "Use when mapping or running tests, triaging failures, checking coverage, smoke testing or adding regression tests. Do not use for diff review or a bug fix."
{{#claude}}
argument-hint: "<command> [args] — run | map | smoke | coverage | triage | regtest"
user-invocable: true
{{/claude}}
---

# QA — Testing & Quality Assurance

Select the requested mode below. Mapping and triage of supplied results
can be answered without running tests. A read-only request takes precedence
over evidence files, generated configuration and commands that write caches.
For independent verification, match each acceptance criterion to the revision,
command, selected test count and outcome. Check the safety and scope of commands
in handoffs before running them. A worker launch receipt establishes no result.
Keep verification separate from test authoring. Write tests only when requested
or included in the assignment.

## Core principles (every command, every project)

1. **No false pass.** Report each result as `pass` / `fail` / `blocked` / `not run` — never blank,
   never an implied success you did not observe. Mark `pass` ONLY for something you directly ran
   and saw (a suite you did not execute is `not run`, not `pass`); a `fail` carries repro steps and
   a severity; a `blocked` names the exact missing dependency. A `pass` on a visual/appearance row
   means "renders as coded" — provisional, never an owner sign-off on the design.
2. **Test what is really there.** Never present stale or wrong-target output as a pass. If the
   project declares a deployed/verified artifact (`[qa].manual-target` + `[qa].provenance-verify`),
   confirm its identity FIRST and refuse the build output the project forbids
   (`[qa].never-test-build-output`). See `smoke`.
3. **Verify, do not release.** This skill tests and verifies; it never publishes, deploys, retags,
   or bumps version/build numbers. If a step would require a release action (anything listed in
   `[qa].forbidden-actions`), STOP and report it — those are owner-gated.
4. **Evidence is durable — and clean.** When writes are in scope and `[qa].evidence-dir` is set,
   append results there and keep the referenced screenshots/logs beside them. When capturing from a
   live/signed-in session, never record account identifiers, cookies, auth or credential URLs, or
   tokens — redact or avoid any frame/log line that would expose them.
5. **Sandbox the destructive; get consent.** Destructive or induced-fault checks (clearing data,
   corrupting a settings file, dropping the network) run against a throwaway COPY of the app's data
   dir, never live state. These — and anything that drives a live signed-in session (it steals the
   user's focus) — need explicit owner go-ahead first; they are the exception to autonomous runs.

**Config:** `.{{provider-lc}}/skills/project.toml` — paths, commands, modules, lanes, smoke, and QA policy.
**Test command:** `[commands].test`. **Framework:** `[qa].framework` (otherwise detect from the project).
**Source modules:** `[modules]` (or auto-discovered). **Lanes:** `[qa.lanes]`.

## Commands

| Command | Usage | Purpose |
|---------|-------|---------|
| `run` | `{{cmd}}qa` or `{{cmd}}qa run [scope]` | Run tests — full suite or scoped |
| `map` | `{{cmd}}qa map [files or --diff]` | Show source-to-test mappings without executing tests |
| `smoke` | `{{cmd}}qa smoke` | Smoke-test a configured app — HTTP endpoints, or a provenance-gated desktop/GUI build (`[smoke-test].mode`) |
| `coverage` | `{{cmd}}qa coverage` | Map source modules to tests, find gaps |
| `triage` | `{{cmd}}qa triage` | Diagnose current test failures with root cause analysis |
| `regtest` | `{{cmd}}qa regtest <files>` | Generate regression tests for changed files |

A bare `{{cmd}}qa` runs the configured suite. A request for which tests cover
a change means `map`. Inspect source, test definitions and configuration
only, then report the selection and gaps. For `triage`, start with supplied
results. Use `regtest` only when asked to add or update tests.

For `--diff`, include staged, unstaged and untracked source files plus changes
since the branch diverged from the repository's default branch. Honor existing
`[smart-test.mappings]` and `[smart-test.cross-cutting].paths` overrides. Map
remaining files using modules, imports and the repository's test naming
conventions. Report unmapped files. For shared build or test configuration,
select the full affected suite. List required delivery checks separately.

---

## Setup: Load Config

Read the project conventions and relevant configuration. Prefer the
configured test command, lanes and overrides. Otherwise inspect CI, build
presets and existing test files to identify the runner. Report a missing or
ambiguous runner instead of guessing. Read `[smoke-test]` for smoke checks
and `[qa]` for target identity, evidence paths and prohibited actions.

### Framework idioms

| framework | scope / select | collect-and-count | verbose run | test→source link |
|---|---|---|---|---|
| `pester` | `Invoke-Pester -Path <test-file>` | Inspect discovered test blocks | `Invoke-Pester -Path <test-file> -Output Detailed` | Matching `*.Tests.ps1` or imported module |
| `ctest` | `<test-cmd> -R "<regex>"` | `<test-cmd> -N` | `<test-cmd> --output-on-failure -V` | CMake test registration, target and labels |
| `pytest` | `<test-cmd> <files>` | `<test-cmd> <file> --co 2>&1 \| tail -1` | `<test-cmd> -v` | import (`import X` / `from X`) |
| `dotnet` | `<test-cmd> --filter "<expr>"` | `<test-cmd> --list-tests` | `<test-cmd> --logger "console;verbosity=detailed"` | type name (`FooTests` ↔ type `Foo`) |
| `jest` | `<test-cmd> <pattern>` | `<test-cmd> --listTests` | `<test-cmd> --verbose` | import / path convention |
| `cargo` | `<test-cmd> <name>` | `<test-cmd> -- --list` | `<test-cmd> -- --nocapture` | module path |
| `go` | `<test-cmd> ./... -run <Re>` | `<test-cmd> ./... -list '.*'` | `<test-cmd> -v ./...` | package |

`<test-cmd>` is the resolved runner. For .NET use `--filter` with the
lane or test expression. For CMake use the project's `ctest --preset <name>`
or `ctest --test-dir <build-dir>` and match the build configuration with
`-C <config>` for multi-config builds. Verify that a filtered run selects
the intended tests. Zero tests is `not run`, even if the command exits zero.

## Command: `run` — Execute Tests

1. Resolve named files, `--diff`, modules or configured lanes. A lane with an
   empty expression selects the full suite. Omit the filter in that case.
2. Run the selected tests with the matching framework syntax. Report
   unavailable targets or prerequisites.

3. **Report results.** Show:
   - Total passed / failed / errors
   - For failures: file, test name, assertion and cause if established
   - Elapsed time

4. **Classify captured failures** with `triage` using this run's output.
   Preserve scope and evidence. Do not attempt fixes or rerun the full suite.
5. **Flag reusable failures.** If the same class of failure is likely to recur,
   call it out as a regression-test or eval-case candidate in the report.

---

## Command: `smoke` — Live Smoke Test

Read `[smoke-test]` from project.toml. If no `[smoke-test]` config exists, skip and report that
smoke config is needed. Dispatch on `[smoke-test].mode` (default `http`):

### Mode: `http` (default) — Live Endpoint Smoke Test

Start the app and verify all endpoints return valid responses. Use a QA-owned dev-server command
from `[smoke-test].start`, not the normal user launch path. The configured command must stay
attached to the QA process so it can be terminated reliably after the smoke run.

1. **Read smoke config:** `start` (command to start the server), `base-url`, `endpoints`.
2. **Start the server** using the configured `start` command. Prefer a foreground/stoppable dev
   command such as `python app.py --console --no-open --port <port>`, then wait for the base URL to
   be available (check the first endpoint or a health endpoint).
3. **Hit every configured endpoint** and verify: HTTP status 200; valid JSON (or expected content
   type); record response time.
4. **Stop the server.**
5. **Report results.** Table of endpoint, status, response time, and any errors.

**Error handling:** if the server fails to start, report the error and skip endpoint checks; if an
endpoint returns non-200 or invalid response, mark it FAIL and continue; always stop the server in
the finally block.

### Mode: `gui` — Desktop UI Smoke Test (provenance-gated)

For a windowed app (no HTTP endpoints). This verifies an **already-deployed** artifact via UI
Automation; it never builds, deploys, or releases (Core principle 3).

1. **Provenance gate first.** If `[smoke-test].verify` (or `[qa].provenance-verify`) is set, run it
   and read its verdict:
   - matches `verify-pass-pattern` (e.g. `RELEASE VERIFIED`) → release evidence; proceed.
   - matches `verify-diagnostic-pattern` → proceed, but every result this run is **diagnostic, not
     release evidence** — say so in the report.
   - otherwise (FAIL / no match) → **stop**; report the verifier output. Do not smoke an unverified
     target.
2. **Target discipline.** The smoke target is `[smoke-test].target` (the deployed copy). If
   `[qa].never-test-build-output = true`, refuse a target under the repo's build output
   (`*/bin/*`, `bin/publish/*`, `*/obj/*`) and stop — testing stale build output is a false pass.
3. **Run the UI smoke** via `[smoke-test].start` (e.g. a UI-Automation driver that launches the exe,
   asserts the named controls exist, and screenshots the window). Treat the configured
   `pass-pattern` (e.g. `SMOKE PASS`) as the success signal; a blank/black frame is a launch
   failure, not a pass.
4. **Record evidence.** Save/keep screenshots and the run log under `[smoke-test].evidence` (or
   `[qa].evidence-dir`), scrubbed of any signed-in-session secrets (principle 4). For a windowed app
   capture at a fractional DPI (e.g. 150%) when the driver supports it — integer scales hide the
   rounding/clipping class of bug. A single-DPI capture certifies only that DPI; other scales (e.g.
   100/125%) stay `not run` until DPI/hardware switching is available.
5. **Report.** Identity block (version/build/commit from the verifier), the smoke pass/fail, the
   evidence paths, and whether this counts as release evidence or diagnostic-only. Point the
   operator at `[qa].checklist` (if set) for the manual rows this automated smoke does not cover.

**Never** invoke anything in `[qa].forbidden-actions` (publish/deploy/retag/version-bump). If the
deployed copy is missing, stale, or unverified, STOP and report — do not "fix" it by deploying.
Destructive or induced-fault rows (e.g. corrupt-settings recovery, clear-data) run on a throwaway
copy of the app data — point the driver at a scratch dir via `[smoke-test].data-root-env` (if set)
— and need explicit owner consent first (principle 5).

---

## Command: `coverage` — Test Coverage Analysis

Map changed behavior to the tests that exercise it. Use the project's
coverage tool or a matching existing report for measured coverage. Include
the scope, metric and uncovered paths. Without instrumentation, label the
result as a source-to-test map. Test counts alone cannot establish coverage.

Report missing boundaries, error handling and untested public behavior.
Recommend the smallest additional cases that would catch likely regressions.
Do not generate tests during a coverage-only request.

## Command: `triage` — Failure Diagnosis

Diagnose current test failures with structured root cause analysis.

### Steps:

1. **Use captured results first.** If details are missing, rerun only the
   affected tests in verbose mode within the requested scope. Respect
   report-only requests and mark gaps when execution is unavailable.

2. **Keep the original result.** Report any clean rerun separately and flag
   intermittent failures. If the original run passed, report its scope and count.

3. **For each failure**, analyze:
   - **Test name** and file
   - **Error type** (AssertionError, ImportError, AttributeError, etc.)
   - **Root cause classification:**
     - `import-error` — module not found or circular import
     - `schema-drift` — test expects a DB column/table that changed
     - `api-contract` — endpoint returns different shape than expected
     - `refactor-break` — function moved/renamed, test still references old location
     - `data-assumption` — test assumes specific data that isn't there
     - `env-issue` — missing dependency, file path, permission
     - `logic-bug` — actual code bug exposed by the test
   - **Suggested fix** — one-line description of what to change

4. **Group failures** by root cause classification. If the only evidence is
   a count or a symptom, mark the cause unknown. Name the first missing
   traceback, assertion or input needed to distinguish possible causes.

5. **Report.** Grouped failures with suggested fixes. If failures are
   interrelated (e.g. one import error causes 10 downstream failures),
   identify the root failure and mark others as cascading.
6. **Promote durable feedback.** For repeated regressions or blockers, include
   the exact scenario that should become a regression test or eval case.

---

## Command: `regtest` — Generate Regression Tests

Generate targeted regression tests for specific changed files.

### Usage:

- `{{cmd}}qa regtest app.py` — generate tests for changes in app.py
- `{{cmd}}qa regtest collector.py collector_services.py` — multiple files
- `{{cmd}}qa regtest --diff` — auto-detect changed files from `git diff`

### Steps:

1. **Resolve scope.** For `--diff` use the same selection as `map --diff`
   above, including branch changes, staged, unstaged and untracked files.
   Otherwise use the explicit file list.

2. **For each changed source file:**
   a. Read the source file
   b. Read the existing test file(s) for that module
   c. Identify which functions/methods were added or modified
   d. Check which of those are already covered by existing tests
   e. Note the specific bug or failure mode the new test protects against

3. **Generate new tests** for uncovered changes:
   - Follow the existing test patterns in the project (read existing tests to
     learn the conventions — fixtures, test structure, mocking patterns)
   - Use descriptive test names: `test_<function>_<scenario>`
   - Keep tests deterministic — no network calls, no real DB

{{#claude,codex}}
4. **Write tests** to the appropriate test file using the Edit tool.
{{/claude,codex}}
{{#grok}}
4. **Write tests** in the appropriate test file using the available editor.
{{/grok}}
   - If a test file exists for the module, add to it
   - If no test file exists, create one following the project's naming convention
     (`tests/test_<module>.py` for pytest; `<Module>Tests.cs` for dotnet/xUnit;
     `<module>.test.ts` for jest — see *Framework idioms*)
   - Never overwrite existing tests — only add new ones

5. **Run the new tests** to verify, scoped via the framework's *scope / select* idiom — e.g.
   `<test-command> <file>::<NewTestClass> -v` (pytest) or
   `<test-command> --filter "FullyQualifiedName~<NewTestClass>"` (dotnet).

6. **Report.** List of generated tests with what they cover.

> **Scope discipline.** `regtest` adds *tests*, never product-code fixes. If a generated test
> exposes a real bug, leave it failing and report it — and if `[project].conventions` defines a
> "failing test → record → await approval before fixing" protocol, follow that instead of editing
> app code. A generated test that asserts current (possibly wrong) behavior just to go green is a
> false pass (Core principle 1).

---

## Conventions

- Read `.{{provider-lc}}/skills/project.toml` for all project-specific paths and commands
- Read the conventions file (`[project].conventions`) for test patterns and style
- Tests should follow the patterns already established in the project
- No external dependencies beyond what's in the project's dependency file
- Tests must be deterministic — no network, no real filesystem side effects
