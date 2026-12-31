---
name: refine-doc-tree
description: "Use when the user asks to refine, tidy or improve a whole folder of documents over time, such as a docs tree, a guides folder or a notes vault, or to resume that work, or to see what the passes changed. Runs one bounded pass per call: fixes what misleads readers now, cuts what no reader needs, records progress in a ledger and stops at the budget. Do not use for a single page (use refine-documents), for accuracy-only checks (use docs-sync) or for a rewrite of the whole tree in one run."
{{#claude}}
argument-hint: "<root> [light|normal|deep|survey|runs] - improve a folder of documents one bounded pass"
user-invocable: true
{{/claude}}
---

# Refine doc tree

Leave the tree easier to trust, to navigate and to maintain on every run.
Cutting what no reader needs counts for more than rewording what stays. This
is a habit, not a cleanup. Each pass spends a small budget, leaves the rest for
the next pass, and never leaves a page worse.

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
| Show the edits | `{{cmd}}refine-doc-tree <root> runs` | What each pass changed and how many lines; totals and open proposals; changes nothing |
| Narrow the pass | "only `docs/guide/`", "links only" | Keep the rest of the tree untouched |
| Allow a merge | "merge duplicates", "one merge a pass" | Merge within the limit named; without one, propose |

Take the root the user names. Without a root, survey the current directory
read-only and propose a root. A request to check, show or plan stays
read-only. When the user asks for the whole tree now, run passes back to back,
each with its own check and run line, and stop at the limit they named.

The budget counts pages read closely. A page whose changed lines you check
uses one read, and a merge uses two. Mechanical fixes across the tree (a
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

Read the ledger as well: the inventory prints no `due` lines, pass dates or
proposals. A page is due when one of these holds:

- A proposal the owner accepted names it.
- It has a broken link, or it is `changed`.
- It is `never` or `touched`, and no `due` line gives it a later date.
- Its `due` line is dated today or earlier.

An accepted proposal that names no page still calls for a pass. A `dirty`
page is never due, and the pass leaves it alone. When you work in a lane,
take `dirty` from the survey of the main checkout: the lane does not show it.
A page that shows `watch`, `keep` or `skipped` is due only for the first
reason. So is a `changed` page whose ledger row says `keep` or `skipped`: the
owner's hold stands. A `passed` page comes due by age only through its `due`
line. When nothing is due, a pass that runs on a cadence stops here and says
so.

### 3. Choose the batch

Spend the budget in this order. Stop when it is spent, even when the queue
looks nearly done.

1. Mechanical fixes everywhere: broken relative links whose target moved or
   was renamed, and index rows missing for pages the index clearly lists by
   kind. Leave `dirty`, `keep`, `skipped`, sealed and hold-marked pages alone
   and report their broken links.
2. Proposals the owner accepted, before other close reads. One that a
   per-pass limit stops waits for the next pass. One that a lasting rule
   forbids becomes `blocked`: add the reason and report it. Leave the open
   ones; remind once.
3. Pages changed since their last pass. Read what changed since the ledger
   date, not the whole page; in Git,
   `git log -p --first-parent --diff-merges=first-parent --since="<date> 00:00" -- <page>`.
   If that shows nothing, read the whole page. A changed page whose `due`
   date has come gets the close read instead. While other pages are due,
   give these at most half the budget, so the pass still reaches pages nobody
   is working on.
4. Pages whose `due` date has come, then pages never refined. Take first the
   page where the most can go: the oldest content, then the longest page,
   then the most read (linked from the index or from many pages, or carrying
   an open marker).
5. Pages whose last pass is oldest, only when the user asked for this pass.

A closed record waits for its age. A review, a finished plan or an evaluation
younger than six months gets no close read: the inventory has checked its
links, and there is nothing to condense yet. Give it a `due` line for the day
it turns six months old (see Record) and move on. Judge by the path, the title
and the first screen. In doubt, the page is living.

### 4. Refine each page

Read the page, the pages it links to, and the pages that link to its sections.
Then make the smallest edit that removes each defect: a word before a
sentence, a sentence before a paragraph. Edit for defects you can name. Never
rewrite a page to taste.

Every edit must leave the tree easier to trust, to navigate or to maintain.
Better wording alone is no reason to edit. Improve the wording only of lines
you already change. A change you are unsure of becomes a proposal, not an
edit.

- **True first.** Check commands, paths, flags and versions against the tree
  by reading. A fact you cannot point at a file, command or revision for
  becomes open, or a proposal to remove it. Never cut a claim only because
  you could not check it. Start with the errors that change what a reader
  would do.
- **Lead with what holds now.** One claim per sentence. Plain words. The
  answer a reader needs, then the command or link that does the work.
- **Cut** what no reader needs: introductions, repetition, narration,
  superseded instructions that still read as current, filler such as "it is
  worth noting", empty endings, stock phrases ("leverage", "seamless", "plays
  a vital role", "not only ... but also"), and any sentence that would fit
  unchanged in another project's docs. Cut history only as its age allows
  (see Condense history by age).
- **Say it once.** Where two pages give the same guidance, keep it in the
  page the index and most links favour, and link to it from the other.
- **Keep** every incoming anchor (leave the old anchor on the section that
  replaced it), commands, paths, placeholders, warnings, limits, holds,
  exceptions and open questions. Keep the reason behind each decision in
  force. Keep the meaning, the tone and the strength of each hedge.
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

#### Condense history by age

History is what happened: completed steps, trials, measurements, superseded
versions and dated notes. Age each entry on its own, in calendar months, from
the most specific date it carries: in the entry, its heading, the page title
or the filename. Fall back to the page's `lastcommit`.

| Age | Treatment |
|---|---|
| Under 6 months | Keep the detail. Fix only what misleads. |
| 6 months to under 18 | Keep outcomes, decisions in force and open items. Reduce completed steps, trials, measurements and superseded versions to one line each. |
| 18 months or over | Keep purpose, outcome and lasting effect. Consider merging related records. |

Age never justifies a change to what holds now: procedures, commands, paths,
flags, values, limits, warnings, holds, exceptions, owners, rulings and open
questions. Keep every heading that something links to.

For the detail you drop, leave one recovery line in the page. Cite the
revision before your edit and the path the page had then, from the repository
root:

    Full text through <content-date>: git show <revision>:<path>

A page holds one recovery line for each original path. When it already has
one, replace it: the revision you now cite still carries the older line.

Without Git, do not condense: nothing would keep the full text. Closed
records then come last, and a pass only confirms their links and facts.

#### Merge two pages

A merge needs permission: the user asked for it in this pass, a standing
instruction allows it and names its limit (such as one merge a pass), or the
owner accepted the proposal. Without one of these, write a proposal. Every
other limit of the pass still holds.

Merge the same procedure told twice, or like records on one subject. Leave
out a page that is sealed, hold-marked, `keep`, `watch` or `skipped`, or that
carries an open marker (`TODO`, `TBD`, `WIP`).

Before you edit either page, search the whole repository for the page you
would remove and for its anchors (`git grep`). Stop at a proposal when a link
to it comes from outside the root, when three or more pages link to it, when
the evidence does not show which text holds now, or when the merge would edit
a page that is `dirty`, `keep`, `skipped`, sealed or hold-marked.

Keep the page the index and most links favour. Fold in the guidance that
holds now and that only the other page has, and the history its age keeps.
Drop superseded guidance. Point every link and anchor at the surviving page,
fix the index, and cite the removed page in a recovery line.

### 5. Check

- Run the tree's documented local doc check when it has one and no hold
  forbids it. Never start CI or a hosted job.
- Run the inventory again and compare it with the survey page by page, not
  only in total. No page may gain a broken link or lose its last link in.
- The inventory does not check anchors. Search for every anchor you wrote and
  every heading you renamed, moved or removed (`git grep`), and confirm that
  each use still lands.
- `git status --short` and `git diff --stat`: only the pages of this pass
  changed, and the owner's uncommitted files are untouched.
- Add up the `lines` column before and after. When the tree grew, the report
  says what the added lines give a reader.
- Compare each rewritten page with its original. The same people can do the
  same things under the same conditions.

### 6. Record

Mark the pages of the batch and add the run line. The script writes the
ledger. Add and resolve `proposal` and `due` lines by editing it.

    pwsh -NoProfile -File <skill-dir>/scripts/inventory.ps1 -Root <root> -Mark passed -Paths guide/setup.md,guide/cli.md
    pwsh -NoProfile -File <skill-dir>/scripts/inventory.ps1 -Root <root> -Mark touched -Paths README.md
    pwsh -NoProfile -File <skill-dir>/scripts/inventory.ps1 -Root <root> -Run "normal deep=5 clean=3 links=9 never=41->33 broken=9->0 lines=5210->4890 condensed=1 proposals=2"

Statuses: `passed` (read closely), `touched` (a mechanical fix only; still
due for a close pass), `watch` (a defect stays that this skill cannot remove
alone), `skipped` (protected or out of scope), `keep` (the owner said leave
it).

Record what landed, not what you meant to do:

- Mark a page after its edits are delivered, or after a pass that checked it
  and changed nothing. Edits that did not land leave the page due.
- A link or index fix is no review. If the survey showed the page `changed`,
  leave it so. If it showed `never`, mark it `touched`. Otherwise mark it
  again with the status it showed: your own fix must not make a reviewed
  page due.
- The owner's marks stand: `keep`, `watch` and each answer to a proposal. A
  pass sets a proposal only to `done`, once its change is delivered, or to
  `blocked`. A `changed` page may still be `keep` or `skipped` in its ledger
  row. Read the row before you edit the page; leave such a page alone and
  mark it again with that status.

A `due` line sets the day of a page's next close read for age. Its fields are
`due`, the date and the page path, separated by tabs:

    due	2027-06-30	guide/history.md

Keep one line a page. A waiting record gets its line when you find it. A page
you read closely gets its line when you mark it, not before: the day its
remaining history next turns 6 or 18 months old, and no sooner than three
months from today, so that entries mature in batches. Delete the line when no
history in the page will age further, and when the page goes. When the lines
you checked in a changed page add dated history, set its line too, keeping an
earlier date it already has.

The run line counts what the pass did, in `name=value` pairs after the budget
name. Add `lines=<before>-><after>` for the tree, `condensed=<pages>`,
`merged=<removed>-><surviving>` for a merge, and last how the pass was
delivered, such as `PR=<number>` or `PR=none`.

The ledger stays out of Git unless the owner wants it versioned. In a Git
repository add `.refine-doc-tree/` to `.git/info/exclude`. When you work in a
lane worktree that will be removed, keep the ledger in the main checkout of
the tree instead: pass
`-Ledger <main-checkout>/<root>/.refine-doc-tree/ledger.tsv` on every call.
Mark from the lane after delivery. The ledger then holds the text you
reviewed, and a page someone else changed meanwhile shows as `changed`.

### 7. Report

```
Pass on docs/ (normal): 5 pages refined, 3 clean, 9 link fixes in 6 pages.
Changed: guide/setup.md: moved the warning before step 2 (warnings precede the step).
Condensed: records/2026-03-trial.md 412 -> 38 lines (9 months old).
Trend: lines 5210 -> 4890; broken links 9 -> 0; pages never refined 41 -> 33; proposals open 2.
All passes: 12 so far, 30 pages, +210 -> -180 lines.
Needs you: P1 merge guide/old-api.md into guide/api.md (same procedure; api.md is indexed).
Next: guide/errors.md (changed); reference/flags.md (never refined, 14 links in).
Not landed: edits sit in the working tree.
```

The `All passes` line is the summary of `inventory.ps1 -Runs` (see Show the
edits), read after the run line is written.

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
| `never`, `touched` | No close pass yet | Takes turn 4 in the batch order, or waits for its `due` date |
| `watch`, `keep` | A decision or an owner hold is pending | Skip unless this pass answers it |

The same defect in three passes is a pattern. Write one proposal for the
rule, index change or check that would prevent it. Do not add a check
yourself.

## Proposals

A proposal is a decision the owner owes: merge, split, rename or delete a
page, settle a contradiction, add a rule. One line each:

    proposal	P1	merge	guide/old-api.md	into guide/api.md	Same procedure in both pages; api.md is indexed.	2026-12-29	open

The last field is the state: `open`, then `accepted` or `declined` when the
owner answers. A pass sets `done` once it has delivered an accepted proposal,
or `blocked` when a lasting rule forbids it.

Each proposal is work for the owner, so keep the list short:

- Write it so the owner can answer yes or no.
- Read the list first. Never repeat a proposal that is open, declined or
  blocked.
- Keep at most five open. When five are open, add none, and name in the
  report what you held back.

Never split, rename or delete a page in a pass unless the user asked for it
in that pass or the owner accepted the proposal. A merge follows Merge two
pages. Those are the owner's words and the owner's structure.

## Show the edits

A request to see what the passes changed, how much they edited or what they
cost is read-only. Run the inventory with `-Runs`:

    pwsh -NoProfile -File <skill-dir>/scripts/inventory.ps1 -Root <root> -Runs [-Since 2026-01-01]

One line per pass: its date, budget, pages read, the pages it changed and the
lines it added and removed, counted from the commit that merged its pull
request. A page is what the inventory counts as a page: an asset or an ignored
page is not counted. Then one line per page: the passes that touched it, the
lines in and out, the first and the last date. Then the proposals, and one
summary line with the totals, the tree's pages and lines now, and its size at
the first and the last pass that recorded it. A pass with `PR=none` changed
nothing. A pass whose pull request Git cannot find or read, or whose run line
names none, leaves its counts empty. A merge that touched nothing in the tree
is not a pass of it. Without Git, only the run lines are listed. `-Since`
starts the list at that day.

Lead with the totals, then the pages with the most change, then the open
proposals the owner owes. Link each pass to its pull request. Do not start a
pass from this request.
