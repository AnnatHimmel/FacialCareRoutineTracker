# /3-Workplan - Work Planning & Task Breakdown

## ⚠️ LIVING-DOC GUARD (read first)

`doc/WORKPLAN.md`, `doc/PROGRESS.md`, `doc/DECISIONS.md`, `doc/LEARNINGS.md` already exist for this shipped app. **Append** new tasks/entries to them (modification tasks use `MOD-XXX` ids); never regenerate these documents from templates or reset their history.

## Purpose
Transform the approved design (relevant `doc/ARCHITECTURE.md` / `doc/UI_DESIGN.md` sections) into atomic, executable tasks. Prefer delegating to the `work-planner` agent; this command orchestrates and validates.

## Prerequisites
`doc/FUNCTIONALITY.md` + `doc/ARCHITECTURE.md` cover the change (+ `doc/UI_DESIGN.md` if UI-affecting). If missing, recommend the earlier phase command (do not auto-execute).

## Task Structure

Each task entry contains:
- **Metadata**: id (TASK-XXX / MOD-XXX), phase, type, assigned agent, `depends_on`, requirement ref
- **Files** (TDD order — test first): `test/...` written first (RED: must fail), `lib/...` after
- **Acceptance criteria**: specific and testable
- **Context files**: ≤3
- **Self-contained agent prompt**: ≤500 words, no external references

Agent assignment: RED → `test-writer`, GREEN → `coder`, REFACTOR → `refactorer`, verify → `test-runner`, broad search → `smart-research`, UI validation/e2e authoring → `ui-tester`.

## Sizing Rules — SPLIT a task if:
- It touches >3 files, has multiple distinct deliverables, or its prompt exceeds 500 words
- Split into: setup → implementation → integration

## Validation Checklist (loop until all pass)
- All affected components/screens have tasks; all tasks have testable acceptance criteria
- All prompts self-contained, ≤500 words, ≤3 context files
- Dependency graph is acyclic; critical path identified
- Parallelizable groups have **disjoint file sets** (parallel agents share this working tree — no worktree isolation here)
- Requirement traceability complete (no unmapped requirements)

## Completion

Display the summary (total tasks, phases, critical path, parallelizable groups), then **STOP and ask the user for permission** to proceed to `/4-Execution`. Never auto-start execution.

## Do NOT:
- Write implementation code or execute tasks
- Create tasks too large for a fresh context; leave TBDs in task prompts
- Regenerate existing planning docs
- Auto-execute /4-Execution
