# /6-ModifyLoop - Modify Existing Codebase

## Purpose
Handle modification requests (feature / change / bug fix / refactor) while keeping code and the living docs aligned. Analyze impact → update docs → plan tasks → execute with TDD → verify. Runs the full loop automatically; only stops for one clarifying question (if truly needed), the human-escalation protocol, or a genuine scope change.

**Git rule**: create a feature branch before any commit; never commit on `main`.

## Steps

### 1. Analyze Request
Parse WHAT / WHY / SCOPE. Classify: `NEW_FEATURE | CHANGE | BUG_FIX | REFACTOR | PERFORMANCE | UI_CHANGE`. If unclear, ask ONE clarifying question. Then output:

```
**Change type recognized:** [type]
**Summary:** [one sentence]
```

### 2. Impact Analysis
Read the relevant `doc/FUNCTIONALITY.md` / `doc/ARCHITECTURE.md` sections and the affected code. Output the full block to the user before proceeding:

```markdown
## Modification Impact Analysis
**Request / Type**: …
### Affected Components  (component | impact H/M/L | changes needed)
### Affected Files       (file | create/modify | what changes — include test files)
### Design Compatibility (fits architecture? follows patterns? needs arch changes?)
### Risks                (risk | likelihood | mitigation)
```

### 3. Design Alignment
If architecture changes are needed: propose minimal ones, consistent with existing patterns and invariants (RoutineService SSOT, data domains, 6am boundary, offline-first). If the request conflicts with the design, explain the conflict and resolve with judgment (adapt request vs update architecture).

### 4. Update Documentation
- `doc/FUNCTIONALITY.md` (if behavior/feature changed) — update in place
- `doc/ARCHITECTURE.md` (if structure changed) — update in place
- `doc/UI_DESIGN.md` (if UI changed)
- `doc/DECISIONS.md` — dated `MOD-DEC-XXX` entry (request → decision → rationale → alternatives → affected files)

### 5. Create Work Plan
Append `MOD-XXX` tasks to `doc/WORKPLAN.md` (structure per `/3-Workplan`: TDD file order, acceptance criteria incl. "existing tests still pass", self-contained prompts, dependencies).

### 6. Execute (no stopping between tasks)
For each MOD task: **RED** (write/update failing test — run it, it MUST fail first) → **GREEN** (implement) → **REFACTOR** → **VERIFY** (affected suites). Delegate phases to `test-writer`/`coder`/`refactorer`/`test-runner` per the CLAUDE.md subagent mapping. Failure protocol: retry once with better instructions → take over directly → escalate to human with full detail.

### 7. Verify
Run the full gate — see **/verify-gate** (analyze + Dart tests + Playwright when screens/flows touched + admin jest if applicable). Then confirm: modification works as requested; no regressions; docs updated; code follows existing patterns. If `doc/ErrorList.md` has other PENDING entries, process them (HIGH first) through this same loop.

## Completion Output

```
MODIFICATION COMPLETE ✅
Request / Type: …
Changes: (file | what changed)
Docs updated: FUNCTIONALITY / ARCHITECTURE / UI_DESIGN / DECISIONS / WORKPLAN (as applicable)
Gate: analyze ✅ | dart N ✅ | e2e N ✅/⏭(reason) | admin ✅/⏭
```

## Special Cases
- **Bug fix**: find root cause; if the bug is in the spec, fix the doc first; regression test MUST fail before the fix and pass after.
- **Feature**: update FUNCTIONALITY + ARCHITECTURE before tasks.
- **Refactor**: no behavior change intended — tests pass before AND after; no FUNCTIONALITY changes.

## Do NOT:
- Ask permission between steps or stop for progress summaries
- Break existing tests without fixing them; skip doc updates
- Make changes that conflict with the architecture without updating it
