---
description: Retry a failed task as a new attempt (max 3 per task/agent; usage: /task-retry 3)
---

Open a new attempt for a failed task. This **keeps** the old FAIL record (never overwrites) — each attempt keeps its own evidence and reason. The tracker refuses after 3 attempts and tells you to escalate to the user.

!`node .opencode/scripts/track.mts retry "$1" 2>&1 || echo '(only FAIL tasks can be retried; attempt limit is 3)'`
