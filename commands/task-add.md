---
description: Assign a task to a subagent in the DeveloperCore tracker (usage: /task-add Backend "task description")
---

Record the user's task in the tracking database. The user types: `/task-add Backend POST /api/users endpoint`

Interpret the arguments:
- $1 = agent name (DeveloperCore, Backend, Frontend, Database, Mobile, Security, Tester)
- $2 = task/description text (may be quoted)

Run the shell command below and give the user only a short confirmation (do not show the Python command):

!`node .opencode/scripts/track.mjs assign "$2" "$1" "$2" 2>/dev/null || echo 'ERROR: tracker or argument problem — use /task-add Backend "task"'`
