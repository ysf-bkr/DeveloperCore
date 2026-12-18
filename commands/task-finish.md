---
description: Finish a tracked task. PASS only works on Tester records with a command recorded at assign time that exits 0 (usage: /task-finish 4 PASS)
---

Record the outcome of a tracked task. The user types: `/task-finish 5 PASS` or `/task-finish 3 FAIL "401: token expired"` or `/task-finish 2 implemented "endpoint added"`

Arguments:
- $1 = task id
- $2 = PASS | FAIL | implemented
- $3 = for PASS: optional — must exactly match the command recorded at assign time (the tracker runs that command); for FAIL: the failure reason; for implemented: a short note

Rules enforced by the tracker: PASS only on Tester assignments; the verification command comes from the assign-time record (an ad-hoc command like `true` is rejected as a mismatch); the tracker runs the command itself and requires exit code 0; FAIL requires a reason; specialists end in `implemented`. Run the command below and give the user only the short confirmation/error (do not show the raw node command):

!`node .opencode/scripts/track.mts finish "$1" "$2" "$3" 2>&1 || true`
