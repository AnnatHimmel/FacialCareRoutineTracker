# /4-Execution - Autonomous Task Execution

## Purpose
Execute ALL pending tasks from `doc/WORKPLAN.md` using the TDD cycle. Runs to completion WITHOUT stopping for permission between tasks.

## Autonomous mode

- DO NOT ask "Should I continue?" / wait for permission between tasks / pause for progress summaries (just log to `doc/PROGRESS.md`).
- DO execute task after task in dependency order, handle failures per the protocol below, and continue until all tasks complete.
- The ONLY stopping point is human escalation (protocol exhausted) — or a genuine scope change.
- **Git rule still applies**: work happens on a feature branch; never commit on `main`.

## Prerequisites
`doc/WORKPLAN.md` has pending tasks; `doc/PROGRESS.md` / `DECISIONS.md` / `LEARNINGS.md` exist. If there's no work plan, recommend `/3-Workplan` (do not auto-execute it).

## TDD Cycle Per Task (project rule — no exceptions)

| Phase | Agent (model per its definition) | Input (context isolation) | Output |
|---|---|---|---|
| RED | `test-writer` (sonnet) | Acceptance criteria ONLY — no implementation hints | Failing test, failure output shown |
| GREEN | `coder` (sonnet) | The failing test ONLY — not the original requirement | Minimal implementation, test passes |
| REFACTOR | `refactorer` (sonnet) | Working code + passing tests | Improved code or "no changes needed" |
| VERIFY | `test-runner` (haiku) | Scope of tests to run | Pass/fail report |

Context isolation is intentional: it prevents test design from being influenced by implementation ideas.

RED must actually FAIL before GREEN starts. If a "new" test passes immediately, stop that task and investigate — the test isn't capturing the new behavior.

## Failure Protocol (no fictional escalation chain)

1. Task fails → agent retries once with more specific instructions from you (the orchestrator).
2. Fails again → **you take the task over directly** in the main context.
3. Still blocked → STOP and escalate to the human with: task id, what each attempt tried, exact error output, root-cause hypothesis, and options (guidance / skip task / modify requirement).

If a previously-passing test breaks mid-run: fix it immediately (hotfix task) before continuing the queue. If a task is blocked by an incomplete dependency: skip to the next unblocked task and return later.

## Parallel Execution
Tasks with no mutual dependencies AND **disjoint file sets** may run as parallel agents (this repo's parallel agents share one working tree — never give two agents overlapping files).

## Progress Logging (after EVERY task)
- `doc/PROGRESS.md`: status row updated
- `doc/DECISIONS.md`: dated entry if a non-trivial decision was made
- `doc/LEARNINGS.md`: entry if a pattern/gotcha was discovered

## End of Execution

1. Run the full verification gate — see **/verify-gate** (`flutter analyze` + `flutter test` + Playwright suite; admin jest if `admin/` changed). All green is mandatory before declaring done.
2. If `doc/ErrorList.md` exists with PENDING entries: process each (HIGH priority first) via `/6-ModifyLoop`, marking IN_PROGRESS → RESOLVED.
3. Display the summary (tasks completed, gate results, decisions/learnings logged) and **recommend** `/5-Review` (do not auto-execute).
