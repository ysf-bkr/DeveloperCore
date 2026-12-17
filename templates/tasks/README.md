# DeveloperCore Status and Evidence Center

This folder is the single record for application status, requirements audit, backlog, and verification evidence. `docs/` carries normative requirements; no record here creates normative rules.

- `STATUS.md`: current audit state of requirement groups and evidence links.
- `TODO.md`: open remediation and verification work.
- `VERIFICATION.md`: commands actually executed, their outputs, and checks that could not be run.
- `DONE.md`: change log for completed items.

States: `NOT_REVIEWED`, `COMPLIANT`, `PARTIALLY_COMPLIANT`, `NON_COMPLIANT`, `NOT_IMPLEMENTED`, `BLOCKED`, `AMBIGUOUS`, `VERIFIED_AFTER_FIX`.

A requirement becomes `COMPLIANT` or `VERIFIED_AFTER_FIX` only with the relevant code/test evidence. Tests that were not executed are never written as passed; environmental blockers are recorded explicitly as `BLOCKED`. A capability without device E2E, live provider delivery, or operational drill evidence is never called live/production.