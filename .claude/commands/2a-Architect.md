# /2a-Architect - System Architecture Design

## ⚠️ LIVING-DOC GUARD (read first)

`doc/ARCHITECTURE.md` is a **living doc describing the shipped app** (kept in sync with code per CLAUDE.md). If it exists and is non-template:

- Switch to **update-in-place mode**: design only the delta for the requested change, edit only the affected sections, keep the doc's existing structure/numbering, and add a dated entry to `doc/DECISIONS.md` for non-trivial choices.
- **Never regenerate the doc from the template below.** The full template is for genuinely new documents only.
- Respect established invariants: `RoutineService` single source of truth, master vs user data domains, 6:00am day boundary, offline-first, Supabase-first master content.

## Purpose
Create or update system architecture from the functionality description. Prefer delegating the design work to the `architect` agent; this command orchestrates and validates.

## Prerequisites
`doc/FUNCTIONALITY.md` exists and is ≥90% complete. If missing, recommend running `/1-Functionality` first (do not auto-execute).

## Process

1. **Load context**: `doc/FUNCTIONALITY.md`, CLAUDE.md, existing `doc/ARCHITECTURE.md`, relevant PRD sections.
2. **Design** the architecture (or the delta): components & responsibilities, interface contracts, data models & flow, storage strategy, technology choices with rationale, error-handling strategy, security & performance notes, file structure, build order, risks.
3. **Validate** against this checklist and loop until all pass:
   - All functionality features mapped to components (traceability)
   - All components have clear, specific interfaces
   - All data flows defined; no circular dependencies
   - Technology choices justified; error handling comprehensive
   - Build order is dependency-valid; security & performance addressed
   - No "TBD" or placeholder sections remain
4. **Save** `doc/ARCHITECTURE.md` (+ `doc/DECISIONS.md` entry in update mode).
5. **Route by project type — recommend, don't auto-execute**: UI/Hybrid → suggest `/2b-UI-Design`; CLI/API → suggest `/3-Workplan`.

## Do NOT:
- Write implementation code
- Create task lists (that's /3-Workplan) or UI layouts (that's /2b-UI-Design)
- Regenerate or restructure an existing living doc
- Auto-execute the next phase command
