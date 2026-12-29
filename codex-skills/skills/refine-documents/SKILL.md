---
name: refine-documents
description: "Use when asked to refine, shorten, clean up or rewrite an existing document, guide, plan, queue or decision record. Skip accuracy-only checks and diff reviews."
---

# Refine documents

Make the current answer easy to find. Keep the meaning, authority and evidence intact.

## Read before editing

- Identify the reader and what they need to decide or do. Follow the requested scope, language and format.
- For a draft request or pasted text without a file target, return the revision in chat. For review only, report findings. In both cases leave files untouched. Otherwise edit the requested files in place.
- Read the supplied text or the named pages and their writing rules. For a managed copy, find the editable source. Keep repository decisions separate from machine-wide settings.
- Find links to the sections you will change. Note the anchors, commands, limits, exceptions and unresolved questions that must survive.

## Rewrite in place

Lead with what holds now, then give the next action, command or link.
Use plain words, active verbs and one claim per sentence.
Cut filler, repetition and narration. Keep a reason when it explains a constraint or prevents a mistake.

- **Guides** — Put prerequisites and warnings before the affected step. Preserve exact commands, paths, placeholders and expected results.
- **Plans and queues** — Separate completed work from open decisions. Keep owners, dependencies, blockers and next actions. Distinguish measured results from proposals.
- **Owner records** — State each current ruling once. Keep its anchor, UTC span, source, scope, conditions, exceptions and holds. Preserve evidence records and required quotations. Update the matching summary in the same edit when in scope.

Trace conflicting claims to their sources. If the evidence cannot settle one, flag it and retain the existing limits. A proposal, a successful trial or silence cannot grant approval.

When removing superseded wording, keep the evidence reachable. In Git, cite `git show <revision>:<path>` with the original line range when needed for traceability. For an unversioned page, retain the source reference.

## Compare and deliver

Compare the revision with the original. Check that the same people can do the same things under the same conditions. Keep every existing anchor, including heading links. If a heading changes, preserve its old target using the document's supported syntax.

Meet the published size limit by cutting prose. Never raise the limit or drop a safeguard, hold or deletion restriction to fit. Report any remaining overrun.
Run the checks the owning project requires for the edit and follow its delivery rules.

After an edit, summarize the changes, link and size results where applicable, and any unresolved facts.
