# /2b-UI-Design - UI/UX Design

## ⚠️ LIVING-DOC GUARD (read first)

`doc/UI_DESIGN.md` is a **living doc** — the S1–S16 screen inventory of the shipped app. If it exists and is non-template:

- Switch to **update-in-place mode**: spec only the new/changed screens or components; edit only the affected sections; keep S-numbering and structure.
- **Never regenerate the doc from a generic template.**
- The style guide is fixed: **Radiant Dew** (CLAUDE.md §Design System, `doc/RADIANT_DEW_UI_GUIDE.md`). Design within it — reference `AppColors`/`AppTypography` tokens, never invent parallel palettes/type scales.
- Hebrew RTL is primary, English secondary: every spec states RTL behavior (mirroring, trailing chevrons per the CLAUDE.md chevron rule, bidi text).

## Activation
Only for UI-affecting changes. Pure logic/CLI/API changes → skip straight to `/3-Workplan` (recommend, don't auto-execute).

## Prerequisites
`doc/FUNCTIONALITY.md` and `doc/ARCHITECTURE.md` cover the change. If architecture is missing, recommend `/2a-Architect` first.

## Process

1. **Load context**: the architecture sections for the change (data available, actions available), functionality requirements, existing `doc/UI_DESIGN.md`.
2. **Design** (prefer delegating to the `ui-designer` agent). For each affected screen: purpose, wireframe, element table (type, data source/provider, actions), states (loading/empty/error/success), interactions, RTL + accessibility notes (stable semantics labels — the e2e suite drives the app via the semantics tree). Use testable values (exact tokens/sizes), never vague adjectives.
3. **Validate** and loop until all pass:
   - Every affected feature has UI representation; every changed screen has wireframe + states
   - Components covered; user flows complete; accessibility addressed
   - Traceability to requirements complete; anything beyond the PRD is flagged under "Proposed Additions" (requires explicit user approval)
4. **Save** `doc/UI_DESIGN.md`; recommend `/3-Workplan` next (do not auto-execute).

## Do NOT:
- Write implementation/component code
- Regenerate or restructure the living doc; invent colors/fonts outside Radiant Dew
- Add features without flagging them in "Proposed Additions"
- Auto-execute the next phase command
