# /5-Review - Final Review & Verification

## Purpose
Comprehensive verification that the completed work implements all requirements and passes the full gate. Loop until all checks pass.

## Prerequisites
`doc/WORKPLAN.md` tasks for the current effort are complete (`doc/PROGRESS.md`). If tasks are pending, recommend `/4-Execution` first.

## Review Process

### Step 1: Full Verification Gate
Run **/verify-gate**: `flutter analyze` + `flutter test` + `cd test/playwright && npx playwright test` (+ `cd admin && npx jest` if `admin/` changed). Any failure → fix immediately (TDD: reproduce with a failing test first, then fix, then green) and re-run. Never proceed with a red gate.

### Step 2: Requirements Traceability
For each requirement/UC in scope (from `doc/FUNCTIONALITY.md` / the PRD): implemented? tested? test green? Any gap → write a failing test capturing it, fix, verify.

### Step 3: Code Quality
- No hardcoded secrets/credentials (Supabase keys come from env/credentials.json, never committed)
- Error handling and input validation where needed
- No SSOT violations (routine data only via `RoutineService`)
- Design tokens used (no raw hex/fonts in screens); chevron rule respected

### Step 4: UI Verification (if screens changed)
For each affected screen in `doc/UI_DESIGN.md`: implemented per spec? states handled (loading/empty/error)? RTL correct (Hebrew primary) AND English locale correct? semantics labels stable for e2e? Use the `ui-tester` agent for structured validation.

### Step 5: Edge Cases
Each edge case in scope has code + a test (day-boundary 6am, deprecated products, import-merge conflicts, empty schedules are recurring ones).

### Step 6: Documentation Sync (CLAUDE.md requirement)
- `doc/ARCHITECTURE.md`, `doc/FUNCTIONALITY.md`, `doc/UI_DESIGN.md` reflect the shipped change
- `doc/DECISIONS.md` has dated entries for non-trivial choices
- A change is not complete until docs reflect it

## Loop
While any check fails: capture with a failing test → fix → verify → re-run the gate → re-check. No asking — just fix. When everything passes, generate `doc/REVIEW_REPORT.md`:

```markdown
# Final Review Report — [effort name], [date]
## Requirements Verification
| Requirement | Implemented | Tested | Status |
## Verification Gate
flutter analyze / flutter test / playwright / admin jest — results
## Code Quality & Doc Sync
| Check | Status | Notes |
## Decisions & Learnings
[summaries from doc/DECISIONS.md, doc/LEARNINGS.md]
```

Then display the completion summary. If a release is next, recommend the `release-prep` skill.

## Do NOT:
- Mark complete with any failing check or a skipped Playwright run that was applicable
- Skip requirement verification or doc sync
- Ask permission to fix issues (just fix them)
