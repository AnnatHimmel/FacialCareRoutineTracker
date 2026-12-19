# AGENTS.md

Guidance for Claude Code and Codex in this repository. `CLAUDE.md` imports this file; edit only this one.

## Project Overview

**The Glow Protocol** (`skincare_tracker`) — a personal skincare routine tracker. An admin curates a master list of products (ordering, categories, frequency rules); users select what they own and get a personalized, correctly-ordered routine. **Shipped and live**: Android on **Google Play** (not sideload-only) and Flutter Web (GitHub Pages; works on iPhone/Safari).

- **Languages:** Hebrew (primary, **RTL**) **and English** — every user-visible string goes through ARB l10n (`lib/core/l10n/app_he.arb` + `app_en.arb`) and must be correct in both. Product/category names are admin-authored and displayed verbatim (bidi handling: Latin brand names inline in Hebrew text).
- **Offline-first:** no network required at runtime; no accounts, no sync. Supabase supplies master content with the bundled JSON as fallback.

## Commands

```bash
flutter analyze                              # static analysis — must stay clean
flutter test                                 # Dart unit & widget tests
cd test/playwright && npx playwright test    # e2e (builds web first; slow first run)
cd admin && npx jest                         # admin tool tests (when admin/ changed)
flutter build appbundle --release --dart-define-from-file=config/supabase_public.json  # Android release AAB
dart scripts/sync_from_supabase.dart         # regenerate bundled master JSON (needs SUPABASE_URL/ANON_KEY env)
```

The canonical "all tests pass" definition is **`/verify-gate`**: analyze + Dart tests + Playwright (+ admin jest when applicable). **Never report a change verified from `flutter test` alone** — the e2e suite catches UI/flow regressions the Dart tests cannot.

## Structure

- `lib/domain/services/` — business logic (`routine_service.dart` is the routine-data SSOT)
- `lib/data/` — Drift database, DAOs, repositories, master-content cache
- `lib/features/<area>/` — screens; `lib/shared/providers/root_providers.dart` — Riverpod wiring
- `test/` mirrors `lib/`; `test/playwright/` — e2e (helpers in `helpers/flutter.ts` — always reuse them)
- `assets/data/*.json` — **GENERATED** master-content bundle; `admin/` — Node admin tool; `supabase/` — SQL snapshots (may lag live schema); `doc/` — living docs + PRD

## Critical Rules

### Git
Use a feature branch and PR for changes. If branch creation fails, stop and report.

**Release version exception.** Apply standalone release version and build-number bumps directly on `main` using the `bump-version` skill. Do not create a dedicated bump branch. Only a user-requested commit limited to the `version:` line of `pubspec.yaml` may go directly on `main`. When preparing a release on an existing branch, keep the bump with that release.

### TDD (no exceptions)
RED → GREEN → REFACTOR for all new code: write the test first, run it, **confirm it fails**, then implement minimally, then clean up. Delegate phases to subagents to protect context: RED → `test-writer`, GREEN → `coder`, REFACTOR → `refactorer`, verify → `test-runner`, broad search → `smart-research`, UI validation/e2e authoring → `ui-tester`.

### Master content is generated — never hand-edit
Supabase (`ddrxzzeplokmkzizailn`) is the source of truth; `assets/data/*.json` are generated fallbacks. To change master content: edit Supabase first, then run the sync script. IMPORTANT: the repo's `supabase/*.sql` files are snapshots that may lag the live schema — verify live via the Supabase MCP tools before diagnosing "missing field" bugs (usually a stale bundle, fixed by regenerating).

### Routine data — `RoutineService` is the single source of truth
`ProductSelection`, `WeekdaySchedule`, `OrderOverride`, and custom-product CRUD go **only** through `RoutineService` (`routineServiceProvider`) — never `userDataRepositoryProvider` from screens/providers. Use `allProductsProvider` for the merged product catalogue; never assemble `[...master, ...custom]` in screens. Per-product "effective days" lives once in `lib/domain/services/schedule_days.dart` — never re-derive inline. New routine read/write → extend `RoutineService` (TDD), don't bypass it. Full contract: `doc/ARCHITECTURE.md` §3.0.

