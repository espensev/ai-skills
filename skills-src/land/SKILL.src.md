---
name: land
description: "Use when previewing a commit, committing scoped changes, pushing existing commits or delivering verified work. Do not use for diff review or test runs."
{{#claude}}
argument-hint: "<command> [args] — commit | split | preview | push"
user-invocable: true
{{/claude}}
---

# Land — Commit & Deliver

## Choose the delivery scope

Honor the user's requested endpoint and the repository's delivery policy.
A normal push within that scope does not require another confirmation.
A preview, local-only request or hold takes precedence.

| Request | Action | Stop after |
|---|---|---|
| Preview, suggest a commit, or show what would ship | `{{cmd}}land preview` | Proposed paths, message and blockers. Do not touch the index. |
| Commit only or keep local | `{{cmd}}land commit` or `split` | Verified local commit IDs. No push. |
| Push current branch or existing commits | `{{cmd}}land push` | Verified remote update. Leave staged and unstaged changes alone. |
| Land, ship or deliver changes | `commit` or `split`, then `push` | Verified delivery to the requested target. |

A bare `{{cmd}}land` means normal delivery of validated task changes. For an
ordinary commit request, follow any established automatic delivery policy.
Otherwise finish at the commit. Merge only when the delivery scope includes
it, the target is clear and required checks and reviews pass.

## Setup: Load Config

Before any command, load project configuration:

1. Read `.{{provider-lc}}/skills/project.toml`
2. Extract `[modules]` for file grouping in `split` mode
3. Extract `[ship]` section for project-specific exclusions and warnings:
   - `exclude-extra` — additional paths to never commit (beyond universal exclusions)
   - `warn` — files to stage but flag for review
4. Read `.gitignore` for additional exclusions

If no project.toml exists, use the universal exclusion list and auto-discover
file groups from the directory structure.

---

## Command: `commit` — Single Commit

Commit only approved paths and hunks. Preserve all unrelated work in place.

### Steps:

1. **Survey the working tree:**
   ```bash
   git status --short --branch
   git diff --stat HEAD
   ```

2. **Classify every file** into one of:

   | Category | Action | Examples |
   |---|---|---|
   | **ship** | Stage and commit | Source files, configs, docs |
   | **skip** | Do not stage | Temp files, build output, secrets, DB files |
   | **warn** | Stage but flag | Files from `[ship].warn` config |

   Apply the file classification below, including the project's `[ship]` rules.

3. **Check ownership before staging.** Compare `git diff --cached` and
   `git diff` separately, including any pre-staged work. Inspect untracked files.
   Exclude unrelated paths. For mixed ownership within a file, stop on that
   path and report the overlap. A path commit takes the entire working file,
   including unstaged edits. Never stash, reset or unstage someone else's work.

   For new approved files only, run `git --literal-pathspecs add -N -- <paths>`.
   Record the starting HEAD and save the following patch outside the checkout.
   Check every path and hunk against the validated changes before continuing.

   ```bash
   git --literal-pathspecs diff --binary HEAD -- <approved-paths>
   ```

4. **Draft the commit message.** Analyze the approved patch to determine:
   - **Type**: What kind of change (feature, refactor, fix, test, docs, chore)
   - **Scope**: Which area of the codebase
   - **Summary**: One-line description (under 72 chars)
   - **Body**: Bullet points of what changed and why

   Follow the project's existing commit style (from `git log`):
   ```
   <Summary line — what changed and why>

   - Bullet point details
   - Another detail
   ```

5. **Commit only these literal paths.** Recheck HEAD and the patch immediately
   before committing. Stop on drift. Leave unrelated staged entries in the index.

   ```bash
   git --literal-pathspecs commit --only -m "<message>" -- <approved-paths>
   ```

6. **Verify the actual commit.** Confirm the parent matches the starting HEAD.
   Compare the entire committed diff with the saved patch, including paths,
   modes and hunks. A diffstat alone cannot prove patch identity.
   Confirm unrelated index and working changes are intact.
   On any mismatch stop before pushing, preserve the state and report the drift.

   ```bash
   git diff --binary HEAD^ HEAD
   git status --short
   ```

---

## Command: `split` — Multiple Commits by Concern

Group changes by objective. Use the project's module map and commit style.
Keep a behavior change, its tests, documentation and generated outputs
together. Order independent commits by dependency and verify each using the
same ownership and patch checks as `commit`. Avoid empty commits. Use one
commit for a single concern and report the resulting IDs.

## Command: `preview` — Dry Run

Inspect the named patch or working tree without applying a patch, staging,
committing, fetching, pushing or changing files. Use
`git --no-optional-locks status --short` for a checkout. If only a patch is
available, assess that patch and report which repository checks remain
unverified. List included, excluded and warning paths with reasons, proposed
messages and blockers.

## Command: `push` — Push to Remote

1. Resolve the current branch, requested destination and upstream. Verify the
   remote tip for that branch. For an existing branch, check ancestry and
   inspect `git log --oneline <verified-remote-tip>..HEAD`. For a new branch,
   use a verified base and state that the destination will be created.
2. Show the remote, branch, outgoing commits and any unexpected changes.
   Stop on unrelated commits or ambiguous ownership. If the tips already
   match, report that the branch is current.
3. Push the verified HEAD to the selected destination with a normal,
   non-interactive push. Set upstream only when appropriate. Confirm the
   destination SHA matches the intended commit and report the result.

### Safety rules:
- **Never force-push** unless the user explicitly requests it
- **Push only to `origin`** when the clone also has an `upstream` remote;
  opening an upstream pull request needs an explicit request
- **Stop and preserve the local commit** if non-interactive authentication is
  unavailable or ownership/ancestry is ambiguous
- **Push existing commits only** in push mode. Do not stage files or create commits.

---

## File Classification

### Universal exclusions (never stage):
- `__pycache__/`, `*.pyc` — bytecode
- `.env`, `credentials.*`, `*.key`, `*.pem` — secrets
- `dist/`, `bin/`, `obj/` — build output
- `node_modules/` — dependencies
- `*.db`, `*.db-wal`, `*.db-shm` — database files
- `{{wt}}/` — agent worktrees
- Files in `.gitignore`

### Project-specific exclusions:
Read from `[ship].exclude-extra` in project.toml. These are paths specific to
the project that should never be committed (temp directories, local config, etc.).

### Warning files:
Read from `[ship].warn` in project.toml. These files will be staged but flagged
for the user to review (state files, tracker files, etc.).

### Everything else:
Apply the same ownership checks to source, configs, docs and tests.

---

## Conventions

- Follow the project's existing commit message style (check `git log`)
- Never skip git hooks (`--no-verify`)
- Never amend commits without explicit request
- Only include a co-author line if the project or user explicitly requires one
- Use literal paths only. Never pass directory globs or commit the entire index.
- Read the conventions file (`[project].conventions` in project.toml) for project style
