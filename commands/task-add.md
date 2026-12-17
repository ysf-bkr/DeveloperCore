---
description: Assign a task to a subagent in the DeveloperCore tracker (usage: /task-add Backend "task description")
---

Record the user's task in the tracking database. The user types: `/task-add Backend POST /api/users endpoint` — everything after the agent name is the task text (quoting it is optional; `$2` consumes it all).

Arguments:
- $1 = agent name (DeveloperCore, Backend, Frontend, Database, Mobile, Security, Tester)
- $2 = task/description text ($2 captures everything after the agent name)

Run the shell command below and give the user only a short confirmation. Do NOT hide errors: attempt-limit and argument errors must reach the user verbatim:

!`node .opencode/scripts/track.mjs assign "$2" "$1" "$2" 2>&1`