### Day boundary
A "day" ends at **6:00am the following morning** — affects "today", day records, and streaks everywhere. Use `DayBoundaryService`, never raw `DateTime.now()` date logic.

### Chevron icons (RTL footgun)
All chevron `IconData` auto-mirror in RTL. **Always add `textDirection: TextDirection.ltr` to every chevron `Icon`** and choose the icon by ambient direction:

```dart
Icon(
  Directionality.of(context) == TextDirection.rtl
      ? Icons.chevron_left   // trailing indicator in RTL
      : Icons.chevron_right, // trailing indicator in LTR
  textDirection: TextDirection.ltr,
)
```

### Design system — Radiant Dew
Screens consume `AppColors`/`AppTypography` tokens — never hard-code colors or `GoogleFonts.*` inline. Warm golden-hour aesthetic, extreme roundness, colored glows, cream surface (no pure white). Full tokens & guide: `doc/RADIANT_DEW_UI_GUIDE.md`.

### Android signing
Every release uses the same keystore with strictly increasing `versionCode` (`+N` in pubspec). A key change forces uninstall/reinstall and destroys local user data. Web photo storage is evictable (iOS Safari) — that risk stays surfaced to web users.

### Documentation sync (part of "done")
After any feature/behavior/architecture change, update the affected living docs — a change is not complete until they reflect it:
`doc/ARCHITECTURE.md` (components/contracts) · `doc/DECISIONS.md` (dated decision entry) · `doc/FUNCTIONALITY.md` (features/edge cases) · `doc/UI_DESIGN.md` (screens S1–S16). Update in place; never regenerate from templates.

### Shared by Claude Code and Codex
Skills, commands and agents live only in `.claude/skills/`, `.claude/commands/` and `.claude/agents/`. `.agents/skills/` and `.codex/agents/` hold generated pointers to them: never edit those. After adding, renaming or removing a source, or changing its description, run `dart scripts/sync_codex_config.dart` (`flutter test` fails when the pointers are out of date).

Codex, when reading the shared files: "Claude" means you and `CLAUDE.md` means this file; `/name` is the skill of that name; a named agent is the one in `.codex/agents/`; ignore the `model` and `tools` fields and use your own equivalent for any Claude-only tool. Run `flutter` commands one at a time: two at once crashed in Codex's sandbox.

### Codex tasks open in "The Glow Protocol"
When Annat asks to open, start or hand over a Codex task, it belongs to the Codex project **The Glow Protocol**. Codex assigns a task to a project by its working folder, and that project's main folder is this repository: always start the task with the repository root (`C:\Workspace\FacialCareRoutineTracker`) as its working folder, never a scratch folder, a worktree, another project or the project's second folder (OneDrive, `ChatGPT\The Glow Protocol`). From there Codex loads this guide, the shared skills and the agents. Tell the task which skill or agent role to use when one fits, and give Annat its link (`codex://threads/<id>`). When starting it from Claude Code, pass `--model gpt-6-astra` while the installed `codex` CLI rejects the default model (seen with 0.154.0).

## Domain Notes

- Incompatibility rules (UC-1b/4b) are **advisory — never block**; rules can target category pairs, so a product's category is a functional attribute, not just a label. Per-conflict mutes are stored locally.
- Master products have stable IDs and are never deleted — only deprecated. User data is versioned independently of master content and must survive app updates.
- The premium/Pro tier was removed in 2026-07; S15/UC-21 cloud backup is a design placeholder only — no code or entry points exist.

## References

- **PRD** (authoritative requirements, UC-1…UC-21; governs on conflict): `doc/skincare-tracker-prd.md`
- **UX brief** (screen specs S1–S16, components, edge cases): `doc/skincare-tracker-ux-brief.md`
- **Screen inventory & flows as built**: `doc/UI_DESIGN.md` · **Architecture**: `doc/ARCHITECTURE.md` · **Decisions log**: `doc/DECISIONS.md` · **Features/edge cases** (incl. streak rules UC-13): `doc/FUNCTIONALITY.md`
- **Design tokens/style**: `doc/RADIANT_DEW_UI_GUIDE.md` (HTML mockups under `doc/design-reference/` are reference only — never shipped)
- **Release process**: `release-prep` skill (bundle sync + drift guard, Play Store docs, version bump, AAB build)
