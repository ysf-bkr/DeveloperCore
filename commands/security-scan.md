---
description: Run a basic static security scan over the project (usage: /security-scan [path])
---

Run the DeveloperCore security pattern scan and present the findings to the user as a short list (file:line + rule + description). Default target: `.` (whole project). The user types: `/security-scan` or `/security-scan src apps`.

Run the command below. If it exits 0, say "no findings" in one line. If it finds issues, list them and remind the user this is a coarse pattern scan, not a guarantee — real review needs the Security specialist:

!`node .opencode/scripts/security-check.mts ${1:-.} 2>&1 || true`
