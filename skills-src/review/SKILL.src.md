---
name: review
description: "Use when asked to critique a diff, PR, plan, design, spec or handoff for defects and risks. Do not use to resume work, implement fixes or run a test campaign."
{{#claude}}
argument-hint: "[<fixed-point>] — branch | --working | --staged | --spec <path> | --doc <path>"
user-invocable: true
{{/claude}}
---

# Review

Return findings inline by default. Keep the review read-only unless a report
is requested, required by the repository or needed by an authorized workflow.
A read-only request always stays inline. Leave fixes to the implementation step.

## Resolve the target

Use the target named by the user. A request to critique a handoff is a
document review. A request to resume from one belongs to `{{cmd}}handoff`.

| Target | Invocation or input | What to inspect |
|---|---|---|
| Branch | `{{cmd}}review [<fixed-point>]` | Changes from the merge base through HEAD |
| Working tree | `{{cmd}}review --working` | Staged and unstaged changes plus relevant untracked files |
| Staged | `{{cmd}}review --staged` | Index against HEAD only |
| Supplied patch or PR | A diff, patch file or PR | The supplied hunks or the PR's actual base and head |
| Document | `{{cmd}}review --doc <path>` or a named artifact | The whole plan, proposal, design, spec or handoff |

Use `--spec <path>` to assess changes against a requirement. Use `--doc <path>`
to assess the document itself.

- Default to a branch review when no target is given. Resolve an omitted base
  with `git symbolic-ref --short refs/remotes/origin/HEAD` or verified repository
  metadata. Verify the ref with `git rev-parse --verify <fixed-point>`, enumerate
  files with `git diff --name-status <fixed-point>...HEAD` and read the actual
  `git diff <fixed-point>...HEAD`. Report an unknown base or invalid ref.
- For staged changes use `git diff --cached`. For a working-tree review also
  use `git --no-optional-locks status --short` and `git diff`. Distinguish staged content from
  subsequent edits when citing a defect.
- Read a supplied patch directly without applying it. If the local checkout
  differs from the patch or PR, trace the proposed behavior using the right
  revision. State any limits on the context you could verify.
- If the requested target is missing or empty, say so and stop. Never switch
  to unrelated local changes or award a passing verdict for an empty diff.

## Check each claim or change

1. Identify the requested outcome. Use the explicit spec, user brief, linked
   issue, PRD or relevant campaign plan. If none applies, say so and continue
   checking standards and regression risk.
2. Check applicable instructions (`{{ctx}}`, `{{ctx-other}}`, `GEMINI.md`),
   contribution guides, local conventions and relevant architecture or test
   docs. Check `[project].conventions` in `.{{provider-lc}}/skills/project.toml`
   when configured. Omit personal style preferences.
3. For a diff, trace each meaningful hunk through callers and direct tests.
   Prioritize public contracts, persistence, authorization, configuration,
   deployment and build behavior. Show the input or condition that exposes
   the defect. Cite the affected path on the proposed side of the diff.
   Give expected and proposed behavior for the same input and distinguish
   predictions from executed results.
4. For a document, read it in full and compare its promises with the brief.
   Verify checkable claims about paths, commits, flags and status. Cite the
   document line and the source that confirms or contradicts it. Separate
   unverified claims from confirmed defects and explain the missing evidence.
5. Use cheap, relevant checks that respect the requested scope. Avoid tools
   that write caches, reports or other files during a read-only review.
   Route a requested test campaign to `{{cmd}}qa`.

## Report and finish

- Lead with findings ordered by severity. Label each as a standards violation,
  spec mismatch or regression risk. Give a `file:line`, hunk or command result,
  the impact and a concrete recommendation. Say "No findings" if appropriate.
- Name the target, applicable standards and spec sources. Report verification
  commands and outcomes, or explain skipped checks. Identify files or sections
  sampled, excluded or unavailable. Distinguish unverified scope from clean work.
- Use `FAIL` for blocking defects, `PASS WITH NOTES` for minor issues or residual
  uncertainty, and `PASS` only for complete, clean coverage with no failed
  relevant checks. If a missing input prevents assessment, report the blocker
  and withhold a verdict.
- When saving a report, follow the requested or repository path, otherwise use
  `docs/reviews/review-{date}-{slug}.md`. Verify the write and give the path.
  If saving fails, return the findings inline and identify the missing deliverable.
