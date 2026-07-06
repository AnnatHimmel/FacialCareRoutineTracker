# /ContextCompaction - Compact Context for Next Phase

## Purpose
Produce a compact project-state summary before running `/compact`, so critical state survives compaction. Note: Claude Code's built-in compaction already generates a good summary automatically — use this command mainly at **phase boundaries** when you want explicit control over what is preserved.

## Steps

1. **Detect state** from the docs: `doc/FUNCTIONALITY.md` / `ARCHITECTURE.md` / `UI_DESIGN.md` / `WORKPLAN.md` / `PROGRESS.md` (which phase is done, what's active). Read headers/summaries only, not full contents.
2. **Output the summary block** (nothing more):

```
═══════════════════════════════════════════════════════════════
PROJECT CONTEXT SUMMARY (for /compact)
═══════════════════════════════════════════════════════════════
PROJECT / TYPE / CURRENT PHASE / NEXT PHASE

COMPLETED PHASES: [checklist with one-line summaries]

KEY DECISIONS MADE: [the 3-5 that constrain upcoming work]

ACTIVE TASK (if executing): task, status, files touched, branch name

BLOCKING ISSUES: [or none]

NEXT ACTION: → run /[command] to continue
═══════════════════════════════════════════════════════════════
```

3. Tell the user: "Context summary generated. Run /compact, then /[X] to continue."

## Example

```
PROJECT: FacialCareRoutineTracker (Flutter, Android + Web)
TYPE: UI
CURRENT PHASE: /6-ModifyLoop (MOD-014, 2/3 tasks done)
NEXT PHASE: finish MOD-014, then /verify-gate

COMPLETED: impact analysis; doc updates (ARCHITECTURE §3.0, DECISIONS MOD-DEC-014)
KEY DECISIONS:
1. New read goes through RoutineService (SSOT rule), not a new provider
2. Migration guarded with `if (from < 18)` — replay test added
ACTIVE TASK: MOD-014-c GREEN phase — lib/domain/services/routine_service.dart; branch feat/mod-014
BLOCKING ISSUES: none
NEXT ACTION: → /6-ModifyLoop to resume at MOD-014-c
```

## Preserve vs Discard
- **Preserve**: phase state, key decisions, active task + files + branch, blockers.
- **Discard**: interview Q&A (in docs), design iterations (in docs), resolved debugging, exploratory dead-ends.

## Do NOT
- Include full file contents; output more than the block; run `/compact` automatically (user does that).
