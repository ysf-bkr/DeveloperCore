---
description: Show which subagent was assigned which task (DeveloperCore evidence-enforcing tracker)
---

Show the subagent task tracking table. Present the command output below to the user as a clean table (do not show the raw node command, only the result). If the EVID column shows "no" while status is PASS, flag it explicitly as a rigor violation:

!`node .opencode/scripts/track.mts list 2>/dev/null || echo '(tracker missing — run /install first)'`

Also show the summary (including PASS-without-evidence warnings):

!`node .opencode/scripts/track.mts summary 2>/dev/null`
