---
name: fix-code
description: Systematic bug fixing and code modification with design-first approach. Ensures fixes align with the project's design docs (PRD + doc/ARCHITECTURE.md + doc/FUNCTIONALITY.md) to prevent spaghetti code.
---

# fix-code Skill

## Core Principle
> "Fixing without knowing exactly WHERE, WHAT, and the DESIRED OUTCOME is like patching a hole on the wrong side of the wall."

**NEVER patch locally just to make it work. Every fix MUST align with the design docs.**

## Phase 0: DESIGN REFERENCE

The design truth for this project (do NOT create a separate SRS):
- `docs/skincare-tracker-prd.md` — authoritative requirements (UC-1…UC-21; PRD governs on conflict)
- `doc/ARCHITECTURE.md` — components, contracts, single-source-of-truth rules
- `doc/FUNCTIONALITY.md` — features, inputs/outputs, edge cases
- `doc/DECISIONS.md` — prior decisions constraining the fix

Read the sections relevant to the bug BEFORE touching code. If the affected behavior is genuinely undocumented, that is a **Design Gap** (Route C) — document it first.

## Phase 1: DIAGNOSE

1. Read logs/output if available; otherwise add logging and reproduce.
2. Before touching code, answer: exact error/unexpected behavior? which file(s)/module(s)? is this a BUG (code doesn't match design) or a DESIGN GAP (design doesn't cover this case)?

## Phase 2: CLASSIFY & ROUTE

| Route | Situation | Action |
|---|---|---|
| **A: Typo/Simple** | single location, no behavior/logic change | failing test that reproduces it → fix → green |
| **B: Logic Error** | code doesn't match the documented design; fix stays in scope | locate exactly → verify fix aligns with PRD/doc → failing test → fix → green |
| **C: Design Gap** | design doesn't cover the case; fix spans multiple files or contradicts docs | STOP coding → enter Plan Mode → update the design docs FIRST (+ dated `doc/DECISIONS.md` entry) → then implement per Routes A/B |
| **D: External Dependency** | bug in a 3rd-party lib/API/platform | STOP → document → propose workaround with pros/cons → **escalate to user for approval** → only then implement + document in DECISIONS |
| **E: Performance** | functionally correct but slow/heavy | profile → propose optimization → **escalate with findings before implementing** (trade-offs need approval) → benchmark before/after |
| **F: Hard to Reproduce** | intermittent/race | add `[DEBUG-TRAP]`-prefixed logging at suspects, capture, then route A/B/C; **remove ALL traps after the fix** (`grep -r "DEBUG-TRAP" lib/ test/` must be empty) |

## Phase 3: FIX (RED → GREEN)

Pre-fix checklist: problem defined; location identified; fix aligns with the design docs (docs updated FIRST if Route C); failing test written.

```
RED:   write a test reproducing the exact issue → run it → it MUST fail
GREEN: minimal change → the test passes → run the affected suites for regressions
```

Post-fix: tests green, `flutter analyze` clean, no orphan changes outside the design scope, debug traps removed, docs updated where behavior changed. For UI-flow fixes, the full gate applies — see /verify-gate.

## Phase 4: FIX FAILED — ROLLBACK PROTOCOL

- **Attempt 1 failed**: STOP — no random variations. Analyze why (wrong root cause? wrong approach? side effects?). UNDO completely. Re-diagnose.
- **Attempt 2 failed**: STOP. UNDO completely (code, tests, doc changes). Document what was tried, why each attempt failed, current hypothesis. **Escalate to the user.** System must be back in "broken but stable" state — verified by running the tests.

## Anti-Pattern Reminder

❌ Bug → patch locally → "works now" → move on (code drifts from design)
✅ Bug → diagnose → check design alignment → (update docs if gap) → failing test → fix → green, no regressions

## Quick Reference

| Problem Type | Plan Mode? | Escalate? |
|---|---|---|
| Typo / single-file logic | No | No |
| Multi-file logic | Maybe | No |
| Design gap / new feature | **YES** (docs first) | No |
| External dependency workaround | No | **YES** |
| Performance optimization | No | **YES** |
| 2 failed fix attempts | No | **YES** (after full undo) |
