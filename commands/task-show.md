---
description: Show a task record with full evidence and transition history (usage: /task-show 3)
---

Show record #$1 with all fields and its transition history. Present the command output to the user in a clean form (do not show the raw node command):

!`node .opencode/scripts/track.mjs show "$1" 2>&1 || echo '(record not found)'`
