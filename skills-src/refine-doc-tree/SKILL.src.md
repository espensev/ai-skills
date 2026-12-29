---
name: refine-doc-tree
description: "Use when the user asks to refine, tidy or improve a whole folder of documents over time, such as a docs tree, a guides folder or a notes vault, or to resume that work. Runs one bounded pass per call: fixes what misleads readers now, records progress in a ledger and stops at the budget. Do not use for a single page (use refine-documents), for accuracy-only checks (use docs-sync) or for a rewrite of the whole tree in one run."
{{#claude}}
argument-hint: "<root> [light|normal|deep|survey] - improve a folder of documents one bounded pass"
user-invocable: true
{{/claude}}
---

# Refine doc tree

Make the tree a little more true, clear and connected on every run. This is a
habit, not a cleanup. Each pass spends a small budget, leaves the rest for the
next pass, and never leaves a page worse.

The budget is the point. A pass that tries to finish everything reads
shallowly, edits in haste and ends with half-checked pages. A bounded pass
reads the few pages it touches properly and ends verified. Progress compounds
because the ledger remembers what each pass did.

A pass runs when the user asks, on a cadence, or before a release. The ledger
at `<root>/.refine-doc-tree/ledger.tsv` carries progress between passes.

## Read the request

| Request | Command | Behavior |
|---|---|---|
| Improve the tree | `{{cmd}}refine-doc-tree <root>` | One pass; up to 8 pages read closely |
| Choose the budget | `{{cmd}}refine-doc-tree <root> light`, `normal` or `deep` | 4, 8 or 16 pages read closely |
| Report only | `{{cmd}}refine-doc-tree <root> survey` | Read the tree and the ledger, change nothing |
| Narrow the pass | "only `docs/guide/`", "links only" | Keep the rest of the tree untouched |

Take the root the user names. Without a root, survey the current directory
read-only and propose a root. A request to check, show or plan stays
read-only. When the user asks for the whole tree now, run passes back to back,
each with its own check and run line, and stop at the limit they named.

The budget counts pages read closely. Mechanical fixes across the tree (a
moved path, a missing index row) come first, are capped at 25 a pass and do
not count against it.

## What counts as a document

Markdown by default, plus `.mdx`, `.markdown`, `.rst` and `.adoc`. Pass other
extensions to the inventory script with `-Extensions`.

Leave alone: code and configuration, changelogs, vendored and generated pages
(edit their source), translated copies (their source page rules), sealed or
hold-marked files, and anything outside the root. To leave a folder out for
good, list its path in `<root>/.refine-doc-tree/ignore`.

## The pass

### 1. Read the rules of the tree

Read `{{ctx}}` and the other `{{ctx-other}}` when present, the docs guide,
CONTRIBUTING, a style guide and a decisions page. Note the writing rules, any
page size limit, the documented local doc check, and every hold. The rules of
the tree win over this skill when they conflict.

### 2. Survey without editing

Run the inventory. It reads every page once and prints one line per page with
its ledger state and cheap signals, most urgent first.

    pwsh -NoProfile -File <skill-dir>/scripts/inventory.ps1 -Root <root>

`<skill-dir>` is the folder this file lives in. Add `-Top 40` on a large tree.
The script needs PowerShell 7. Without it, gather the same columns with the
shell you have: `rg --files` for the pages, `git log -1 --format=%cs` for the
last commit, and a link search for the broken targets.

Then read the index pages (README, index, Home) to learn the structure the
tree intends. When the root is a folder inside a larger tree, `inbound` counts
only links from pages inside the root, so also read the pages outside it that
link in, such as the repository README. A survey request stops here and
reports the queue and the trend.

### 3. Choose the batch

Spend the budget in this order. Stop when it is spent, even when the queue
looks nearly done.

1. Mechanical fixes everywhere: broken relative links whose target moved or
   was renamed, and index rows missing for pages the index clearly lists by
   kind.
2. Pages changed since their last pass. Check the changed lines first.
3. Pages never refined: living guides and references first, the most read
   among them (linked from the index or from many pages, or carrying an open
   marker). Dated records such as reviews, finished plans and evaluations come
   last. They are closed history; a pass only confirms their links and facts.
4. Proposals the owner answered. Leave the rest; remind once.
5. Pages whose last pass is oldest.

### 4. Refine each page

Read the page, the pages it links to, and the pages that link to its sections.
Then make the smallest edit that removes each defect: a word before a
sentence, a sentence before a paragraph. Edit for defects you can name. Never
rewrite a page to taste.

- **True first.** Check commands, paths, flags and versions against the tree
  by reading. A fact you cannot point at a file, command or revision for
  becomes open or goes.
- **Lead with what holds now.** One claim per sentence. Plain words. The
  answer a reader needs, then the command or link that does the work.
- **Cut** introductions, repetition, narration, closed history that already
  has a Git citation (cite `git show <revision>:<path>` with the line range
  instead), filler such as "it is worth noting", empty endings, stock phrases
  ("leverage", "seamless", "plays a vital role", "not only ... but also"),
  and any sentence that would fit unchanged in another project's docs.
- **Keep** every incoming anchor (leave the old anchor on the section that
  replaced it), commands, paths, placeholders, warnings, limits, holds,
  exceptions and open questions. Keep the meaning, the tone and the strength
  of each hedge.
- **One name per thing.** Use the term the index and most pages use.
- **Contradictions.** Trace both pages to their sources. When the evidence
  decides, fix the losing page. When it does not, write a proposal and keep
  the stricter limit.
- **One job per page.** A page that teaches and also serves as reference gets
  a split proposal, not a split.
- **Nothing to fix is a result.** Mark the page passed.

By kind:

- **Guides.** Prerequisites and warnings before the affected step. Exact
  commands, paths, placeholders and expected results stay exact.
- **Plans and queues.** Completed work apart from open decisions. Owners,
  dependencies, blockers and next actions kept. Measured results apart from
  proposals.
- **Owner records.** Each ruling once, as it stands, with its anchor, UTC span,
  source, scope, conditions, exceptions and holds. No raw quotes.
- **Notes.** Keep the author's links and voice. Fix broken links and dead
  ends.

### 5. Check

- Run the tree's documented local doc check when it has one and no hold
  forbids it. Never start CI or a hosted job.
- Run the inventory again. Broken links and unlinked pages must not have
  grown.
- `git status --short` and `git diff --stat`: only the pages of this pass
  changed, and the owner's uncommitted files are untouched.
- Compare each rewritten page with its original. The same people can do the
  same things under the same conditions.

### 6. Record

Mark the pages of the batch and add the run line. The script writes the
ledger. Add and resolve proposals by editing its `proposal` lines.

    pwsh -NoProfile -File <skill-dir>/scripts/inventory.ps1 -Root <root> -Mark passed -Paths guide/setup.md,guide/cli.md
    pwsh -NoProfile -File <skill-dir>/scripts/inventory.ps1 -Root <root> -Mark touched -Paths README.md
    pwsh -NoProfile -File <skill-dir>/scripts/inventory.ps1 -Root <root> -Run "normal deep=5 clean=3 links=9 never=41->33 broken=9->0 proposals=2"

Statuses: `passed` (read closely), `touched` (a mechanical fix only; still
due for a close pass), `watch` (a defect stays that this skill cannot remove
alone), `skipped` (protected or out of scope), `keep` (the owner said leave
it).

The ledger stays out of Git unless the owner wants it versioned. In a Git
repository add `.refine-doc-tree/` to `.git/info/exclude`. When you work in a
lane worktree that will be removed, keep the ledger in the main checkout of
the tree instead: pass
`-Ledger <main-checkout>/<root>/.refine-doc-tree/ledger.tsv` on every call.

### 7. Report

```
Pass on docs/ (normal): 5 pages refined, 3 clean, 9 link fixes in 6 pages.
Changed: guide/setup.md: moved the warning before step 2 (warnings precede the step).
Trend: broken links 9 -> 0; pages never refined 41 -> 33; proposals open 2.
Needs you: P1 merge guide/old-api.md into guide/api.md (same procedure; api.md is indexed).
Next: guide/errors.md (changed); reference/flags.md (never refined, 14 links in).
Not landed: edits sit in the working tree.
```

Deliver by the delivery rules of the tree when the user asked to land the
pass. Otherwise leave the edits uncommitted and say so.

## Reading the signals

| Signal | Meaning | Usual fix |
|---|---|---|
| `broken` | A target moved, was renamed or never existed | Find it with `rg --files` or `git log --follow`; fix the path, or drop the link with its sentence |
| `inbound` 0 | No page inside the root reaches this page | Check the pages outside the root, then add the index row, link it from the nearest page, or propose removal |
| `changed` | Edited since its last pass | Check the changed lines first |
| `dirty` | Uncommitted owner changes on top of another state | Skip this pass and list it |
| `markers` | TODO, TBD, WIP: unfinished or abandoned intent | Settle it from evidence, or label it open with an owner |
| `never`, `touched` | No close pass yet | Takes turn 3 in the batch order |
| `watch`, `keep` | A decision or an owner hold is pending | Skip unless this pass answers it |

The same defect in three passes is a pattern. Write one proposal for the
rule, index change or check that would prevent it. Do not add a check
yourself.

## Proposals

A proposal is a decision the owner owes: merge, split, rename or delete a
page, settle a contradiction, add a rule. One line each:

    proposal	P1	merge	guide/old-api.md	into guide/api.md	Same procedure in both pages; api.md is indexed.	2026-12-29	open

Never merge, split, rename or delete a page in a pass unless the user asked
for it in that pass. Those are the owner's words and the owner's structure.
