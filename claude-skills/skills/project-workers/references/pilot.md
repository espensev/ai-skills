# Two-session scorecard

Use two real sessions with multiple substantive assignments. Count a resumed session once.
Use existing records. Never create work or perform a release to fill a cell.
Keep the summary local. Exclude private prompts, transcripts and raw tool output.

Record a session identifier, date, cutoff and any substitutions with reasons.
Use one row per role and **observed** model. Mark missing data unknown.

| Role / model | Assigned | Returned | Pending | First pass | Accepted | Reworked | Output tokens / accepted | Blocked minutes | Repeat checks | Stale or wrong | Owner corrections |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Example only / unknown | 4 | 3 | 1 | 1 | 2 | 1 | 900 / 2 = 450 | 3 | 1 | 0 | 0 |

- Count each requested outcome once. Group retries with their original assignment.
  Track assignments awaiting their first report as pending. A returned blocker counts as returned.
  Count acceptance only after the lead verifies the result against the brief.
- First pass counts initial returns accepted without correction. Count each returned assignment needing rework once.
  In the example, one report passed immediately, another after correction, and one remains blocked.
- Sum worker output including retries. Exclude the lead and deduplicate message IDs.
  Retain the numerator alongside the accepted count. Leave the ratio undefined at zero accepted.
  Flag mixed-model retries separately if attribution is unclear.
- Count blocked time only when no independent work could proceed.
  Separate unnecessary repetitions on unchanged inputs from required verification.
- Check reports against evidence available when delivered. Record concrete errors and missed regressions.
  Separate owner corrections from ordinary decisions and approvals. Flag any unauthorized retry.

Compare similar tasks only. Identify missing roles, incomplete records and differences in cutoffs.
If either summary is missing, report the gap. Two sessions cannot establish a model ranking.
Give a keep or change recommendation per role. Leave wider adoption to the project owner.
