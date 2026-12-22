# Compress Pass — Clean a Memory Store

Procedure for "reduce the memories, cut dead words, remove redundant/old
entries, filter out false or irrelevant info". Run as
`/memory-management compress`, or as the second half of a bare
`/memory-management` invocation. Proven 2026-08-25 on a 28-file store:
28 → 15 files, 54.5k → 31.7k chars, index 45 → 23 lines, zero facts lost.

## 0. Ground rules

- **Back up first**: copy the whole memory directory to a scratch location
  before touching anything. Every deletion below is only safe because this
  exists.
- **Write bodies with `Write`/`Edit`, never Bash heredocs.** Memory bodies are
  full of Windows paths; heredocs decode backslashes into control bytes and
  the file looks fine in the tool result while corrupt on disk. Any helper
  script goes in a *file* and builds backslashes as `chr(92)`.
- **Verify drift before writing.** Any fact that can change — a PR state, a
  hook's shape, whether a doc still exists — gets checked live. In the proven
  run, 3 of 3 checked facts had drifted and changed the plan (a tombstone, a
  closed action item, a deleted doc that had to stay in memory).
- **An empty search is unproven.** Before declaring anything "gone", re-run
  the same search against a file you know exists. On Windows Git Bash a bare
  drive letter (`find D: ...`) errors to stderr and reads exactly like "no
  matches"; `grep` BRE with escaped backslashes silently misses path literals
  that `grep -F` finds.
- **Confirm first** for any change with machine scope `remote` or `unknown`,
  deletion of an entry whose subject you cannot verify live, or restructuring
  the whole store. These exceptions take precedence over the actions below.
  Report pending corrections inline.
- **After backup**, the remaining safe changes need no further confirmation.
  Cut filler, remove duplicates of always-loaded context and verified obsolete
  retirement notes, correct false claims verified this run and rebuild the index.

## 1. Inventory

```
wc -c -l *.md | sort -rn
```

Read every topic file once. For each, note in one line: type, what it
duplicates, whether its subject still exists.

## 2. Classify — in this order, biggest win first

| Class | Test | Action |
|---|---|---|
| **Duplicate of always-loaded context** | The rule already appears verbatim in `CLAUDE.md` / AGENTS.md | Delete the rule text; keep only what the summary drops (verbatim quotes, worked examples, the Why). Merge all such files into one. |
| **False or drifted claim** | The memory asserts current state that live verification contradicts | Flag unsafe guidance immediately. Cite the check and correct or supersede the entry when authorized. |
| **Irrelevant** | No imaginable future question from this project reaches it: one-off trivia, another project's fact, transient state long past | Delete, or move it to the store it belongs to. |
| **Retirement note (tombstone)** | Check the current subject, its replacement and remaining references. | Keep a useful redirect or warning. Delete only after verifying the subject is retired and the note no longer prevents a mistake. |
| **Same trap, split across files** | Two files a future question would want together (both about one tool's state, both about one sync service) | Merge into one file named for the *scenario*, not the incident. |
| **Answered action item** | "Check whether X needs fixing" and X is already fixed | Compress to a one-line confirmation with the verify date. |
| **Stale pointer** | Names a path/doc that no longer exists | Repoint to the surviving surface, or if none survives, say so explicitly so nobody hunts. |
| **Dense** | Mostly literal values, registry keys, fingerprints, recipes | Leave alone. This is the floor. |

Do **not** compress index descriptions to save space — that is the last
resort in the slimming order (SKILL.md §5) and self-harms recall.

## 3. Rewrite the survivors

Per file, one pass:

- Kill narration ("On <date> I discovered that…", "it turned out…") — keep the
  date only if it dates a still-relevant fact.
- One statement per trap. If the body and the **How to apply** say the same
  thing, keep the one with the recipe.
- Bold-lead each paragraph with its conclusion so a skim finds the answer.
- Keep every literal: path, GUID, fingerprint, registry key, command, error
  string, byte count. These are why the file exists.
- `feedback` files keep a **Why** and a reuse trigger.
- Filename = `name:` slug; rename when a merge changes the subject.

## 4. Rebuild the index

- Crown entries (≤160 chars, "read before X") first, no group header.
- Follow SKILL.md §7. Keep fewer than 15 entries flat, use 3–5 groups at
  15–25 entries and freeze the groups above 25.
- Link every file. Use scenario keywords and a conclusion for each entry.
  For less common topics, use the aggregate lines in SKILL.md §5.
- Short labels, never the filename twice.

## 5. Verify — all of these, every time

For a global install, set `memory_dir` to the memory folder being checked.
For other layouts, see the audit tool section in `SKILL.md`.

```bash
skills_root="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/skills"
audit="$skills_root/scripts/memory_audit.py"
verify="$skills_root/memory-management/scripts/verify_memory.py"
[ -f "$audit" ] || audit="$HOME/.claude/skills/scripts/memory_audit.py"
[ -f "$verify" ] || verify="$HOME/.claude/skills/memory-management/scripts/verify_memory.py"
python "$verify" "${memory_dir:?Set memory_dir first}"
python "$audit" --dir "$memory_dir"
```

Read the compliance report even when the audit exits successfully. Require zero
control bytes below 0x20 (tab/CR/LF excepted), zero dangling `[[wikilinks]]`,
every topic file indexed, every index link resolves, `feedback` has a Why,
index under budget, audit exit 0. Compare any soft stale-path flag **count**
before and after — an unchanged count is evidence no compression dropped or
added a path.

## 6. Report

Before/after table (files, chars, index lines/chars/UTF-8 bytes), the merge list, the
deletions, every false claim fixed (with the live check that proved it), the
irrelevant entries removed, and every drift found. Be explicit that only
`MEMORY.md` is session-loaded, so topic-file shrink is a per-recall win, not
session speed.

## Known stopping point

When every remaining file fails the "Dense" test above — literal values and
recipes with no narration left — stop. Further cuts trade recipes for tokens.
