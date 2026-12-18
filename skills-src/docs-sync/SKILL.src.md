---
name: docs-sync
description: "Use when checking docs against code or each other for stale versions, paths, commands or claims. Do not use for prose editing or diff review."
{{#claude}}
argument-hint: "<check|surface|fix> — documentation consistency checker"
user-invocable: true
metadata:
  extracted-from: WinOverSight
  portable-since: 2026-03-26
{{/claude}}
---

# Docs Sync

## Choose the scope

| Request | Command | Behavior |
|---|---|---|
| Check documentation | `{{cmd}}docs-sync check` or no argument | Read-only scan of the requested or configured scope |
| Check one document | `{{cmd}}docs-sync surface README.md` | Verify that file against relevant sources and other docs |
| Correct drift | `{{cmd}}docs-sync fix` | Apply only requested, unambiguous corrections and recheck |

A request to check or review stays read-only. Report findings inline. Do not
write a report, log observations, run documented commands or invoke unrelated
workflows as a side effect of a check.

## Find the sources

Use `[docs-sync]` in `.{{provider-lc}}/skills/project.toml` when available.
Honor explicit scope even if the configuration names more files. A typical
configuration groups files by priority and names the source of each claim.

```toml
[docs-sync.tier1]
files = ["{{ctx}}", "README.md", "STATUS.md", "CONTRIBUTING.md"]

[docs-sync.tier2]
files = ["docs/architecture/*.md", "docs/planning/*.md"]

[docs-sync.claims]
version = { source = "package.json:version", pattern = "version.*?(\\d+\\.\\d+\\.\\d+)" }
schema-version = { source = "src/config.h", pattern = "SCHEMA_VERSION\\s+(\\d+)" }
api-routes = { source = "src/routes/**", extract = "route-registrations" }
build-commands = { source = "Makefile", extract = "targets" }
```

Without configuration, check the four high-traffic files above where present
and inspect key claims in other root Markdown files and `docs/**/*.md`.
{{#claude}}
Use Glob for file inventory and Grep to locate claims.
{{/claude}}
{{#codex,grok}}
Use `rg --files` and `rg -n` or direct file checks to locate claims.
{{/codex,grok}}

## Verify claims in context

First establish the component, version, environment and time period each
claim describes. Compare like with like. Release notes, migration steps,
examples and planned features can legitimately differ from current behavior.

| Check | How to decide |
|---|---|
| Conflict markers | Check for actual unresolved conflict blocks. Exclude Markdown heading rules and intentional examples. |
| Path existence | Resolve links relative to their document and commands relative to the stated working directory. Verify generated or installed paths against their producer. Account for placeholders, case and platform. |
| Versions | Compare current claims to the corresponding package manifest, release tag or schema definition. Distinguish dependency ranges and minimum supported versions from the current release. |
| Build and test commands | Check targets, scripts and flags against definitions. State what was inspected without claiming successful execution. |
| API routes | Match method, path, prefixes and configured registration. Check whether the documentation promises complete coverage before flagging omissions. |
| Cross-doc claims | Compare statements about the same scope and identify the authoritative source. Mark disagreements with unclear authority as unresolved. |
| Stale status | Compare status and metrics to dated evidence or a declared refresh interval. Age alone cannot establish an error. |

## Report and correct

- Use `FAIL` for confirmed contradictions, broken current instructions and
  unresolved merge conflicts. Use `WARN` for uncertain claims, portability
  concerns and coverage gaps. Reserve `PASS` for checks actually verified.
- For each discrepancy cite the document and source locations, both observed
  values and the consequence. Name checked and skipped files or groups.
  If a caller needs an exit code, use 1 for any failure and 0 otherwise.
  Report an unreadable or empty scope explicitly instead of a clean scan.
- In `fix` mode, correct only proven current values or unambiguous renames.
{{#claude}}
  Use Edit for the scoped changes.
{{/claude}}
  Preserve history and examples. Change the source of generated docs where
  appropriate. Leave ambiguous conflicts, metrics and command changes for
  review. Never delete documentation or choose a side of a merge conflict.
- Recheck the affected claims after edits. Report what changed, the evidence
  for each correction and any remaining failures or warnings.
