# Two-session scorecard

Use this only for an agreed trial across two substantive sessions.
Count a resumed session once. Use existing records and keep private material local.
Never manufacture assignments or perform a live operation to complete the table.

Record the session ID, date and cutoff. Note substitutions and reasons.
Group by requested role, actual agent and observed model. Mark unavailable data unknown.

| Role / agent / model | Assigned | Returned | Pending | First pass | Accepted | Reworked | Output tokens / accepted | Blocked minutes | Redundant checks | Stale or wrong | Owner corrections |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Example only / explorer / unknown | 4 | 3 | 1 | 1 | 2 | 1 | 900 / 2 = 450 | 3 | 1 | 0 | 0 |

- Count distinct requested outcomes. Keep retries with the original assignment.
  A blocker counts as returned. Pending work awaits its first report.
- Count acceptance after the lead verifies the evidence. First pass excludes corrections.
  Count each assignment requiring rework once.
- Sum worker output tokens including retries. Exclude the lead and deduplicate message IDs.
  Keep the numerator and flag mixed-model retries. Leave the ratio undefined at zero acceptances.
- Count blocked time only while no independent work could proceed.
  Exclude required rechecks from redundant work.
- Check claims against evidence available when delivered. Flag missed regressions and unauthorized retries.
  Separate owner corrections from routine decisions.

Compare similar tasks and identify missing records. Recommend what to keep or change per role.
Two sessions cannot establish model rankings. Leave any wider rollout to the owner.
