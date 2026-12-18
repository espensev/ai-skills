# Roster

Use the Type column when that name is on `spawn_subagent` in this session.
Otherwise use Else.

| Role | Type | Else | Writes | Use when |
|---|---|---|---|---|
| scout | `crew-scout` | `research-scout` | no | one focused recon question |
| mapper | `crew-scout` | `research-scout` | no | PASS 0 structural map for an audit |
| auditor | `crew-auditor` | `crew-reviewer` | no | one audit dimension on owned paths |
| planner | `crew-scout` | `research-scout` | no | implementation plan, no edits |
| builder | `crew-builder` | `builder` | yes | implement against frozen criteria |
| verifier | `crew-verifier` | `qa-engineer` | no | PASS/FAIL vs frozen criteria |
| skeptic | `crew-skeptic` | `adversarial-critic` | no | refute a finding or claim, or try to break a builder's change |
| reviewer | `crew-reviewer` | `review-specialist` | no | one review dimension |
| researcher | `crew-scout` | `research-scout` | no | one sourced question |
| fixer | `system-fixer` | omit type | yes, harness files only | Grok or Claude plumbing, not product code |

A name that is not on this session's enum is unavailable. Do not pass `explore`, `plan`, `general-purpose`, or an unlisted plugin type.
The host default can edit. Never omit `subagent_type` for a read-only role.
If no compatible type exists, report the gap. Parent checks cannot satisfy
an independent review requirement. Open work uses only the two types in
`openwork.md`, without the Else column.

Do not set `isolation` to `worktree`. A harness worktree is not the DevHome shelf, and this crew does not merge one back. Writers share the parent tree and must own disjoint files. If a second writer would touch the same files, it waits.

Do not spawn a child whose job is to orchestrate. The parent is the only dispatcher.

## Split dimensions (review board)

Default two. Add a third only when the target clearly needs it.

1. correctness bugs (logic, state, races, wrong edge)
2. error handling and trust boundaries
3. simplicity / scope drift (only if the diff grew helpers, files, or layers)

Security is its own reviewer only when the change touches auth, user input,
secrets, or network. Tests-coverage is its own reviewer only when new logic
landed with no tests. Do not spawn a general + a paraphrase of general.

## Audit dimensions

See `audit.md`. Mapper first. Then 3–5 `crew-auditor` children on the same
owned paths, different dimensions. Never two auditors on the same dimension.

## Model

Do not pass `model`. The child inherits the session. Judgment stays on that
model. Mechanical extract and classify stay on the parent.
