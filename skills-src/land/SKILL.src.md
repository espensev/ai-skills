---
name: land
description: "Use when the user asks to commit, land, package, or push changes, or when validated repository work reaches its delivery phase. Stages only validated files, groups multi-file changes into focused commits, drafts commit messages, excludes temp and sensitive files, and normally pushes the current branch without a second confirmation. Do not use to run tests first (use qa) or to review a diff (use review)."
{{#claude}}
argument-hint: "<command> [args] — commit | split | preview | push"
user-invocable: true
{{/claude}}
---

# Land — Commit & Deliver

You package validated work into clean git commits. You handle staging, commit
message drafting, file grouping, and exclusion of files that should not be
committed.

**All commands run to completion autonomously, including a normal push. The
original implementation or delivery request is the authorization; do not ask
for a second confirmation.**

**Config:** `.{{provider-lc}}/skills/project.toml` — project-specific paths, commands, modules

## Commands

| Command | Usage | Purpose |
|---------|-------|---------|
| `commit` | `{{cmd}}land` or `{{cmd}}land commit` | Commit validated task changes as one commit |
| `split` | `{{cmd}}land split` | Group changes by concern and create multiple commits |
| `preview` | `{{cmd}}land preview` | Dry-run: show what would be committed without doing it |
| `push` | `{{cmd}}land push` | Push current branch to remote without a second prompt |

Default to `commit` if no command given. When this skill is selected from an
ordinary request rather than by name, map the request to a command: "commit"
or "land" maps to `commit` (`split` when the changes span several concerns);
"push", "ship", or "deliver" maps to `commit` followed by `push`; "what would
be committed" maps to `preview`.

Complete authorized repository work through verification, commit, and normal
push. Merge the branch or PR when needed for delivery after required checks and
reviews pass and the target is clear. A commit step is not the end of delivery
unless the user explicitly requested commit-only work. Honor explicit holds and
read-only requests; preserve unrelated changes and report genuine blockers.

---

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
   git status --short
   git diff --stat HEAD
   ```

2. **Classify every file** into one of:

   | Category | Action | Examples |
   |---|---|---|
   | **ship** | Stage and commit | Source files, configs, docs |
   | **skip** | Do not stage | Temp files, build output, secrets, DB files |
   | **warn** | Stage but flag | Files from `[ship].warn` config |

   **Universal exclusions** (never commit, any project):
   - `__pycache__/`, `*.pyc` — Python bytecode
   - `.env`, `credentials.*`, `*.key`, `*.pem` — secrets
   - `node_modules/` — JS dependencies
   - `dist/`, `bin/`, `obj/` — build output
   - `*.db`, `*.db-wal`, `*.db-shm` — database files
   - Files matched by `.gitignore`

   **Project-specific exclusions** from `[ship].exclude-extra` in project.toml.

   **Warning files** from `[ship].warn` in project.toml.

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
   modes and hunks. Confirm unrelated index and working changes are intact.
   On any mismatch stop before pushing, preserve the state and report the drift.

   ```bash
   git diff --binary HEAD^ HEAD
   git status --short
   ```

---

## Command: `split` — Multiple Commits by Concern

Group changes into logical commits, one per concern area.

### Steps:

1. **Survey** the working tree (same as `commit` step 1).

2. **Classify files into groups.** Use `[modules]` from project.toml if
   available — each module category becomes a commit group. If no module
   config exists, infer groups from directory structure:

   | Heuristic | Group Name |
   |---|---|
   | Root-level source files | `core` |
   | `tests/` directory | `tests` |
   | `docs/`, `*.md` in root | `docs` |
   | `scripts/` directory | `scripts` |
   | Config files (`.gitignore`, `requirements.txt`, etc.) | `infra` |
   | Other directories | Use directory name as group |

   If a file could belong to multiple groups, assign it to the one where it
   has the most impact. Prefer smaller, focused commits over large mixed ones.

3. **For each group** (in dependency order — infra first, state last):
   a. Apply the ownership checks in `commit` to this group
   b. Draft a commit message specific to that group
   c. Commit and verify as in `commit` steps 5–6 before the next group

4. **Report** the full list of commits created:
   ```bash
   git log --oneline -N
   ```

### Group ordering:

Commit in this order so each commit builds on the previous:
1. `infra` — config, dependencies
2. Core source files (backend, libraries)
3. API / routing layer
4. Frontend / UI
5. Scripts / tooling
6. Tests
7. Documentation
8. Agent specs (if present)
9. State/tracker files (always last)

### Edge cases:

- If a group has only 1 trivial file, merge it into the nearest related group
- If all changes are in one group, fall back to a single commit (same as `commit`)
- Never create empty commits

---

## Command: `preview` — Dry Run

Show what would be committed without making any changes.

### Steps:

1. **Survey** the working tree.

2. **Classify** all files (ship / skip / warn).

3. **If `split` mode would apply**, show the proposed groups and commit messages.

4. **Report:**
   - Files to commit (with group assignments if splitting)
   - Files to skip (with reason)
   - Files to warn about
   - Proposed commit message(s)
   - Any issues (uncommitted secrets, large files, etc.)

Do not stage, commit, or modify anything.

---

## Command: `push` — Push to Remote

Push the current branch to the remote. A normal push is part of delivery and
does not require another confirmation.

### Steps:

1. **Detect the default branch and check remote status:**
   ```bash
   git remote -v
   BASE=$(git symbolic-ref refs/remotes/origin/HEAD 2>/dev/null | sed 's|refs/remotes/origin/||') || BASE="main"
   git rev-list --count "origin/$BASE..HEAD" 2>/dev/null
   ```

2. **Show what would be pushed:**
   ```bash
   git log --oneline "origin/$BASE..HEAD"
   ```

3. **Validate the delivery boundary** before pushing. Show:
   - Number of commits
   - Branch name
   - Remote name
   - Any force-push risk

4. **Push normally** using existing non-interactive authentication:
   ```bash
   git push -u origin <branch>
   ```

5. **Report** the push result.

### Safety rules:
- **Never force-push** unless the user explicitly requests it
- **Do not request another confirmation** for a normal push, including the
  current default branch when repository rules allow it
- **Always show** what will be pushed before doing it
- **Push only to `origin`** when the clone also has an `upstream` remote;
  opening an upstream pull request needs an explicit request
- **Stop and preserve the local commit** if non-interactive authentication is
  unavailable or ownership/ancestry is ambiguous
- **Never include unrelated dirty files**; stage only validated files owned by
  the task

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
