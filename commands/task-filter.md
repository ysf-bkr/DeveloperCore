---
description: Filter tracked tasks by agent and/or status
---

Show tasks filtered as the user asked. Examples: `/task-filter Backend PASS` or `/task-filter Tester`

Arguments:
- $1 = agent name (optional)
- $2 = status: assigned | running | implemented | PASS | FAIL (optional)

Present the command output as a table. Do not hide errors — invalid agent/status messages must reach the user:

!`node .opencode/scripts/track.mts list ${1:+--agent "$1"} ${2:+--status "$2"} 2>&1`
