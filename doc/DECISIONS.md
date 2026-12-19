# Technical Decisions Log
Project: Skincare Routine Tracker

## Purpose
Persists architectural and implementation decisions across task contexts. Each agent reads relevant decisions before starting a task to avoid contradicting earlier choices.

---

## Decisions

### 2026-12-19 — Android edge-to-edge layout

Explicitly request Flutter's edge-to-edge mode on Android at startup. Handle horizontal system insets once around the navigator while retaining existing vertical inset handling for screens, sheets and navigation.

### 2026-12-19 — Optimize Android release bundles

Play reported 1% DEX obfuscation for build 13. Enable R8 and resource shrinking in release builds with Flutter's default rules. Check shrinking, optimization and obfuscation against the [Play thresholds](https://developer.android.com/google/play/vitals/code-optimization) and retain the mapping for crash reports. Keep signing and debug behavior unchanged.

An Android 14 release smoke test exposed missing constructors for ML Kit's common, vision and barcode registrars. Preserve their public no-argument constructors for reflective discovery. Check startup logs for registration failures on APKs generated from the actual bundle.

### MOD-DEC-TOOL-001: Claude Code and Codex Share One Set of Instructions
**Date**: 2026-12-18
**Request**: Let Codex work on the same repository without duplicating the agents, guides and skills.
**Finding**: `.agents/skills/`, `.codex/agents/` and `AGENTS.md` were full copies that differed from the Claude files only in naming, so every edit had to be made twice.
**Decision**: `AGENTS.md` is the single guide and `CLAUDE.md` imports it. Skills, commands and agents live only in `.claude/`; `scripts/sync_codex_config.dart` generates short Codex pointers to them, which repeat only the name and description Codex needs for discovery. The project commands (such as `verify-gate`) are now available in Codex too, as skills.
**Rationale**: Symlinks are off in this Git checkout (`core.symlinks=false`), and Codex has no import syntax, so a pointer that tells it which file to read is the portable reference.
**Codex project**: "The Glow Protocol" (a ChatGPT project shown in the Codex app) has this repository as its first folder and is trusted to load `.codex/`; its second folder is an empty OneDrive one. The order matters because Codex groups tasks by working folder. Codex tasks for this app are always started from the repository root.
**Codex sandbox**: `.codex/config.toml` lets Codex trust the Flutter SDK checkout, gives it its own `%APPDATA%` and Dart analyzer cache, and opens only the Flutter, Pub and Dart cache folders for writing. Without it every `flutter` command fails there. Taken from HaKupa, minus its Firebase folders.
**Affects Files**: `AGENTS.md`, `CLAUDE.md`, `.agents/skills/`, `.codex/agents/`, `.codex/config.toml`, `scripts/sync_codex_config.dart`, `test/core/config/codex_config_test.dart`.

### MOD-DEC-PROD-002: 21 More Products, and Bundled Photos Named After Their URL
**Date**: 2026-12-19
**Status**: Already live in Supabase; the bundle matches it exactly (66 products, every field and every photo).
**Request**: Ship the finished product update with working offline photos.
**Finding**: Photos uploaded with a content hash in the name (`prod-041-30075db78f45.jpg`) were bundled under other names (`prod-052.jpg`, `kisocare_vitamin_c_30_serum.jpg`). Offline, the app looks for the last part of the image URL, so 32 products would have shown the placeholder.
**Decision**: Adds `prod-052` … `prod-073` (no `prod-066`) and new photos for `prod-039`, `prod-041` … `prod-045` and `prod-047` … `prod-051`. The bundled file is always named exactly as in the URL; the 32 files were renamed and their content is unchanged. An integrity test fails when a product has no bundled photo under that name. `admin/upload_images.js` uses the new names, so running it keeps the live URLs.
**Impact**: When a photo is replaced in Supabase under a new name, download it to `assets/images/products/` under that same name and remove the old file.
**Affects Files**: `assets/data/master_products.json`, `assets/images/products/`, `admin/upload_images.js`, `test/data/master_products_json_integrity_test.dart`.

### MOD-DEC-PROD-001: 12 Products Added to the Master List
**Date**: 2026-12-18
**Status**: Applied to the live Supabase project on 2026-12-18; bundle regenerated.
**Request**: Extend the master list with 12 more products.
**Decision**: `supabase/07_add_products.sql` adds `prod-040` … `prod-051` (45 master products in total). Texts, schedules and images were approved by the admin.
- Boben Ectoin was skipped: it is already `prod-027`.
- The Zero Pore Pad, the 12.5% lactic acid serum and Ret-Avit are evening-only, at most twice a week.
- Ret-Avit (tretinoin) is a prescription medicine, included at the admin's request. Both comments say so and warn about pregnancy and sun exposure; keep those warnings in any later edit.
- The Shumage cream contains retinol but is filed as a moisturizer, so the retinoid incompatibility rules do not cover it. Its comment mentions the retinol.
- Vitamin C ingredients follow the published list for KisoCare No.034.
- The FANKOL and numbuzin images were recreated with an image generator from shop photos; the others are shop or ingredient-database photos. Usage rights were not checked.
**Impact**: Existing custom products are not converted, so a user can hold both a custom and a master copy of the same item (the merge is specified in PRD UC-24). New slot orders follow the previous maximum, so existing products keep their relative order.
**Affects Files**: `supabase/07_add_products.sql`, `assets/data/master_products.json`, `assets/images/products/` (12 new), `admin/upload_images.js` (optional product ids; uploads only when run directly), `admin/test/upload_images.test.js`, `test/data/master_products_additions_test.dart`.

### MOD-DEC-SUP-002: Release Builds Take Supabase Settings from a Committed Public File
**Date**: 2026-12-18
**Request**: The installed 1.5.4 app did not show a live Supabase change.
**Finding**: The release-prep steps and the GitHub Pages workflow ran `flutter build` without the Supabase defines, so `SupabaseConfig.url` was empty and the app silently fell back to its bundled JSON.
**Decision**: `config/supabase_public.json` (project URL + `anon` key only) is committed, and every release build, the Pages deploy and the VS Code launch configurations pass `--dart-define-from-file=config/supabase_public.json`. A missing file fails the build. `credentials.json` stays git-ignored and is for the admin tool only.
**Rationale**: The `anon` key is public by design (it ships inside every client). On this date RLS was on for every table, with `SELECT` policies only, so the key can read master content and change nothing. Keep it that way: adding any `anon` write policy now exposes the database.
**Supersedes**: the "not hardcoded" note in MOD-DEC-SUP-001.
**Affects Files**: `config/supabase_public.json`, `scripts/build_release.ps1`, `.github/workflows/deploy-pages.yml`, `.vscode/launch.json`, `CLAUDE.md`, `AGENTS.md`, the `release-prep` skill, `test/core/config/supabase_build_config_test.dart`.

### MOD-DEC-SORT-002: Serum sub-categories re-ranked to match the curated routine
**Date**: 2026-12-18
**Status**: Applied to the live Supabase project on 2026-12-18; bundle regenerated.
**Request**: The recommended morning order should equal the curated reference order.
**Decision**:
1. `supabase/06_serum_priority_order.sql` adds a **Resorcinol** (רזורצינול, `sub-resorcinol`) serum sub-category and re-ranks `cat-serum`: Glutathione → Resorcinol → Vitamin C → Argireline → Tranexamic → Azelaic → Tea tree → Licorice → Peptides → Galactomyces → Bifida → Bakuchiol → Niacinamide → NAD+ → Centella → PDRN (Unclassified stays last). Data only; `ProductSorter` is unchanged.
2. The ranking is shared by the morning and evening slots, as before. Slot-specific ranks were considered and rejected: they need a schema change and an app release, and the curated evening routine wants the same serum order.
3. Creams that are applied among the serums (a brightening lotion, a 5% tranexamic acid cream) are filed under `cat-serum` (Resorcinol, Tranexamic acid), not handled by a name-based sorter rule.
**Rationale**: Categories always sort before sub-categories, so no serum ranking can lift a moisturizer above a serum; filing such products as serums does. Both sub-categories match the products' actives. Resorcinol exists because the lotion's main brighteners (4-butylresorcinol, phenylethyl resorcinol) had no sub-category of their own; it has no classifier keywords, so it is only ever chosen by hand. It was first added as "Brightening" (`sub-brightening`) and renamed the same day, before any product, rule or release used it.
**Impact**: The recommended order changed for every user without a manual order. Existing manual orders still win. Apps built without the Supabase settings (1.5.4 and the web build of that time) need a new release to pick it up — see MOD-DEC-SUP-002.
**Affects Files**: `supabase/06_serum_priority_order.sql` (new), `test/domain/services/serum_priority_order_test.dart` (new; applies the SQL's values to the bundle and checks both slots), `doc/skincare-tracker-prd.md` §15.1.

### MOD-DEC-CUSTOM-EDIT-001: Editing a custom product from the shelf works from the full stored product
**Date**: 2026-12-18
**Request**: Bug found by code reading — opening a custom product from the shelf (`CollectionScreen`), product browse (`ProductSelectionScreen._openProductDetail`) or category review, tapping the pencil and saving threw before anything was written. The edit was lost with no message.
**Decision**: `AddCustomProductSheet._save()` read `widget.initialProduct!.photoKey` whenever `_isEditing`, but `initialProduct` is null when the sheet was opened with `viewProduct`. Fixing the throw alone would have exposed further losses on the same path, so all of them were fixed together, each test-first:
1. **One source for the stored product**: `_storedProduct` (`initialProduct`, else the loaded `UserCustomProduct`) supplies the photo key and the per-locale comment map. The pencil waits for that load before switching to edit mode and fills the form from it (`_fillFromStoredProduct`, shared with the `initialProduct` path). `MasterProduct` is lossy here: no frequency for a product in no slot, comments flattened to two fields. If the stored product cannot be found, the photo key is taken from `viewProduct.imageAsset`, so the photo is still kept.
2. **Photo controls**: the stored photo is now loaded into the edit form on this path, so "replace" and "remove" are available. After a photo is saved, `userPhotoProvider(key)` is invalidated; the key does not change on replacement, so thumbnails kept showing the old photo.
3. **Slots**: a slot whose toggle the user did not touch keeps its current selection. `UserCustomProduct.inMorning/inEvening` says where the product *may* be used, `ProductSelection` where it *is* used; re-applying the former on every save switched a slot back on after it was switched off on the shelf. Schedule seeding and the order-override sync run only for slots actually in use.
4. **Fresh reads**: the save reads selections and schedules through `RoutineService`, not from `ref.read(provider).valueOrNull`. `allSchedulesProvider` is not watched on the shelf, so it could still be loading there; "not loaded" was taken for "no schedule" and a second, default schedule row was written.
**Rationale**: Points 2 (cache), 3 and 4 are in code shared with the `initialProduct` path, so that path gets the same fixes. Waiting for the stored product is a local database read; editing from partial data and repairing it at save time would have had to tell user edits apart from missing fields.
**Affects Files**: `lib/features/setup/add_custom_product_sheet.dart`, `test/features/setup/add_custom_product_sheet_edit_from_view_test.dart` (new), `doc/FUNCTIONALITY.md`.

### MOD-DEC-SHELF-ORDER-001: My Products/shelf additions must sync into existing order overrides
**Date**: 2026-08-02
**Request**: User report — adding new products from "my shelf" (the My Products tab / `ProductSelectionScreen` in browse mode) always appended them to the end of the morning routine instead of placing them in the correct admin-sorted position.
**Decision**: Root cause: `ProductSelectionScreen._setSlot` selected products via a direct `upsertSelection` call and never touched order overrides, unlike the guided add-product flow (`AddProductFlowScreen`) which goes through `RoutineService.addProduct` — the only path that inserted a newly-selected product into any existing global/per-day order override at its admin-sorted position. Without that sync, `RoutineResolver.resolve` sorts any product missing from an active override AFTER every id the override DOES list, so it silently falls to the end. Extracted the insertion logic from `addProduct` into a new public `RoutineService.syncProductIntoOrderOverrides({master, productId, slot})`; `addProduct` now calls it internally, and `ProductSelectionScreen._setSlot` calls it directly after selecting a product (required threading `MasterContent master` through `_toggleProduct`/`_setTiming`/`_setSlot`/`_buildBrowse`/`_buildGuided`).
**Rationale**: Reusing the existing, already-tested insertion algorithm (rather than duplicating it in the UI layer) keeps the two selection paths (guided flow, shelf toggle) behaviorally identical with one source of truth. Test-first: a widget test with a pre-seeded global order override confirmed the shelf path never called `upsertOrderOverride` (RED), then verified the fix inserts at the correct position (GREEN).
**Affects Files**: `lib/domain/services/routine_service.dart` (new `syncProductIntoOrderOverrides`, `addProduct` refactored to call it), `lib/features/setup/product_selection_screen.dart` (`master` threaded through the selection call chain; `_setSlot` calls the sync), `test/features/setup/product_selection_screen_test.dart` (new group + `_FakeUDR.watchOrderOverride` fixed to return `null` instead of throwing), `doc/ARCHITECTURE.md`.

### MOD-DEC-STREAK-001: Longest streak is an all-time record recomputed from full history (no persistence)
**Date**: 2026-07-07
**Request**: User report — after updating to v10 (1.5.1) both the current streak and the "record" streak showed 0 despite a long history.
**Decision**: `StreakCalculator.compute` now derives `longestStreak` from a **forward scan of the entire day-record history** (`_allTimeLongestStreak`): Sun–Sat weeks from the oldest record through the week containing effective-yesterday; a week with ≥4 slot-misses breaks the run (contributes 0 days); a week with ≤3 misses adds its scheduled-day count (graced misses included); weeks with no records contribute 0 but do not break a run; the final week is evaluated only through yesterday. `currentStreak` and `missesThisWeek` are unchanged (existing backward walk). Chose pure recomputation over wiring the existing-but-unused `SettingsRepository.getLongestStreak/setLongestStreak` persistence: day records are the durable source of truth (never deleted by normal use), recomputation is trivially cheap at this data size, and a pure function stays exhaustively unit-testable. The `'longest_streak'` SharedPreferences key remains reserved/unused (documented in ARCHITECTURE).
**Rationale**: The old `longestStreak` was the running max of the *current-streak* backward walk, which stops at the first streak break — so it always equaled `currentStreak` and collapsed to 0 on every reset. The v10 update was coincidental timing: the v9→v10 diff contained no streak/data/migration changes (schema 17 in both); the user's current streak legitimately reset under the UC-13 grace rule (≥4 misses in the current week), and the bug dragged the displayed record down with it. With the fix the true record reappears retroactively from history — no data restoration needed.
**Affects Files**: `lib/domain/services/streak_calculator.dart`, `test/domain/streak_calculator_test.dart` (new group "longestStreak — all-time record streak (bug fix)"), `doc/{ARCHITECTURE,FUNCTIONALITY,UI_DESIGN}.md`.

### MOD-DEC-AUDIT-002: Audit Phase 3 — low-severity cleanup & hygiene
**Date**: 2026-07-06
**Request**: Complete the deferred Phase 3 of the 2026-07 audit (see MOD-DEC-AUDIT-001 for Phases 1–2).
**Decision**:
1. **Pro-removal dead code deleted**: `paoCalculatorProvider`, the entire dead PAO stack (`pao_calculator.dart`, `pao_meter.dart`, `pao_tone.dart` + tests — zero consumers), `CollectionScreen` flattened to `ConsumerWidget`, and 26 orphaned l10n keys (`premium*`, `lifecycle*`, `streakPitch*`, `streakMilestone*`, `homeAttention*`, `settingsPro*`, `collectionProBanner`) removed from all three `.arb` files (each verified zero-usage in lib/ and test/ first; `settingsProfile*` keys are live and kept).
2. **Even-spread rule consolidated**: `spreadN7` (schedule_days.dart) is the canonical implementation with the edge guards (`n<=0`→empty, `n>=7`→all); `spreadWeekdays` (default_schedule.dart) delegates to it; `ConflictResolver._spreadN` carries a doc-pointer (it generalizes to arbitrary input sets).
3. **Radiant Dew tokens**: new semantic tokens `success`/`successContainer`/`onSuccessContainer`/`successMuted`, `errorMuted`, and `productFallbackIcon`/`productHeroGradientStart`/`productHeroGradientEnd` (shared by product detail, add-custom sheet, and formerly pao_meter). Week Glance banner colors now use them. New `AppTypography.quicksand()`/`plusJakartaSans()` pass-through helpers: ad-hoc text styles route through AppTypography (18 conversions in week_glance_screen) so a family change propagates from one file; rendering is bit-identical by construction. Welcome-screen confetti palette now uses brand tokens; its remaining sunset-gradient/alpha-white values are documented as intentional one-off scene art (no token equivalents exist).
4. **Sync script**: `_anyItemChanged` compares canonical (recursively key-sorted) JSON — key order can no longer cause spurious bundle rewrites. Verified idempotent against live Supabase.
5. **Orphan photo sweep**: new `sweepOrphanSkinPhotos` (photo_orphan_sweeper.dart) deletes `skin_*`-prefixed photos referenced by no skin log (v17 migration casualties); strictly never touches `custom_product_*`. Runs once via `startupMigrationProvider` (user schema v2→v3, versioned steps).
6. **CI/tooling**: `deploy-pages.yml` pins `flutter-version: 3.44.0`; `upload_images.js` gets a friendly missing-credentials guard + `encodeURIComponent(productId)`; admin `app.js` fetch-card IDs get a random suffix (Date.now collision).
7. **Doc staleness from the Pro removal fixed**: ARCHITECTURE provider table / file tree (isProDemoProvider, feature_flags.dart, paoCalculatorProvider, pao files), PremiumScreen row marked removed; UI_DESIGN S15 + Shelf descriptions; FUNCTIONALITY collection-tab section rewritten to the shipped flat-list reality (CollectionItem.status/paoMonths stay in the data model + export for forward compatibility).
**Rationale**: Pure hygiene — zero behavior change intended anywhere except the one-time orphan sweep; typography/color conversions preserve exact rendering by construction (pass-through helpers, same hex values behind tokens).
**Affects Files**: `lib/core/theme/{app_colors,app_typography}.dart`, `lib/shared/providers/root_providers.dart`, `lib/features/{home/week_glance_screen,welcome/welcome_screen,collection/collection_screen,collection/product_detail_screen,setup/add_custom_product_sheet}.dart`, `lib/domain/services/{schedule_days,default_schedule,conflict_resolver,photo_orphan_sweeper}.dart`, deleted `lib/domain/services/pao_calculator.dart` + `lib/shared/widgets/pao_meter.dart` + `lib/domain/enums/pao_tone.dart` (+tests), `lib/core/l10n/app_{he,en,he_MA}.arb` (+generated), `scripts/sync_from_supabase.dart`, `.github/workflows/deploy-pages.yml`, `admin/{upload_images.js,public/app.js}`, `doc/{ARCHITECTURE,FUNCTIONALITY,UI_DESIGN}.md`, `test/domain/services/photo_orphan_sweeper_test.dart` (new).

### MOD-DEC-AUDIT-001: Whole-codebase audit — 20+ correctness/robustness fixes (high + medium severity)
**Date**: 2026-07-05
**Request**: Full-project review for bugs and needed refactors; fix everything high + medium severity (low-severity cleanup documented but deferred).
**Decision** (grouped; each fixed test-first):
1. **DB migrations (crash)**: `skin_state` addColumn moved from `from < 3` to `from < 2` (it was added in v2 — a real v2 DB upgrading crashed on duplicate column). More broadly, `m.createTable` creates tables with the CURRENT schema, so all later per-version `addColumn` steps for `user_custom_products` / `category_overrides` now only run when the table pre-existed (`from >= 4` / `from >= 8`); the raw `comment_json` ALTER became `m.addColumn`. New replay harness `test/data/app_database_upgrade_replay_test.dart` downgrades a current-schema DB file to v2/v3/v4/v8/v16 shapes and replays `onUpgrade` for real.
2. **IncompatibilityChecker**: (a) `_matches` now honors user `CategoryOverride`s (new optional `categoryOverrides`/`subCategoryOverrides` params threaded from all 7 call sites; helper `categoryOverrideMaps` in `category_helpers.dart`) — conflict detection now agrees with the category the user sees, mirroring `ProductSorter`. (b) Canonical-pair dedupe inside `_checkPairs` — a rule matching both orderings (e.g. X×X) emitted the same logical pair twice/4×. Dedupe is scoped per slot-check so a withinSlot pair present in both slots still reports once per slot. `productA` is the entityA-matching product.
3. **UC-17 merge**: muted conflicts now use the same guarded merge as every other entity (archive never un-mutes local); `categoryOverrides` were silently DROPPED by `MergeSession.complete()` — now merged and carried through.
4. **UC-18 reconciliation**: the same-version early-out now still computes `newlyDeprecatedSelected` (admin deprecating a product without bumping contentVersion reaches S14), skipping only the new-products diff.
5. **Calendar (S6)**: "today"/month selection now use `DayBoundaryService` (6:00am rule) instead of raw `DateTime.now()`; month-nav chevrons are explicit direction-aware icons with `textDirection: ltr` per the project chevron rule (previously double-mirrored bare icons — visually OK but fragile and rule-violating).
6. **SSOT**: `conflictAutoFixProvider`'s heal path reads/writes schedules via `routineServiceProvider` (was `userDataRepositoryProvider`).
7. **Export stamps**: `exportAllData` stamps the real app version + master content version (injected callbacks on `UserDataRepositoryImpl`; provider wires `PackageInfo` + master manifest; throwing source degrades to `'unknown'`, never `'1.0.0'`). Archive manifest uses the same value.
8. **Master bundle**: regenerated via `sync_from_supabase.dart` — the live Supabase RPC already emits per-product `subCategoryId` + `subcategories`; the bundle was stale (0 of 33 products had it), so subCategory-targeted rules could never match master products in the offline fallback. (The audit finding "Supabase never emits subCategoryId" was based on the outdated `supabase/*.sql` snapshots — the live schema is ahead of those files.)
9. **Admin server**: loopback bind, same-origin CORS, payload-shape validation on both write endpoints (they overwrite canonical bundled assets), async error forwarding on `/api/scrape`, app exported listen-free for tests (`admin/test/server.test.js`).
10. **Photo flows**: missing `mounted` guards after awaits in `weekly_skin_reminder_card` and `skin_log_entry_screen` (repos captured before async gaps so saves complete after navigation); web photo storage converts `QuotaExceededError` to typed `PhotoStorageQuotaException` with best-effort rollback, surfaced as a localized SnackBar (`photoStorageFullError`).
11. **Per-day order**: `orderForDay` uses `getEffectiveOrderOverride(slot, weekday)`; `weekGlance` deliberately stays global-only (one row order per slot per week — per-day order is unrepresentable in a matrix; documented in code).
12. **Repository**: `replaceAllData` day-record import went O(records×products×table-scan) → direct upserts + one-pass `_recomputeAllProductUse()`; `deleteCustomProduct` is a targeted `UPDATE … SET is_deprecated` (was full-row read-then-upsert, losing concurrent edits); `deleteOrderOverride`/`deletePerDayOrderOverride` are single-statement DAO deletes; `clearRoutineData` keeping the shelf is documented as intentional (tested behavior).
13. **UI cleanup**: `ProductDetailScreen` stripped of unreachable Pro-era draft/save machinery (now a read-only `ConsumerWidget`); hardcoded Hebrew literals localized (`scheduleProductsOnDay`, `scheduleNotUsedOnDay`, `scheduleViewByDays/Products`, `detailRoutineLabel/FrequencyLabel`, slot inline names) — English Play-Store users saw Hebrew; week-glance matrix product names use the `_isLikelyLatin` bidi guard (forced LTR garbled Hebrew custom names).
14. **Providers**: every `ref.watch` in async provider bodies moved before the first `await` (`allProductsProvider`, `dailyRoutineProvider`, `slotManualOrderChangesProvider`, `weekGlanceProvider`, `dayWarningsProvider`); `weekGlanceProvider` also watches `categoryOverridesProvider` (its conflicts now depend on it). Schedule-setup priority-day init waits for all inputs to emit (was locking in "today" on an early master-only build — a real, date-dependent test failure on Sundays). Master-content `refresh()` is now also fired on app resume (offline cold start no longer pins bundled content for the whole session).
15. **e2e robustness**: admin spec backs up/restores `master_products.json` (was leaving the generated artifact dirty on failure — breaking the release-prep drift guard); dialog waits register handlers before clicks and dismiss inside the handler; `schedule.spec.ts` taps summary CTAs by exact label instead of `.first()` button heuristics; `selectProduct` uses a positive `waitFor` after the settle grace instead of a lone 300ms sleep.
**Audit findings explicitly REJECTED as false positives** (pinned with regression tests where cheap):
- "`sameDayAcrossBoth` should only match cross-slot pairs" — PRD §UC-4b line 173 says *either slot × either slot*; same-slot pairs ARE same-day co-occurrences. Pinned in `incompatibility_checker_test.dart`.
- "`missesThisWeek` is broken on Sundays (always 0)" — correct by design: UC-13 grace is per Sun–Sat week and resets on Sunday. Pinned in `streak_calculator_test.dart`.
- "Android photos never downscaled (`minWidth`/`minHeight` misuse)" — those are `flutter_image_compress`'s only sizing params; they bound the short side to 1080.
- "Calendar chevrons point the wrong way for Hebrew users" — the double-mirroring (icon auto-mirror × RTL row order) rendered correctly; the violation was of the explicit-chevron rule, not of UX.
**Rationale**: All fixes follow existing patterns (guarded merge, `ProductSorter` override maps, `_isLikelyLatin`, targeted DAO statements) rather than inventing new mechanisms. Verification gate: `flutter analyze` clean, full `flutter test` (897), Playwright e2e, admin jest (45).
**Affects Files**: `lib/data/local/database/app_database.dart`, `lib/domain/services/{incompatibility_checker,export_import_service,reconciliation_service,routine_service,category_helpers,week_glance_builder}.dart`, `lib/data/repositories_impl/user_data_repository_impl.dart`, `lib/data/local/database/daos/{order_overrides,user_custom_products,product_use_timestamps}_dao.dart`, `lib/data/local/photo_storage/photo_repository_web.dart`, `lib/domain/repositories/photo_repository.dart`, `lib/shared/providers/root_providers.dart`, `lib/features/calendar/calendar_screen.dart`, `lib/features/collection/product_detail_screen.dart`, `lib/features/setup/{schedule_setup_screen,product_selection_screen}.dart`, `lib/features/home/{daily_home_screen,week_glance_screen}.dart`, `lib/features/home/widgets/weekly_skin_reminder_card.dart`, `lib/features/journal/skin_log_entry_screen.dart`, `lib/core/l10n/app_{he,en}.arb` (+generated), `assets/data/master_products.json` (regenerated), `admin/server.js`, `admin/test/server.test.js` (new), `test/playwright/{admin/admin.spec.js,tests/schedule.spec.ts,helpers/flutter.ts}`, plus new/extended tests across `test/`.

### MOD-DEC-SSOT-001: Products single source of truth — RoutineService owns merged catalogue + custom CRUD
**Date**: 2026-07-01
**Request**: Custom products were invisible to several `RoutineService` methods (order chip, day warnings, default schedules) because each call site had to pass `extraProducts` manually and some forgot to. `ReconciliationService` used the `addedInVersion` semver string to detect "new" master products, a fragile approach. Screens called `userDataRepositoryProvider` directly for custom-product CRUD, bypassing the single-source-of-truth rule.
**Decision**: Six coordinated changes:
1. **`RoutineService` owns the merged product catalogue.** New `allProducts(MasterContent)` and `watchAllProducts(MasterContent)` return `[...master.products, ...customProds.map(toMasterProduct())]`. All internal derived reads (`orderForDay`, `_resolveForWeekday`, `manualOrderChangesForSlot`, `warningsForDay`, `weekGlance`, `addProduct`, `fixProblems`, `buildRoutineSummary`, `ensureDefaultSchedules`) now call `allProducts` internally. The `extraProducts` parameter is removed from every method signature and every call site. Exception: `healStaleAutoSpreadSchedules` is master-only by design (custom products have no frequency rule to heal).
2. **`RoutineService` owns custom-product CRUD.** Added `watchCustomProducts()`, `getCustomProduct(id)`, `upsertCustomProduct(p)`, `deleteCustomProduct(id)` as pass-throughs on the service. `deleteCustomProduct` preserves the existing soft-delete (sets `isDeprecated = true` and deselects slots); hard-delete only occurs via `deleteAll()` during import/replace. Screens and sheets call the service, not `userDataRepositoryProvider`, for custom products.
3. **`allProductsProvider`** (`StreamProvider<List<MasterProduct>>`) is added to `root_providers.dart` as the canonical merged product stream for every screen. `customProductsProvider` is updated to delegate to `routineServiceProvider.watchCustomProducts()`.
4. **`MasterProduct.editable`** is a new stored `bool` (default `false`). Custom products carry `editable = true`. This is the single UI indicator for "user-authored product". All code that previously branched on `addedInVersion == 'custom'` now reads `editable`.
5. **`addedInVersion` field removed** from `MasterProduct`, the cache serializer (`SharedPrefsMasterContentCache`), and `UserCustomProduct.toMasterProduct()`. The Supabase column/RPC drop is staged in `supabase/05_drop_added_in_version.sql` for the next release; in-the-wild v8 clients still parse the key, so the live RPC is not altered yet. The bundled JSON retains the now-ignored key until release-time regen.
6. **`ReconciliationService` new-product detection** now diffs the current master product-ID set against a persisted ID snapshot (`SettingsRepository.getKnownProductIds()/setKnownProductIds()`). `acknowledgeUpdate(version, masterProductIds)` persists the snapshot. The `addedInVersion` semver comparison is gone.
**Bugs fixed as a result**: custom products now correctly appear in the Order Customization "manual changes" chip, in day-warning conflict/overuse detection, and receive default spread schedules via `ensureDefaultSchedules`.
**Rationale**: Passing `extraProducts` at every call site was error-prone (MOD-DEC-SUM-002 had to add the parameter; several other methods still lacked it). Moving the merge into the service makes it impossible to forget. The `addedInVersion` field was never a reliable "new product" signal (it is a content-version string, not a boolean flag); an explicit ID snapshot is both clearer and cheaper to evaluate.
**Alternatives Rejected**: Merging custom products into `MasterContent` at load time (couples two independent data domains — master content is admin-authored and bundled; custom products are user data); keeping `extraProducts` with a lint rule (lint rules are opt-in; the service contract is enforced at compile time); hard-deleting `addedInVersion` from Supabase immediately (in-the-wild v8 clients would crash parsing the RPC response if the column vanishes).
**Affects Files**: `lib/domain/entities/master_product.dart` (`editable` added, `addedInVersion` removed), `lib/domain/services/routine_service.dart` (`allProducts`/`watchAllProducts`, CRUD pass-throughs, `extraProducts` removal), `lib/domain/services/reconciliation_service.dart` (ID-snapshot detection), `lib/data/cache/shared_prefs_master_content_cache.dart` (`addedInVersion` removed from serializer), `lib/shared/providers/root_providers.dart` (`allProductsProvider`, `customProductsProvider` delegation), all screens/sheets previously calling `userDataRepositoryProvider` for custom products, `supabase/05_drop_added_in_version.sql` (new, staged), `test/domain/services/routine_service_test.dart`, `test/data/cache/shared_prefs_master_content_cache_test.dart`, `doc/ARCHITECTURE.md`, `doc/DECISIONS.md`, `doc/FUNCTIONALITY.md`, `CLAUDE.md`.

### MOD-DEC-MASTER-SYNC-001: Resync stale bundle from Supabase, self-heal stale schedules, custom products on Order screen
**Date**: 2026-06-30
**Request**: User reported (a) the sub-category dropdown empty for every product, (b) prod-007 (a sunscreen) stuck at "3×/week" though Supabase says daily, and (c) the Order screen showing fewer products than Week Glance. Also asked whether the bundled JSON is worth keeping given recurring drift.
**Decision**: Four-part fix, all on `main` (user-authorized), bundle kept as the offline-first fallback but treated as a **generated artifact**:
1. **Regenerate the bundle** via the existing `scripts/sync_from_supabase.dart` (Supabase-wins-per-id). A full Supabase-vs-bundle diff confirmed the drift was: `subCategoryId` missing on all 33 products + prod-007 morning `weeklyMax 3`→`daily` (the only config drift) + brand/ingredients/barcodes enrichment + `imageAsset` flipped to Supabase Storage URLs. The URL switch is **not** an offline regression: `ProductThumb`/`product_detail_screen` map a remote URL's basename to `assets/images/products/<basename>` as the offline placeholder, and all 33 basenames have a matching local asset (verified). **Script fix:** `_mergeById` previously replaced matched items wholesale, which silently dropped the bundle-local subcategory `keywords` array (no Supabase column) and broke `ProductClassifier`. Changed it to merge per-key (`{...local, ...remote}`): Supabase wins each shared key, local-only keys (`keywords`) survive. The sync is idempotent (second run = no diff). To be wired into `release-prep` with a `git diff --exit-code assets/data/` guard so it can't silently rot.
2. **Cache key bump** `master_content_cache_v1`→`v2` (`SharedPrefsMasterContentCache`), purging the legacy key on write/clear. Needed because the existing cache guard only discards on `contentVersion` decrease, and the version stayed `1.1.0` while schema content (subcategories) changed — so a stale null-subcategory cache would otherwise survive.
3. **Self-heal migration** `RoutineService.healStaleAutoSpreadSchedules({master})`: for any **selected** product whose **current** master rule is `DailyRule` and whose stored `WeekdaySchedule` row equals exactly `spreadN7(n)` for its own size, promote it to all-7. Fixes prod-007 (a stale `spreadN7(3)={0,2,4}` row that, per `effectiveDays`, otherwise wins over the corrected daily rule). Empty (suppressed), all-7, and hand-picked rows are left untouched; custom products are out of scope. Run once via `startupMigrationProvider` gated on the previously-unused user schema version (`<2` → run → set 2), watched fire-and-forget in `SkincareApp`.
4. **Order screen custom products**: `OrderCustomizationScreen` now watches `customProductsProvider` and `_sortedProducts` iterates `[...master.products, ...custom]`, matching every other routine surface. Persisted overrides already key by product-id string, so dragging a custom product works with no schema change.
**Rationale**: Drift is a process problem, not a reason to drop offline support; regenerating + automating the existing script is the single-source-of-truth fix. The schedule cap is user-data that the content fix alone can't reach (explicit row wins), so a guarded one-time heal is required; the `spreadN7`-exact-match heuristic only ever clears machine-generated rows.
**Accepted tradeoff**: a user who *deliberately* picked days that happen to equal a spread (must include day 0, e.g. Sun/Tue/Thu) on a now-daily product is reset to all-7 by the one-time pass. Judged acceptable (runs once; daily products only; exact-spread only).
**Alternatives Rejected**: deleting the bundle and fetching only at runtime (breaks first-launch-offline + offline-first guarantee); hand-editing the JSON (reintroduces drift); deleting the schedule row via a new repo method (would break ~30 `UserDataRepository` test fakes — upserting all-7 is effect-equivalent for a daily product and needs no interface change); adding a bespoke guard flag to `SettingsRepository` (the user schema version already exists and was unused).
**Affects Files**: `scripts/sync_from_supabase.dart` (per-key merge), `.claude/skills/release-prep/SKILL.md` (Phase 0 sync + drift guard), `assets/data/master_products.json` (regenerated), `lib/data/cache/shared_prefs_master_content_cache.dart`, `lib/domain/services/routine_service.dart`, `lib/shared/providers/root_providers.dart`, `lib/app.dart`, `lib/features/setup/order_customization_screen.dart`, `test/data/cache/shared_prefs_master_content_cache_test.dart`, `test/domain/services/routine_service_test.dart`, `test/features/setup/order_customization_screen_test.dart`, `doc/ARCHITECTURE.md`, `doc/DECISIONS.md`.

### MOD-DEC-MANUAL-ORDER-002: Relocate manual-order chip to the order screens (supersedes -001's placement)
**Date**: 2026-06-27
**Request**: Move the manual-changes indication off Daily Home and onto the screens that control product ordering — the onboarding per-slot order screens titled "סדר המריחה בבוקר/בערב" — using the same bottom-sheet popup. (User decisions: onboarding order screens only; the chip+popup **replaces** the existing "איפוס לסדר המומלץ" reset.)
**Decision**: Removed the Daily Home wiring and its day-filtered read. Replaced `RoutineService.manualOrderChanges({slot, weekday})` + `revertEffectiveOrder` with `manualOrderChangesForSlot({master, slot})`, which sorts the **full selected slot set** (not day-filtered — matching the order screen's reorderable list) two ways: by the slot's **global** `OrderOverride` and by `ProductSorter.adminComparator`, reporting products whose index differs (`MovedProduct.targetPosition` = recommended position). Revert is a plain `deleteOrderOverride(slot)`. New `slotManualOrderChangesProvider(Slot)` (master products only — the order screen does not list custom products) feeds a `ManualOrderChip` placed on the "general order" row of the onboarding `_OnboardingOrderHeader` layout, pushed to the end (left in RTL); a single leading info icon (the reorder-arrows icon was dropped). The chip opens `showManualOrderSheet(slot, onReverted:)`; `onReverted` clears the screen's `_localOrder[slot]` so the list visually resets. The advanced-options panel's global reset button was removed (replaced by the chip+popup); the per-day reorder section and the standard (Settings) order screen's own reset are unchanged.
**Rationale**: The order screen is where ordering is actually controlled, so the indicator + revert belong there; on Daily Home it duplicated information the user can't act on in context. Full-slot global scope matches exactly what that screen displays and edits, so the count is truthful. Still a pure derived read over the existing `OrderOverride` row, routed through `RoutineService` per §3.0.
**Alternatives Rejected**: Keeping it on Daily Home (user reversed that); also adding it to the Settings edit-order screen (out of scope per user — onboarding screens only); keeping the day-filtered computation (would undercount vs. the full slot list shown on the order screen).
**Affects Files**: `lib/domain/services/routine_service.dart`, `lib/shared/providers/root_providers.dart`, `lib/features/setup/order_customization_screen.dart`, `lib/features/home/daily_home_screen.dart` (reverted), `lib/shared/widgets/manual_order_sheet.dart`, `lib/shared/widgets/manual_order_chip.dart`, `test/domain/services/routine_service_test.dart`, `doc/ARCHITECTURE.md`, `doc/FUNCTIONALITY.md`, `doc/UI_DESIGN.md`.

### MOD-DEC-MANUAL-ORDER-001: Daily Home manual-order chip + revert sheet (superseded by -002)
**Date**: 2026-06-27
**Request**: On Daily Home, indicate per slot (Morning/Evening separately) when the routine order is a manual override, show only when changes exist, and let the user open a sheet listing the changed products and revert to the app's automatic order. Counts and products must be real data.
**Decision**: Added two derived members to `RoutineService` (the single source of truth for routine reads/writes): `manualOrderChanges({master, slot, weekday})` → `ManualOrderChanges {hasOverride, isGlobalScope, weekday, moved: List<MovedProduct{product, targetPosition}>}`, and `revertEffectiveOrder({slot, weekday})`. `manualOrderChanges` resolves the slot for the day twice — once with the effective override (`getEffectiveOrderOverride`), once with the order it would fall back to on revert (a per-day override falls back to the global order; a global override falls back to the admin/recommended order) — and reports the products whose index differs, tagged with their 1-based position in the post-revert order. `revertEffectiveOrder` deletes exactly the one override in effect: the per-day row if one exists for that weekday, otherwise the global row. A `manualOrderChangesProvider((date, slot))` (resolving against master **+ custom** products, like `dailyRoutineProvider`) feeds a slot-tinted outlined `ManualOrderChip` inserted between the slot header and the product list, shown only when `moved` is non-empty. The chip opens `showManualOrderSheet`, which lists each moved product (thumbnail + name + brand + recommended-position badge) and a "ביטול השינויים הידניים" button.
**Revert scope (confirmed with user)**: revert removes whichever override is *in effect* — if today's order comes from the general (all-days) order, every day returns to automatic; if from a day-specific order, only that day reverts. Chosen over a "today-only" revert (which would require synthesising a per-day "pinned automatic" row) as the literal, predictable meaning of "remove that override".
**Rationale**: Keeps the indicator a pure read over existing `OrderOverride` rows — no new persisted state, no new schema. Deriving `moved` against the *post-revert* order (not always admin) makes the chip honestly preview what revert will do. Routing the read + write through `RoutineService` honours the §3.0 single-source-of-truth rule.
**Alternatives Rejected**: Storing a separate "is-manual" flag (redundant with `OrderOverride`); diffing only against the admin order (would misreport for a per-day override layered on a global one); computing the diff in the widget/provider (bypasses the scheduler contract); today-only revert (added complexity, can itself look like a manual change).
**Affects Files**: `lib/domain/services/routine_service.dart`, `lib/shared/providers/root_providers.dart`, `lib/shared/widgets/manual_order_chip.dart` (new), `lib/shared/widgets/manual_order_sheet.dart` (new), `lib/features/home/daily_home_screen.dart`, `lib/core/l10n/app_en.arb`, `lib/core/l10n/app_he.arb` (+ generated), `test/domain/services/routine_service_test.dart`, `test/shared/widgets/manual_order_chip_test.dart` (new), `doc/ARCHITECTURE.md`, `doc/FUNCTIONALITY.md`, `doc/UI_DESIGN.md`.

### MOD-DEC-RACE-001: Flush in-flight writes before navigating from product selection
**Date**: 2026-06-26
**Request**: After selecting/removing products on `ProductSelectionScreen`, tapping the "Next" CTA could navigate to the routine-summary screen before the `upsertSelection` / `_ensureCappedSchedule` / `_resolveSlotConflicts` writes had committed to the DB, causing stale reads in `buildRoutineSummary` or silent skip of the summary screen.
**Decision**: Three-part fix:
1. **Part A — write-drain guard in `ProductSelectionScreen`**: Added `_pendingWrites: Set<Future<void>>` + `_track(op)` + `_flushWrites()` to `_ProductSelectionScreenState`. Every toggle call site that previously discarded its `Future` now passes it through `_track(...)`. The `_V3BottomTray.onNext` closure is now `async` and `await _flushWrites()` before invoking `onDone`/`_goToSchedule`.
2. **Part B — logged retry in `_loadSummary`**: Both `_ProductsWizardScreenState` and `_OnboardingScreenState` replace the bare `catch (_) {}` around `buildRoutineSummary` with a `_tryBuild` helper that logs via `debugPrint`. On a first failure the callers wait `Future.delayed(Duration.zero)` (one event-loop tick) and retry once before falling back to `_afterRoutineSummary()`.
3. **Part C — no other behavioral changes**: Summary screen, scheduler, and schedule screen untouched.
**Rationale**: The root cause is a fire-and-forget write followed by an immediate read. Draining all tracked writes at the CTA boundary is the minimal, correct fix. The logged retry is defense-in-depth: if a race slips through (e.g. via `widget.onDone` which bypasses the screen), the error is now visible in debug output instead of silently routing the user past the summary screen.
**Alternatives Rejected**: Making `_summary` a stream/provider (architectural change, would affect summary screen and scheduler); locking the CTA while writes are pending (poorer UX — user can't tap immediately); catching and ignoring all errors without logging (current state — hides bugs).
**Affects Files**: `lib/features/setup/product_selection_screen.dart`, `lib/features/setup/products_wizard_screen.dart`, `lib/features/onboarding/onboarding_screen.dart`, `test/features/setup/product_selection_write_race_test.dart` (new).

### MOD-DEC-SORT-001: Lotion-before-cream weight rule in the Moisturizer category
**Date**: 2026-06-26
**Request**: In the Moisturizer category, when several products share a sub-category, products whose name contains "Lotion" should come before those containing "Cream" — a lotion is usually lighter than a cream and should be applied first.
**Decision**: Added a name-based weight tier to `ProductSorter.adminComparator` (the single source of truth for admin ordering). The tier sits **between the sub-category tier and the slot `config.order` tier**, and fires only when both products are in `cat-moisturizer` and share the same sub-category grouping (same `effectiveSubId`, where both-null counts as the same group — matching the current bundled data where all moisture products have `subCategoryId: null`). A private `_moistureWeightRank(name)` returns 0 for "lotion", 1 for "cream", and `null` (no opinion) when a name has neither or both keywords. Because slot orders are always unique, the rule must — and does — take precedence over the numeric slot order to have any effect.
**Rationale**: Encodes the lotion-lighter-than-cream heuristic once so newly-added moisture products auto-sort correctly, rather than relying on the admin hand-ordering each one. Pure logic change — no master-data edit needed, since the rule operates on the current null-subcategory data and is conservative (neither/both keyword names are untouched).
**Alternatives Rejected**: Applying the rule to all categories (user scoped it to Moisturizer); making it a tiebreak *after* slot order (would never fire, since slot orders are unique); editing `master_products.json`/Supabase to bake in the order (doesn't future-proof new products).
**Affects Files**: `lib/domain/services/product_sorter.dart`, `test/domain/services/product_sorter_test.dart`, `doc/ARCHITECTURE.md` (§3.0), `doc/FUNCTIONALITY.md`.

### MOD-DEC-REM-001: Fix "new"-dated skin logs + debug force-show for weekly reminder
**Date**: 2026-06-25
**Request**: (1) The Daily Home screen crashed (`FormatException: int.parse("new")`) because some skin-log entries had `date = "new"`. (2) The Settings debug "Resume weekly reminder" action did not make the reminder reappear.
**Decision**:
- **Crash root cause**: `SkinJournalScreen` navigated to the literal route `/skin-log/new`, so GoRouter passed `"new"` as the `:date` param; `SkinLogEntryScreen` persisted it verbatim. Fix: both journal CTAs now push `/skin-log/<today>` via `dayBoundaryServiceProvider.formatDate(effectiveDate)`. Added a defensive `try/catch` around `DayBoundaryService.parseDate(entry.date)` in `_shouldShowWeeklyReminder` so any future malformed row is skipped, not fatal. Added schema migration **v16→v17** deleting rows where `date NOT LIKE '____-__-__'`.
- **Debug reminder**: The reminder is gated by `reminderEnabled && hasRoutine && notSnoozedToday && (forceShow || noPhotoWithin7Days)`. The debug button only re-enabled + un-snoozed, so a photo logged this week silently kept the card hidden. Added in-memory `weeklyReminderForceShowProvider` (StateProvider<bool>) that overrides ONLY the recent-photo gate (not snooze/disabled). Set true by the debug action; cleared automatically when a photo is captured (in the reminder card) and on dismiss/never-show.
**Rationale**: Stable date strings are the matching key for records (UC-17/18); a non-date value corrupts that and crashed the home screen. The force-show flag is in-memory (not persisted) because it is a transient debug/testing affordance that should reset on restart.
**Alternatives Rejected**: Persisting force-show in SharedPreferences (debug-only, should not survive restart); having the debug action delete recent photos (destructive); guarding only at the crash site without a migration (leaves corrupt rows on-device).
**Affects Files**: `skin_journal_screen.dart`, `daily_home_screen.dart`, `weekly_skin_reminder_card.dart`, `settings_screen.dart`, `root_providers.dart`, `app_database.dart` (schemaVersion 17 + migration), `daily_home_screen_test.dart`, `skin_journal_screen_test.dart`, and new e2e `test/playwright/tests/skin-log-photos.spec.ts`.

### MOD-DEC-BAR-001: Barcode Product Lookup via Open Beauty Facts + UPC Item DB
**Date**: 2026-06-15
**Request**: Wire live product lookups into the barcode scanning stub. Query Open Beauty Facts and UPC Item DB in parallel, merge results, and pre-fill AddCustomProductSheet with the retrieved name/brand/image/ingredients.
**Decision**: New `BarcodeProductLookupService` (injectable `http.Client`) queries both APIs concurrently via `Future.wait`. Merge: OBF values preferred, UPC Item DB used as fallback per field. Result mapped to `ScannedProductInfo` value object. `BarcodeScanSheet` converts to `ConsumerStatefulWidget` and gains three new states: `lookingUp`, `productFound`, `productNotFound`. `AddCustomProductSheet` gains optional `prefillFromScan: ScannedProductInfo?` param that pre-fills name (brand+name concatenated), comment (ingredients), and shows a network image preview.
**Rationale**: Both APIs are free and require no API key, making the feature zero-config. Parallel queries minimize latency. Per-field merge maximises data completeness. Pre-filling reduces user effort without locking any field.
**Alternatives Rejected**: Sequential API calls (higher latency); storing network image URL as photoKey (photoKey is for local storage, not remote URLs); auto-selecting category (categories are admin-curated IDs with no reliable mapping from external taxonomy).
**Future APIs**: EAN-Search.org, Go-UPC.com (require keys), Barcode Monster (free, limited) — service is designed for extension.
**Affects Files**: `pubspec.yaml`, `scanned_product_info.dart` (new), `barcode_lookup_service.dart` (new), `barcode_scan_sheet.dart`, `add_custom_product_sheet.dart`, `root_providers.dart`, ARB l10n files.

**Updated 2026-06-17:** Implementation was extended to 5 APIs total (OpenBeautyFacts, OpenFoodFacts, UPCItemDB, InciBeauty, BarcodeSpider). Master-product matching was also added — see DEC-015 for the full lookup strategy.

**Updated 2026-06-23:** The lookup pipeline is now multi-tier and combines the barcode APIs with HTML scrapers (see also MOD-DEC-001, which describes the same scraping technique in the standalone admin tool). `BarcodeProductLookupService.lookup(barcode)` runs three tiers and merges them (first non-null field wins; images concatenated then deduped at the address level, http/https folded):
- **Tier 1 — barcode-capable scrapers** queried with the raw barcode (highest priority for the fields they return). Scrapers expose `supportsBarcodeSearch`; currently `YesStyleScraper` and `IHerbScraper` return `true`. Site-level / Cloudflare-challenge titles are rejected via a name pattern.
- **Tier 2 — the 5 barcode-lookup APIs** above, merged among themselves (priority OBF > OFF > UPC > InciBeauty > BarcodeSpider). **UPC Item DB is still used** (its `description` is mapped to `comment`, not `ingredients`, since it is marketing copy not INCI).
- **Tier 3 — name-only scrapers** augment gaps using the resolved product name (falling back to the barcode if no name yet).

The registered scrapers (`barcodeProductLookupServiceProvider` in `root_providers.dart`) are: `OpenBeautyFactsNameSearchScraper`, `OliveYoungGlobalScraper`, `YesStyleScraper`, `IHerbScraper`, `IncidecoderScraper` (last — fills ingredients/images, lowest brand confidence). iHerb was added as a source on 2026-06-23. Most scrapers are **Android-only** (web CORS blocks the cross-origin HTML fetches and return null on `kIsWeb`). A separate `lookupByName(name, {brand})` entry point powers the manual "find the details for me" flow, querying only the name-search scrapers.
**Affects Files (additions):** `retailer_search_scraper.dart`, `scrapers/{open_beauty_facts_name_search_scraper,olive_young_global_scraper,yes_style_scraper,iherb_scraper,incidecoder_scraper}.dart`.

### MOD-DEC-BAR-002: Cache Version Guard for Master Content
**Date**: 2026-06-17
**Request**: After adding `barcodes` to `master_products.json` and bumping `contentVersion` to `1.0.1`, existing devices still returned 0/33 products with barcodes because `RemoteCachedMasterContentRepositoryImpl.load()` always preferred the SharedPreferences cache over the bundled asset with no version check.
**Decision**: `load()` always loads the bundled asset first (fast — `MasterContentRepositoryImpl` caches the result in-memory), then reads the cache. If the cached `contentVersion` is older than the bundled version (per semantic version comparison), the cache is cleared and the bundled content is used. If the cache is same or newer (Supabase may have pushed a newer version), the cache wins.
**Rationale**: A new app release may add fields to master products (barcodes, ingredients). Without a version guard, users with a cached version from before the field was added would never see the new data until Supabase refreshed. The bundled asset is always the floor; Supabase refresh can push above the floor.
**Affects Files**: `remote_cached_master_content_repository_impl.dart`, `assets/data/changelog.json` (contentVersion `1.0.0` → `1.0.1`), `remote_cached_master_content_repository_test.dart`.

### MOD-DEC-SUP-001: Supabase Remote Product Database
**Date**: 2026-06-15
**Request**: Replace bundled JSON master product list with live Supabase (PostgreSQL + Storage) data source, fetched on S1 entry and cached locally. Product `name` field split into `brand` + `name`.
**Decision**: Add `RemoteCachedMasterContentRepositoryImpl` that composes: (1) `SupabaseMasterContentDataSource` (single RPC call), (2) `SharedPrefsMasterContentCache` (JSON string in SharedPreferences), (3) `MasterContentRepositoryImpl` as bundled first-launch fallback. `MasterProduct` entity gains `brand: String?`. `ProductThumb` gains HTTPS URL branch using `cached_network_image`.
**Rationale**: Offline-first preserved — network never blocks load; cache outlasts sessions; bundled JSON is permanent fallback. Single RPC avoids 4 round-trips. Existing `MasterContentRepository` interface unchanged.
**Alternatives Rejected**: Static file hosting (no admin CRUD UI for images); 4 separate table fetches (extra latency); replacing bundled JSON (loses first-launch offline).
**Affects Files**: `MasterProduct`, `MasterContentRepositoryImpl`, `ProductThumb`, `root_providers.dart`, `main.dart`, `product_selection_screen.dart`, 8 new files.

**Updated 2026-06-23:** Confirmed against `supabase_master_content_data_source.dart` (single `rpc('get_master_content')` call), `remote_cached_master_content_repository_impl.dart`, and `shared_prefs_master_content_cache.dart`. Notes on current behavior:
- Supabase project ref is `ddrxzzeplokmkzizailn`. The URL and anon key are injected at build time via `--dart-define` (`SupabaseConfig.url` / `.anonKey` are `String.fromEnvironment`), not hardcoded.
- `load()` is offline-first and never hits the network: it loads the bundled asset, then prefers the SharedPreferences cache **only if its `contentVersion` is ≥ the bundled version** (the version guard from MOD-DEC-BAR-002); otherwise it clears the stale cache and uses bundled.
- `refresh()` (separate from `load()`) fetches from Supabase and **merges by ID — remote wins on collision, bundled-only items are appended** (so a Supabase lag never drops bundled products), then writes the merged result to cache. The repo implements `RefreshableRepository`.

### MOD-DEC-SUM-003: Unify the "Routine Ready" Summary on a Single `/routine-ready` Route
**Date**: 2026-06-25
**Request**: The summary screen was inconsistent — "not all paths of adding / removing / selecting show the summary screen." The main shelf "add products" path never showed it at all.
**Decision**: Replace the three divergent mechanisms (onboarding in-tree view swap; the never-reached `/add-product` in-tree swap; a bespoke `rootNavigator.push` / `/routine-summary?extra=` for custom add/remove) with **one** go_router route, `/routine-ready` (`RoutineReadyRoute`, `lib/features/setup/routine_ready_route.dart`). The route **builds the summary itself** from `routineServiceProvider.buildRoutineSummary(master, extraProducts: customProducts.map(toMasterProduct))`, renders `RoutineReadySummaryScreen`, and its single CTA hands off to the shelf via `context.go('/collection')`. If the summary can't be built it redirects to `/collection` so the flow never dead-ends. Every routine-changing commit point now `context.go('/routine-ready')` once its mutations are persisted:
- `ScheduleSetupScreen._handleContinue` products-flow branch (was `/today`) — covers the home "add products" button and the Collection "+" FAB (both funnel S1→S2).
- `AddCustomProductSheet._save` (add/edit, when a slot is touched) and both remove/delete flows (was `rootNav.push`/`/routine-summary`). Uses `GoRouter.maybeOf` so plain-`MaterialApp` widget tests stay green.
- `OrderCustomizationScreen._save` `fromSetup` branch (was `/today`) — setup ends with the summary once.
- Onboarding keeps its in-tree summary (well-tested, reliable); only its CTA destination moved to `/collection` via the router's `onFinish`.
The redundant `/routine-summary` route was removed.
**Rationale**: Centralizing the build in the route (a) kills the duplication where each caller re-built the summary, (b) fixes a latent repeat of the MOD-DEC-SUM-002 bug — the custom add/remove callers built the summary **without** `extraProducts`, so any *other* custom product in the routine could still make `buildRoutineSummary` throw, and (c) survives a web refresh (no reliance on `GoRouter` `extra`, which is null after reload). CTA → shelf and "summary after each shelf add/remove, once at setup end" per the product owner's explicit choice.
**Alternatives Rejected**: Passing the pre-built summary via `GoRouter` `extra` (the removed `/routine-summary` approach — loses data on web refresh, re-duplicates the build, keeps the extraProducts bug); migrating onboarding's in-tree swap to the route (working + heavily tested, not worth the regression risk); showing the summary after every individual barcode scan (a scan is mid-session, not a commit point — it surfaces at the S2 continue instead).
**Affects Files**: `lib/features/setup/routine_ready_route.dart` (new), `lib/core/routing/app_router.dart`, `lib/features/setup/schedule_setup_screen.dart`, `lib/features/setup/add_custom_product_sheet.dart`, `lib/features/setup/order_customization_screen.dart`, and the matching tests (`routine_ready_route_test.dart` new, `schedule_setup_screen_test.dart`, `order_customization_screen_test.dart`).

### MOD-DEC-SUM-001: "Routine Ready" Summary After the Auto-Sorter
**Date**: 2026-06-24
**Request**: Every time the auto-sorter builds a routine — onboarding completion, after adding a product, after removing a product — show the user a screen summarizing the decisions the sorter made (reference: `auto-reorder message ref.jpg`).
**Decision**: Add `RoutineService.buildRoutineSummary({master})` returning a `RoutineBuildSummary` value object (`lib/domain/services/routine_build_summary.dart`) and a presentation-only full-screen `RoutineReadySummaryScreen` (`lib/features/setup/routine_ready_summary_screen.dart`). The summary carries: distinct/per-slot product counts; a "what we arranged" list (`RoutineChange` — slot + `RoutineChangeKind` {movedDays, reducedFrequency, movedSlot} + the resolver's localized text); and a "worth noting" list (`RoutineAdvisory`). `fixProblems` was extended with an additive `changes` field (slot + kind per resolved conflict) feeding the first list. The screen is pushed via plain `Navigator.push` from all three flows; its single CTA navigates to `/today`.
**Rationale**: All decision data already existed (`RoutineFixResult.changeDescriptions`, `ConflictResolution.description`, `IncompatibilityChecker`); the change is mostly aggregation + presentation. `buildRoutineSummary` lives on the scheduler so routine reads stay funnelled through the single source of truth (§3.0). Advisories are defined as pairs that **still co-occur on a weekday after the fix** — since the resolver separates every conflict it acts on, what remains are the pairs the user chose to keep together (muted), matching the reference's "we didn't block — just a recommendation".
**Alternatives Rejected**: Reporting only the just-added product's changes (header counts in the reference imply a holistic view); a modal bottom sheet (too cramped for header + two sections + CTA); an Undo affordance on the screen (reference shows none — the text says "you can always change", users edit manually in S2/S3); skipping the screen when nothing changed (user chose **always show**, header-only).
**Affects Files**: `routine_service.dart`, new `routine_build_summary.dart`, new `routine_ready_summary_screen.dart`, `onboarding_screen.dart`, `add_product_flow_screen.dart`, `add_custom_product_sheet.dart`, `app_he.arb`/`app_en.arb` (8 `routineReady*` keys), and tests.

### MOD-DEC-FIX-003: Slot-Separation Conflict Not Applied to Pre-Existing Bi-Slot Products
**Date**: 2026-06-24
**Request**: Selecting Argireline (bi-slot, daily) then Vita C (morning-only, daily) did not move Argireline to evening-only at product selection time, leaving a conflict unresolved on the morning schedule screen.
**Decision**: Two bugs were fixed.

**Bug 1 — `_resolveSlotConflicts` guard too broad** (`lib/features/setup/product_selection_screen.dart`): The guard `if (m.productId != newProductId) continue` skipped ALL mutations for existing products, including safe slot-separation mutations. The guard was tightened: if `m.productId != newProductId`, we now only skip the mutation unless (a) the mutated product is bi-slot (has a config in the other slot) AND (b) the mutation completely clears the slot (`days = {}`). These are always-safe: the product still lives in the other slot, so no frequency is lost.

**Bug 2 — supplemented-mutations in `fixProblems` cleared the stayer** (`lib/domain/services/routine_service.dart`): The supplemented-mutations loop (designed to write explicit suppression rows for DailyRule yielders who received `{}` target days via day-separation but no mutation) also fired on the non-mover partner in a slot-separation. For the Vita C + Argireline case this wrote `{vitaC, morning, {}}`, removing Vita C from morning entirely. Fix: before supplementing, check if the conflict partner already has a `days={}` mutation in `supplemented`. If yes, this was a slot-separation — this product is the stayer and must not be suppressed.

**Rationale**: Slot-separation is always safe (the mover retains its other slot). The original guard was a deliberate conservative choice to avoid modifying existing products during onboarding, but it was too broad. The supplemented-mutations fix is targeted: it only changes behavior for the non-mover in a slot-separation, leaving all day-separation logic untouched.
**Alternatives Rejected**: Re-ordering product selection to always add the fixed-slot product first (fragile, depends on user gesture order); always re-running the full resolver from scratch (would require all slots to be rechecked on each selection, O(n²)); removing the supplemented-mutations step entirely (needed for day-separation edge cases where yielder ends up with 0 days).
**Affects Files**: `lib/features/setup/product_selection_screen.dart`, `lib/domain/services/routine_service.dart`, `test/playwright/tests/schedule.spec.ts` (new e2e regression test).

### MOD-DEC-SUM-002: Custom Products Invisible to RoutineService after Add-Product Flow
**Date**: 2026-06-24
**Request**: After adding a custom product through the "add product" flow, the product did not appear in the weekly glance and the RoutineReadySummaryScreen was never shown — only the simpler `_SuccessScreen`.
**Decision**: Three methods in `RoutineService` now accept `List<MasterProduct> extraProducts = const []` and build a combined list `[...master.products, ...extraProducts]`:
- `addProduct` — changed `master.products.firstWhere(...)` → `firstWhereOrNull` on the combined list; null-guards `configForSlot` call; short-circuits index computation for custom products (returns 0).
- `weekGlance` — passes combined list as `allProducts` to `WeekGlanceBuilder.build`.
- `buildRoutineSummary` — `isLive()` and `slotProducts()` use the combined list; `firstWhereOrNull` from `package:collection` replaces manual `.where(...).firstOrNull` chain.
`weekGlanceProvider` in `root_providers.dart` reads `customProductsProvider` and passes `.map(toMasterProduct())` as `extraProducts`. `_save()` in `AddProductFlowScreen` reads `customProductsProvider` and passes `extraProducts` to both `addProduct` and `buildRoutineSummary`.
Additionally, `_save()` in `AddProductFlowScreen` was wrapped in an outer `try/catch` (in addition to the existing inner one for `buildRoutineSummary`) — this ensures `setState(() => _step = _Step.success)` is always reached even if a mid-save step throws, preventing the screen from freezing on the placement step when called without `await`. `package:collection` was also added to `pubspec.yaml` as a direct dependency (previously only transitive).
**Rationale**: `_save()` was called without `await` from `_advance()`, so any exception thrown before `buildRoutineSummary` (e.g., in `addProduct` for custom-product IDs) became an unhandled future — the success step was never reached and the screen froze. The outer catch ensures the screen always advances. Adding `collection` as a direct dependency makes the `firstWhereOrNull` import explicit and resilient to transitive-dependency changes.
**Alternatives Rejected**: Merging custom products into `MasterContent` at the provider level (couples two independent data domains); routing custom-product reads through `UserDataRepository` directly from the screen (violates the single-source-of-truth rule for routine data in §3.0); awaiting `_save()` in `_advance()` (would require converting `_advance` to async and propagating through all callers).
**Affects Files**: `lib/domain/services/routine_service.dart`, `lib/shared/providers/root_providers.dart`, `lib/features/setup/add_product_flow_screen.dart`, `pubspec.yaml`.

**Superseded 2026-07-01** by MOD-DEC-SSOT-001: `extraProducts` removed; `RoutineService` now fetches custom products internally via `allProducts(MasterContent)`. Per-call-site `extraProducts` passing is no longer necessary or supported.

### MOD-DEC-ONB-001: Reorder Onboarding Setup-Wizard Stage Sequence
**Date**: 2026-06-25
**Request**: The onboarding wizard showed the auto-sort "routine ready" summary at the very end of Step 3, after the user had already hand-customized every schedule and order — making the auto-sort framing too late to be useful. An evening-transition interstitial between AM and PM steps was also unwanted. The user requested the summary be moved up front (right after category approval) so it frames the per-slot review, and the flow to end on the week-at-a-glance screen with a celebratory CTA.
**Decision**: Reordered the `_SetupStage` enum in `OnboardingScreen` and rewired stage transitions as follows:

1. `products` — product selection (unchanged)
2. `categoryReview` — sub-category approval (unchanged)
3. `routineSummary` (NEW position) — auto-sort summary shown in-tree; CTA label `routineReadyReviewSlotCta(slot)` → first active slot's schedule step
4. `amSchedule` — morning weekly timing
5. `amOrder` — morning order override
6. `pmSchedule` — evening weekly timing (reached directly from `amOrder`; no transition screen)
7. `pmOrder` — evening order override
8. `WeekGlanceScreen` (onboarding mode: `onboarding: true`, no back button) — CTA `weekGlanceStartGlowingCta` ("הכול מסודר, אפשר להתחיל") → `/today`

The `eveningTransition` stage and its `_EveningTransitionStep` widget are removed. `_afterMorningOrder()` advances directly to `pmSchedule`. `pmSchedule` back-target is `amOrder` when morning exists, else `routineSummary`. `_handleFinish()` drops all summary-building; it persists name/gender + `setOnboardingCompleted(true)` then calls `widget.onFinish()` which routes to `/week-glance?onboarding=true`. The `/week-glance` route builder reads `state.uri.queryParameters['onboarding'] == 'true'` and passes it to `WeekGlanceScreen(onboarding: ...)`.

Edge case — evening-only routine (no morning products): stages 4–5 (amSchedule, amOrder) are skipped; the `routineSummary` CTA reads "נתחיל עם שגרת הערב" and navigates directly to `pmSchedule`.

Two new localization keys: `routineReadyReviewSlotCta(slot)` (he/he_MA: "נתחיל עם שגרת ה{slot}"; en: "Let's start with your {slot} routine") and `weekGlanceStartGlowingCta` (he/he_MA: "הכול מסודר, אפשר להתחיל"; en: "You're all set, let's glow").

`RoutineReadySummaryScreen` gains an optional `String? ctaLabel` parameter (defaults to existing `routineReadyCta` when null) to support the in-onboarding slot-specific label without changing existing non-onboarding call sites.

**Rationale**: Showing the auto-sort result up front gives the user context before they start tweaking schedules and order — otherwise they see optimized schedule advice without knowing what the sorter did to their routine. Removing the evening-transition interstitial reduces friction with no information loss. Ending on the week-at-a-glance screen gives a celebratory, at-a-glance confirmation that the whole routine is wired up before entering daily use.
**Alternatives Rejected**: Keeping the summary at the end (too late — user has already made changes on top of an unseen base); keeping the evening-transition screen (per user request, no value added); routing from onboarding directly to `/today` without a week-glance step (loses the celebratory end-of-setup moment and the "see your whole week" orientation).
**Affects Files**: `lib/features/onboarding/onboarding_screen.dart`, `lib/features/setup/routine_ready_summary_screen.dart`, `lib/features/home/week_glance_screen.dart`, `lib/core/routing/app_router.dart`, `lib/l10n/app_he.arb`, `lib/l10n/app_he_MA.arb`, `lib/l10n/app_en.arb`.

### Flutter / Dart

#### DEC-001: State Management — Riverpod 2.x
**Date**: 2026-05-26
**Context**: Needed reactive state management for a Flutter app with Drift streams and multiple interdependent data sources.
**Decision**: Use `flutter_riverpod ^2.5` with `riverpod_annotation` for code generation.
**Rationale**: Integrates cleanly with Drift's `Stream`-based queries; composable providers; less boilerplate than BLoC for a personal app; scoped overrides work well for testing.
**Alternatives Rejected**: BLoC (excessive boilerplate), Provider (superseded by Riverpod).
**Affects Tasks**: TASK-018 and all screen tasks.

#### DEC-002: Local Database — Drift 2.x
**Date**: 2026-05-26
**Context**: Need SQLite-based local storage that works on both Android and Web.
**Decision**: Use `drift ^2.18` with `drift_flutter ^0.2.1` which handles Android (sqflite) and Web (sqlite3 WASM) transparently.
**Rationale**: Type-safe schema with code generation; reactive Stream watchers; built-in migrations; cross-platform.
**Alternatives Rejected**: Isar (no stable Web support); raw sqflite (no Web); Hive (no relational queries needed).
**Affects Tasks**: TASK-007, TASK-008, TASK-010.

#### DEC-003: Navigation — go_router 14.x
**Date**: 2026-05-26
**Context**: Need declarative routing for Flutter with deep links and a bottom nav shell.
**Decision**: Use `go_router ^14.2` with `StatefulShellRoute.indexedStack` for bottom nav.
**Rationale**: Official Flutter team package; deep-link support; declarative; shell routes handle persistent bottom nav correctly.
**Alternatives Rejected**: Navigator 2.0 directly (verbose), auto_route (heavy).
**Affects Tasks**: TASK-004, all screen tasks.

---

### Admin Portal

#### MOD-DEC-001: Admin Portal as a Separate Node.js Tool
**Date**: 2026-05-28
**Request**: Admin wants to bulk-import products from YesStyle/OliveYoung/iHerb URLs and edit them before bundling.
**Decision**: Build a standalone Node.js + Express local web server (`admin/`) with a vanilla HTML/JS frontend. The tool scrapes product pages server-side (avoiding CORS), presents editable product cards, and downloads the final `master_products.json`. It is never part of the Flutter app.
**Rationale**: Server-side scraping bypasses CORS entirely. Node.js has mature scraping libraries (axios + cheerio). A separate tool keeps admin authoring logic out of the user app. Local-only run model means no auth needed, no deployment costs.
**Alternatives Rejected**: Client-side fetch (CORS blocked); adding admin screens to Flutter app (bloats APK, poor UX for content authoring); headless browser (heavier, slower startup).
**Affects Tasks**: MOD-001 through MOD-006.

**Updated 2026-06-23:** This decision still holds for the **admin authoring** workflow (master-list curation stays in the standalone Node tool). It is, however, no longer the *only* place scraping happens: the Flutter **user** app now scrapes retailer pages at runtime for the barcode-scan / "find details" flows (see MOD-DEC-BAR-001 update and DEC-015). That in-app scraping is Android-only because the browser CORS rationale above still applies on web — the scrapers return null on `kIsWeb`.

#### MOD-DEC-002: Scraper Fallback to Manual Entry
**Date**: 2026-05-28
**Decision**: If a retailer page fails to scrape (network error, anti-bot, HTML change), the portal creates an empty card with the URL saved as a reference field, allowing admin to fill fields manually. Scraper failures are surfaced per-card, not as a global error.
**Rationale**: Scrapers are brittle by nature. Admin productivity should not be blocked by a single failing URL. The URL is preserved for manual lookup.

#### MOD-DEC-003: Export-Only — No Auto-Write
**Date**: 2026-05-28
**Decision**: The admin portal never writes directly to `assets/data/master_products.json`. The "Save" action always triggers a browser file download. The admin copies the file manually.
**Rationale**: Prevents accidental overwrite. Keeps the tool safe even if run from a wrong directory. Clear audit trail — admin explicitly places the file.

---

### Data Architecture

#### DEC-004: Stable String IDs for All Records
**Date**: 2026-05-26
**Context**: Records need to survive import/export, merge conflict resolution, and future premium cloud backup.
**Decision**: All records use `String id` (UUID v4 generated at creation). Never use auto-increment integers.
**Rationale**: UUIDs are globally unique across devices; required for merge-conflict resolution (UC-17) and future premium cloud backup (UC-21 NFR-M7).
**Alternatives Rejected**: Auto-increment integers (not portable), composite natural keys (fragile on renames/reorders).
**Affects Tasks**: TASK-006, TASK-007, TASK-010, TASK-017.

#### DEC-005: Day Boundary at 06:00 Local Time
**Date**: 2026-05-26
**Context**: PRD requires activity before 6am to credit to the prior calendar day.
**Decision**: `DayBoundaryService.effectiveDate(DateTime)` subtracts 1 day if `hour < 6`. All date strings stored as `'YYYY-MM-DD'` of the *effective* date (already adjusted).
**Rationale**: Matches PRD UC-8 and UC-13 exactly. Applying the boundary at write time simplifies all read queries.
**Alternatives Rejected**: Apply boundary at read time (complex, error-prone in queries).
**Affects Tasks**: TASK-012, TASK-013, TASK-015, TASK-024.

#### DEC-006: DayRecord Created on First S4 View (Snapshot)
**Date**: 2026-05-26
**Context**: S7 (Day Detail) must show the routine "as it was on that day." Master list can change in future updates.
**Decision**: When a user opens S4 (Daily Home) for a given effective date + slot, create a `DayRecord` with `resolvedProductIds` snapshot if one doesn't exist. `snapshotAndGetDayRecord()` in UserDataRepository handles idempotent creation.
**Rationale**: Snapshot must be taken while the current master list is known. Future updates will change the master list; historical records reference product IDs which are stable (never deleted from master, only deprecated).
**Alternatives Rejected**: Reconstruct from current selection (inaccurate after updates); midnight cron (no background tasks in v1.0).
**Affects Tasks**: TASK-010, TASK-024, TASK-028.

#### DEC-007: Export Format — ZIP with JSON + Photo Files
**Date**: 2026-05-26
**Context**: Need a portable, open, single-file backup format for UC-16/17.
**Decision**: ZIP archive containing `manifest.json`, `user_data.json` (UserDataExport serialized), and `photos/` directory with raw JPEG bytes. Using `archive` package for pure-Dart ZIP support.
**Rationale**: ZIP is universally understood; open format; JSON is human-readable and versionable; photo bytes are inline. Works on both Android and Web (pure Dart).
**Alternatives Rejected**: SQLite dump (not portable across schema versions); tar (less tool support); custom binary (opaque).
**Affects Tasks**: TASK-017, TASK-029, TASK-030.

---

### Platform

#### DEC-008: Photo Storage Strategy
**Date**: 2026-05-26
**Context**: Photos must be stored locally on both Android and Web, with platform-specific APIs.
**Decision**: Abstract `PhotoRepository` interface. Android: app documents directory (`{appDocDir}/skin_photos/{key}.jpg`). Web: IndexedDB blob store. Both store photos at max 1080px (compressed via `flutter_image_compress`).
**Rationale**: iOS Safari has no persistent file system; IndexedDB is the most durable Web option (though still evictable). Abstraction allows clean platform-specific implementations.
**Alternatives Rejected**: Force same approach on both (impossible — no file system API in browser); OPFS only (Safari OPFS support is newer and still evictable).
**Affects Tasks**: TASK-011, TASK-025, TASK-034.

#### DEC-009: RTL Configured at MaterialApp Root
**Date**: 2026-05-26
**Context**: The entire UI is Hebrew RTL. Per PRD NFR-L1.
**Decision**: `MaterialApp.router(locale: Locale('he'), localizationsDelegates: AppLocalizations.localizationsDelegates)`. Flutter mirrors RTL automatically. Per-screen `Directionality` override NOT used.
**Rationale**: One configuration point; all widgets mirror automatically; avoids per-screen mistakes.
**Exception**: Product names and category names (admin-authored, may be Latin) must use `Directionality(TextDirection.ltr)` or let Unicode BiDi algorithm handle them naturally. A helper `_isLikelyLatin(String)` detects pure-ASCII names for forced LTR wrapping.
**Affects Tasks**: TASK-003, TASK-004, TASK-019, all screen tasks.

#### DEC-010: COOP/COEP Headers for sqlite3 WASM
**Date**: 2026-05-26
**Context**: sqlite3 WASM (used by drift_flutter for Web) requires SharedArrayBuffer, which needs Cross-Origin isolation.
**Decision**: Add `Cross-Origin-Opener-Policy: same-origin` and `Cross-Origin-Embedder-Policy: require-corp` meta tags to `web/index.html`. Admin must configure the web server to send these headers.
**Rationale**: Required for sqlite3 WASM to function on iOS Safari and other browsers.
**Alternatives Rejected**: Polling-based SQLite without SharedArrayBuffer (slower, less reliable).
**Affects Tasks**: TASK-035.

---

### Business Logic

#### DEC-011: Incompatibility Warnings Are Always Advisory
**Date**: 2026-05-26
**Context**: PRD UC-4b specifies conflicts never block user actions.
**Decision**: `IncompatibilityChecker` only returns `ConflictInfo` objects. No UI widget should prevent a user action based on conflict detection. Warnings are displayed as `SoftWarningBanner` which is always dismissible. The mute mechanism is per-rule-id, stored in `muted_conflicts` table.
**Rationale**: PRD is explicit: "advisory only — never prevent a selection or schedule." (UC-4b)
**Affects Tasks**: TASK-014, TASK-021, TASK-022, TASK-024.

#### DEC-012: Weekday Numbering Convention
**Date**: 2026-05-26
**Context**: Schedule weekdays stored as integers. Dart's `DateTime.weekday` uses Mon=1..Sun=7.
**Decision**: Store weekdays as `Set<int>` where 0=Sunday, 1=Monday, ..., 6=Saturday (matching the PRD's "Sunday-first" Sun–Sat week). Conversion: `dartWeekday % 7` converts Dart's Sunday=7 to 0.
**Rationale**: PRD explicitly states Sunday-first for the cap week (UC-5) and calendar display. This avoids confusion in `StreakCalculator` and `RoutineResolver`.
**Affects Tasks**: TASK-006, TASK-012, TASK-013, TASK-015, TASK-022.

#### DEC-013: Products Never Deleted From Master List
**Date**: 2026-05-26
**Context**: PRD UC-2 specifies deprecated, never deleted. User DayRecords reference product IDs from historical snapshots.
**Decision**: The master `products` JSON never removes a product entry. Products get `isDeprecated: true`. UserDataRepository never breaks on orphaned product IDs (old DayRecords may reference IDs not in the current master list — these render with a fallback "unknown product" display).
**Rationale**: Historical accuracy in Day Detail (S7) depends on stable IDs. Deletions would corrupt history.
**Affects Tasks**: TASK-009, TASK-028, TASK-032.

---

### UI / Navigation

#### DEC-014: My Products as a Persistent Bottom-Nav Tab
**Date**: 2026-06-15
**Context**: The app needed a way to browse and change product selections post-setup without going through the full guided wizard. The existing `ProductSelectionScreen` already had a `fromSetup` parameter; the browse mode was the natural addition.
**Decision**: The second bottom-nav tab (`/products`) renders `ProductSelectionScreen(isTabDestination: true)` — a browse view with a search bar, slot filter chips (All / Morning / Evening), and a full product list grouped by category. The guided step-by-step wizard (S1) is a separate route (`/setup/selection`) used only during onboarding and from Settings.
**Rationale**: A persistent tab gives users immediate access to product management without re-entering the setup flow. The same `_SelectRow` component works in both modes, keeping the implementation DRY.
**Alternatives Rejected**: Single wizard-only entry from Settings (poor discoverability); separate screen with duplicate widget code (unnecessary duplication).

#### DEC-015: Barcode Scanning — Master-First Lookup with External API Fallback
**Date**: 2026-06-17 (updated from original 2026-06-15)
**Context**: Original decision deferred product lookup. Lookup has now been implemented.
**Decision**: `_performLookup` in `BarcodeScanSheet` checks master products first (by the new `MasterProduct.barcodes` field), then falls through to 5 external APIs only if no master match. External APIs run in parallel via `Future.wait`; results merged by priority (OBF > OFF > UPC > InciBeauty > BarcodeSpider). `masterContentProvider` is awaited via `await ref.read(masterContentProvider.future)` (NOT `.valueOrNull`) to ensure the async provider resolves before the check runs. When a master product is matched: "Recognized product" UI shown with slot chips and one-tap "Add to Routine"; if the product is already in all applicable slots, "Already in your routine" badge is shown instead. When no master match: external API result pre-fills `AddCustomProductSheet`.
**Rationale**: Master-first avoids unnecessary external API calls for known products and gives a higher-quality result (correct name, correct slots, admin-curated). External APIs remain as fallback for products not yet in the master list.
**Key gotcha**: Using `.valueOrNull` instead of `await ...future` returns null when the FutureProvider hasn't resolved yet, causing the master check to be silently skipped. Always await the future.
**Affects Files**: `barcode_scan_sheet.dart`, `master_product.dart`, `master_content_serializer.dart`, `assets/data/master_products.json`, l10n ARBs.

#### DEC-016: Weekly Skin-Tracking Reminder — Cadence Derived From Skin Logs
**Date**: 2026-06-24
**Context**: The Daily Home screen (S4) needed a recurring, dismissible nudge prompting the user to photograph and note her skin roughly once a week.
**Decision**: Eligibility is computed in `DailyHomeScreen` from three signals: (1) the real skin-log stream (`_allSkinLogsProvider` → `UserDataRepository.watchAllSkinLogs`) — the card hides when any entry with a photo is dated within the last 7 days (rolling); (2) a local settings flag `weekly_photo_reminder_dismissed_date` (`SettingsRepository.get/setWeeklyPhotoReminderDismissedDate`) — "אחר כך" snoozes the card for the remainder of that effective day only; and (3) a master on/off flag `weekly_photo_reminder_enabled` (default true, `get/setWeeklyReminderEnabled`, exposed via `weeklyReminderEnabledProvider`) — flipped false by the card's "אל תציג שוב" (never show again) action **and** by a Settings toggle ("תזכורת תיעוד שבועי"), keeping the two in sync via provider invalidation. The card is additionally gated to render only when a routine exists (mirroring the existing bottom journal CTA), and capture is inline (`WeeklySkinReminderCard` writes the photo + optional note to today's skin-log entry). Both the snooze date and the enabled flag are exposed as reactive providers (`weeklyReminderDismissedDateProvider`, `weeklyReminderEnabledProvider`) so toggles reflect on the home screen without a restart. A **debug-only** Settings action ("הצג שוב תזכורת שבועית", gated by `kDebugMode`) re-enables the reminder and clears the day's snooze so it can be re-triggered during development; it is stripped from release/profile builds.
**Rationale**: Deriving "has a recent photo" from the actual skin logs keeps a single source of truth — a photo taken anywhere (S8 or the card) satisfies the reminder, with no separate counter to keep in sync. Only the dismiss-snooze needs persisted state, so the feature adds exactly one local settings key. Gating on an existing routine avoids overflowing the pre-setup empty state and matches the journal CTA's visibility rule.
**Alternatives Rejected**: A dedicated "last weekly photo" timestamp counter (duplicates state already implied by skin logs; can drift); calendar-week (Sun–Sat) cadence and full-week dismiss (rejected per product owner in favor of rolling-7-day cadence + dismiss-until-tomorrow).
**Affects Files**: `daily_home_screen.dart`, `weekly_skin_reminder_card.dart`, `settings_screen.dart`, `settings_repository.dart`, `settings_repository_impl.dart`, `root_providers.dart` (`weeklyReminderEnabledProvider`), l10n ARBs.

#### DEC-017: Debug-Only Settings Tools (Resume Reminder, Clear Shelf)
**Date**: 2026-06-25
**Context**: Development/testing needs quick ways to re-trigger the weekly reminder and to reset the user's product shelf to an empty state, without wiping history or reinstalling.
**Decision**: Settings hosts a `kDebugMode`-gated block (stripped from release/profile builds) with two actions: (1) **Resume weekly reminder** (see DEC-016); (2) **Clear the shelf** — empties every product the user owns (selections, custom products, collection-item lifecycle) plus the routine wiring tied to those products (schedules, order overrides, category overrides), while **preserving history** (day records, skin logs, muted conflicts). Clear-shelf is implemented as `UserDataRepositoryImpl.clearShelf()` (one Drift transaction of `deleteAll`s) — **deliberately not added to the `UserDataRepository` abstract interface** to avoid touching the 24 test fakes that implement it; it is reached through `debugClearShelfProvider`, which no-ops when the repository is not the concrete impl (e.g. test fakes). The Drift `watch*` streams make the shelf/routine UI refresh automatically after the wipe; a confirmation dialog guards the destructive tap.
**Rationale**: Interface-level churn across 24 fakes (and merge risk against concurrent work) outweighs the purity benefit of a contract method for a debug-only utility. Preserving history matches the semantic of "shelf" (= products), not "all data".
**Alternatives Rejected**: Adding `clearShelf()` to the abstract `UserDataRepository` (24-fake churn); reusing `replaceAllData` with an emptied export (does not clear custom products and would also wipe history); per-item iteration via public methods (soft-delete leaves custom products visible; leaves deselected selection rows).
**Affects Files**: `user_data_repository_impl.dart` (`clearShelf`), `root_providers.dart` (`debugClearShelfProvider`), `settings_screen.dart`, l10n ARBs, `user_data_repository_clear_test.dart`.

#### DEC-018: go_router-Safe Back Navigation (No More Black Screen)
**Date**: 2026-06-25
**Context**: Pressing the `GlowAppBar` back arrow on a screen reached via `context.go(...)` crashed with *"You have popped the last page off of the stack, there are no pages left to show"* (`GoRouterDelegate._debugAssertMatchListNotEmpty`) and dropped the user onto a black screen (the bleed-through showed the `WelcomeScreen` streak number / system status bar). `go()` replaces go_router's match list with a single entry; the old `GlowAppBar` default `onPressed: () => Navigator.of(context).pop()` popped that lone entry and emptied `currentConfiguration`. The routine-changing flows (`/routine-ready`, reached from the add/remove-from-shelf sheet via `go('/routine-ready')`) had the same exposure on system back.
**Decision**: (1) `GlowAppBar`'s default back action is now go_router-aware — `_defaultBack` uses `GoRouter.maybeOf(context)`; with a router it calls `router.pop()` only when `router.canPop()`, otherwise `router.go('/today')`; with no router (plain-`MaterialApp` widget tests) it falls back to a guarded `Navigator.pop()`. An explicit `onBack` still overrides everything. (2) `RoutineReadyRoute` (which has no `GlowAppBar`) wraps its body in `PopScope(canPop: false)` and, on intercepted back, routes to `/collection`; `_goToShelf` is idempotent (`_navigatedAway` guard) and defers the `context.go` via `addPostFrameCallback` to avoid the `!_debugLocked` re-entrancy assertion (navigating synchronously from inside a pop handler is illegal).
**Rationale**: The fix belongs at the shared `GlowAppBar` level because *every* screen reachable via `go()` had the latent crash, not just the shelf flow. A safe home fallback (`/today`) guarantees back never dead-ends. Deferring navigation out of the pop callback is the correct pattern for go_router + `PopScope`.
**Alternatives Rejected**: Per-screen `onBack` handlers (would have to be added to ~10 screens and is easy to forget on the next one); switching the shelf flow from `go()` to `push()` (the routine-ready summary is intentionally terminal — it should not leave the mutating screen underneath); raw `context.pop()` without the `canPop()` guard (still crashes when the stack is a single entry).
**Affects Files**: `lib/shared/widgets/glow_app_bar.dart` (`_defaultBack`), `lib/features/setup/routine_ready_route.dart` (`PopScope` + guarded/deferred `_goToShelf`), `test/shared/widgets/glow_app_bar_back_test.dart`.

#### MOD-DEC-ONB-002: Onboarding CTA Copy Refresh
**Date**: 2026-06-25
**Request**: Reword the primary CTA on each onboarding setup screen so each button reads as a forward-looking, conversational hand-off to the next step.
**Decision**: Updated CTA strings only (no flow/logic change). The schedule CTA (`scheduleContinueToOrder`) is shared by both the morning and evening schedule screens, so a single change gives both the same "layering order" wording. The morning-order Hebrew (`orderCtaMorning`) and the product-selection CTA (`productSelV3ShelfCTA`) already matched the requested copy and were left unchanged.

| Screen | Key | English | Hebrew (he / he_MA) |
|---|---|---|---|
| 3a Product selection | `productSelV3ShelfCTA` | Organize my shelf *(unchanged)* | סידור המדף שלי *(unchanged)* |
| 3b Category review | `categoryReviewCTA` | Let's plan your routine | נמשיך לתכנון השגרה |
| 3c Routine summary (onboarding only) | `routineReadyReviewSlotCta(slot)` | Let's start with your {slot} routine | נתחיל עם שגרת ה{slot} |
| 3d + 3f Schedule (AM & PM) | `scheduleContinueToOrder` | Let's review the layering order | נמשיך לסדר המריחה |
| 3e Morning order | `orderCtaMorning` | Looks good, let's continue to your evening routine | נראה טוב, נמשיך לשגרת הערב *(he unchanged)* |
| 3g Evening order | `orderCtaFinish` | Let's review your week | נמשיך לסקירת השבוע |
| 3h Week at a glance | `weekGlanceStartGlowingCta` | You're all set, let's glow | הכול מסודר, אפשר להתחיל |

The routine-summary CTA change applies only to the onboarding in-tree summary (`routineReadyReviewSlotCta`); the standalone `/routine-ready` route keeps its own `routineReadyCta` ("View My Routine"). `orderCtaFinish`/`orderCtaMorning` are only used in the order screen's onboarding-mode branch, and `scheduleContinueToOrder` only in `_OnboardingScheduleCta`, so no non-onboarding surface is affected.
**Rationale**: First-person, next-step phrasing ("Let's review the layering order", "Let's review your week") reads as a guided hand-off and sets expectation for the screen that follows, instead of a generic "Continue".
**Affects Files**: `app_en.arb`, `app_he.arb`, `app_he_MA.arb` (+ regenerated `generated/app_localizations*.dart`); tests `onboarding_screen_test.dart`, `onboarding_back_navigation_test.dart`, `week_glance_screen_test.dart`, `test/playwright/tests/onboarding.spec.ts`, `test/playwright/tests/schedule.spec.ts`.

#### DEC-019: Fix — New Products Bypassing Manual Order Overrides (Custom-Product + Barcode-Scan Paths)
**Date**: 2026-12-05
**Context**: User-reported bug: adding a custom moisturizer ("cream") product landed it at the very end of the routine, past SPF, instead of in its correct admin-sorted position ("SPF should always be last" — i.e. everything else must sort *before* it, not just SPF sorting after). Separately, scanning a few barcoded products in a row on another device placed them in scan/add order rather than admin order. Both only manifest once a manual order override exists for the slot (global or per-day) — `RoutineResolver.resolve()`'s rule is: an override wins for every id it lists, and anything the override does NOT list sorts after everything it does list. `RoutineService.syncProductIntoOrderOverrides()` already existed to keep a newly-selected product's override position correct, and its doc comment already said every selection path must call it — but two paths wrote `ProductSelection` rows directly and never called it: `AddCustomProductSheet._save()` (both the new-product and the edit-slot branches) and `BarcodeScanSheet._addMasterProduct()`.
**Decision**: Both call sites now call `syncProductIntoOrderOverrides` for each slot they just selected into, mirroring the existing shelf-toggle flow in `ProductSelectionScreen._setSlot`. `AddCustomProductSheet` passes the just-saved product (converted via `UserCustomProduct.toMasterProduct()`) explicitly as the `product:` param, rather than relying on `watchCustomProducts()` having already re-emitted with it.
**Rationale**: The ordering logic itself (`ProductSorter`, `RoutineResolver`, `syncProductIntoOrderOverrides`) was correct and already covered by `addProduct()`'s tests; the gap was purely two UI call sites not honoring the documented contract. Fixing it at the call site (rather than, say, defaulting missing ids to admin order in the resolver) preserves the existing, intentional semantics: a manual override is meant to win for everything it lists, and the fix is to keep every newly-selected product correctly listed in it.
**Alternatives Rejected**: Changing `RoutineResolver` to fall back to admin order for ids missing from the override (would silently change behavior for any other legitimate reason an id might be absent, and masks the real bug instead of fixing the two call sites that skip the documented contract).
**Affects Files**: `lib/features/setup/add_custom_product_sheet.dart` (`_save`), `lib/features/setup/barcode_scan_sheet.dart` (`_addMasterProduct`), `test/features/setup/add_custom_product_sheet_test.dart`, `test/features/setup/barcode_scan_sheet_test.dart`.

#### MOD-DEC-UC24-001: Reversible custom-to-master identity merge
**Date**: 2026-12-19
**Request**: Implement UC-24 without changing schedules, ordering, history, or normal custom-product retention.
**Decision**: Use a separate merged-copy marker and versioned, scoped before/after images. RoutineService owns merge, Undo, matching decisions and expiration; repository transactions enclose all database changes. Preserve original historical completion counts when duplicate references collapse. Match names locally with strength and brand guards; originally scope Not now to the master-content fingerprint (superseded by MOD-DEC-UC24-010).
**Rationale**: Undo must restore migrated data while preserving unrelated later activity. A distinct marker protects normally removed products from expiration. Completion counts preserve historical percentages even when two product identities become one.
**Alternatives rejected**: Whole-database Undo snapshots, cleanup based on isDeprecated, network matching, and recalculating historical ratios from deduplicated lists.
**Affected areas**: RoutineService, user-data repository and schema, export/import, matching, calendar statistics, and UC-24 screens. Implementation contract: ARCHITECTURE.md §3.0.1.

#### MOD-DEC-UC24-002: Shared comparison sheet and persistent Undo
**Date**: 2026-12-19
**Decision**: Present matching suggestions on the Shelf and Update Review, using one scrollable comparison sheet. Custom details offer a searchable manual replacement action; master details retain Undo with its last available date. Show both images, brands and names, explain the master metadata replacement, and provide selectable notes with Copy before confirmation. Require an unchecked acknowledgement when a used slot will be removed.
**Rationale**: Existing destinations keep discovery and reversal near the products. Explicit slot acknowledgement makes the only schedule-loss case visible before the transaction. Different product and Not now were separate choices in this iteration; MOD-DEC-UC24-010 replaces deferral with unsaved dismissal.
**Affected areas**: doc/UI_DESIGN.md UC-24 extension; collection details, update review and localized merge components. Hebrew RTL, Hebrew masculine and English use the existing Radiant Dew tokens and localized accessible labels.

#### MOD-DEC-UC24-003: Retain shelf ownership and dependent Undo
**Date**: 2026-12-19
**Decision**: Preserve every distinct lifecycle row while deduplicating shelf product IDs. For every shelf-only replacement, persist explicit merge-shelf- sealed/unopened ownership with the existing 12-month default. Legacy lifecycle rows alone never grant shelf ownership; normal removal clears explicit ownership once both slots are off. Never add a routine slot merely to keep a shelf item visible. Dependent merges into one master are unwound and replayed during out-of-order Undo, retaining their original expiration dates. Custom snapshots include only their own source product.
**Rationale**: A replacement must survive cleanup on the shelf, distinct bottles must not lose lifecycle data, and Undo of one copy must not consume another copy or retain unrelated personal notes.


#### MOD-DEC-UC24-004: Safe backup identities and bounded Undo storage
**Date**: 2026-12-19
**Decision**: Resolve each custom product and merge marker together. Normalize imported source references through retained merges and extend Undo provenance. Missing legacy customProducts means preserve local products/photos; explicit empty means replace. Reactivate referenced hidden copies on legacy replacement. Cleanup requires expiration, a deprecated marked copy and no remaining references. Use changed-row snapshots with sparse master-reference provenance and linear indexed ordering. Make v18 additions resumable and historical completion fields nullable.
**Rationale**: Old archives cannot replace data they never contained. Cleanup must not turn inconsistent references into permanent loss. Sparse provenance keeps Undo exact without copying unrelated history.
**UI**: Preserve Edit appearance, announce copied notes, localize conflict names, and distinguish explicit merge shelf ownership from legacy lifecycle data.


#### MOD-DEC-UC24-005: Shelf entry points and Android Back
**Date**: 2026-12-19
**Decision**: Reuse merge actions in both ProductDetailScreen and the read-only AddCustomProductSheet opened from Shelf rows. Put Undo/manual replacement immediately after the sheet header. Close obsolete sheets before navigating after success, preserve the origin in the route stack, and guard asynchronous UI callbacks after disposal. Copy feedback stays inline and accessible; named backup conflicts use a Name label; detail categories use localized names.
**Rationale**: Persistent Undo must be discoverable through the actual Shelf interaction, Android Back must return to the prior screen, and copying notes must not obstruct confirmation or queue the merge snackbar.


#### MOD-DEC-UC24-006: Accessible merge presentation within Radiant Dew
**Date**: 2026-12-19
**Decision**: Keep centered equal-size comparison imagery and RTL-leading acknowledgement. Use outlined pebble cards, three short disclosure sections, 48px actions with 8px gaps, start-aligned contextual actions, and distinct permanent-dismissal/deferral helpers (the deferral choice is superseded by MOD-DEC-UC24-010). Make chooser header/search/list scroll together; keep manual Close in a separated footer and candidate answers in the scroll content to preserve room at large text sizes and in landscape. Provide a search-specific empty state with Clear search. Wrap backup choice labels, expose button roles, and paint local pressed feedback above card decoration.
**Rationale**: ui-ux-pro-max checks for touch spacing, dynamic type, readable hierarchy, visible surface boundaries, labelled fields and actionable empty states identified presentation gaps. The skill style/font/palette recommendations are superseded by the existing Radiant Dew system. No domain, database or matching behavior changes. Full notes, all advance disclosures, explicit slot acknowledgement and prior navigation/feedback fixes stay intact.


#### MOD-DEC-UC24-007: Recognizable master products and offline photo fallback
**Date**: 2026-12-19
**Decision**: Single-candidate suggestions show the custom and master identities in two compact, labelled rows with equal-size thumbnails and wrapping names. Multiple-candidate cards retain the custom identity and candidate count; individual master identities appear in the chooser. ProductThumb and the product-detail hero share one bundled-image fallback for both network loading and network failure, retaining their respective cover/contain sizing. If the URL filename has no usable bundled copy, retain the existing flower.
**Rationale**: The ui-ux-pro-max checks for text alternatives, stable image dimensions, progressive disclosure and large text support favor recognizable labelled identities without a cramped side-by-side layout. Network failure must not discard an available offline photo. Existing master content, image files, sync logic and other screen-specific image implementations are outside this fix.

#### MOD-DEC-UC24-008: Truthful slot-loss disclosure and consistent photo fallback
**Date**: 2026-12-19
**Decision**: Disclosure and success copy promise preservation of history and product order in the remaining routine, never unconditional preservation of all routine slots. The single acknowledgement card uses the warning icon and SoftWarningBanner color tokens. Answer hints use centered labelMd text with onSurfaceVariant, 4px from their own button and 12px before the next choice. Extend the shared bundled-photo fallback to the Shelf details master hero and Daily Home product photo; leave barcode previews and the shared app bar unchanged. Remove the two superseded disclosure strings.
**Rationale**: Slot loss must be explicit and recognizable without relying on color alone. Smaller, closely grouped hints clarify which answer they explain. Merged products need the same offline photo treatment at the actual Shelf Undo entry point and in daily use. These are presentation changes; merge, Undo and persistence rules are unchanged.

#### MOD-DEC-UC24-009: Product names keep their own reading direction
**Date**: 2026-12-19
**Decision**: The merge screens draw product and brand names in the direction of their own script and align them with the layout. Names inside a sentence (Undo card, backup conflict) are wrapped in Unicode isolates.
**Rationale**: In Hebrew, "10% Vitamin C + E Ferulic Acid Serum" was drawn with the "10%" moved to the other end, so two strengths of one product were easy to confuse. Other screens force left-to-right; using the name's own script also keeps Hebrew custom names correct.


#### MOD-DEC-UC24-010: Pending queue, aligned names and complete manual choice
**Date**: 2026-12-19
**Decision**: Following Annat's final brief, remove Not now and fingerprint-based deferral. Store only permanent Different answers by stable custom/app-product IDs. None of these saves every shown pair; closing a sheet saves nothing and pending matches survive relaunch/content changes. Ignore legacy false answers and fingerprints on read without rewriting data or bumping schema. Different remains permanent through product edits, updates, file reopening and backup; correcting it through manual merge and Undo restores its prior answer.
**Presentation**: Shelf and Update Review show one pending custom-product group with a count, stable ID order, 200ms RTL-aware fade/slide, size continuity, reduced-motion bypass and polite live-region updates. Card-origin merge stays on its screen and advances the queue; details-origin merge/Undo closes stale sheets and opens result details with Back preserved. Comparison uses shared image/label/name/brand rows, placing brand after name so first name lines align regardless of label wrapping. Large text stacks. Keep nameDirection/isolateName and Radiant Dew tokens.
**Manual selection**: Retain the existing custom-details replacement entry. A separate pure offline ManualProductRanker suggests at most three products using names, brand, small typos and strength; category-only unrelated guesses are excluded. RoutineService supplies ranked options then the full remaining active list sorted by name/ID, no duplicates. Prior Different pairs remain available. Unsupported occupied-slot products stay visible but disabled with an explanation. All selection still passes preview and explicit merge confirmation.
**Rejected option**: A separate on-demand duplicate-check entry/API was considered and dropped by Annat on this date. No tab, route, banner, badge or secondary check state is added. Existing manual replacement is the recovery path for false rejections and names the automatic matcher cannot recognize.
**Rationale**: Comparison alignment improves direct visual comparison; progressive disclosure makes a complete manual list easier to use without pretending category-only guesses are matches. A single pending queue avoids a stack of competing cards. Unsaved Close has an unambiguous effect and removes hidden revision-based state. Existing automatic matcher rules, merge safety, Undo retention, backup and generated content remain intact.

#### MOD-DEC-UC24-011: Direct card answers with loss-gated confirmation and Undo
**Date / decision owner**: 2026-12-19, Annat.
**Decision**: Replace Review match with Same/Different for a single candidate and Choose the matching product/None for several. Show photos, aligned names and brands, plus a brief app-details/history/30-day disclosure. Tapping the identities opens full comparison without a third button. RoutineService requires comparison for lost slots, notes, own photo or category correction; safe card selections merge directly. Manual replacement always confirms. Every answer gets operation-specific Undo, with a new message replacing the old one; batch rejection is atomic and Undo preserves earlier/unrelated answers.
**Transition and access**: Lock from tap until saving, refreshed absence and any sheet's complete exit, then through a 200ms details-only directional transition. Keep frame, heading and buttons stable, exclude outgoing semantics/input, and bypass motion when requested. Recover from save/refresh failures without allowing stale answers. The count is a separate header and the only live region. Compact shared rows and adaptive 48px actions keep the first Shelf row visible at 360x800 normal text.
**Ranking and cleanup retained**: Manual ranking measures informative typed words against name plus brand; generic type words/plurals alone provide no evidence. Requested strengths can be a subset of a combination product. Keep ranking deterministic/offline and automatic matching unchanged. Remove unused eligibleMergeProducts and uc24PossibleMatch. The separate duplicate check remains rejected.
**Rationale**: Direct answers reduce unnecessary steps while the domain loss gate protects personal data and schedules. Immediate precise Undo makes mistaken one-tap answers recoverable. Skill checks for spatial continuity, limited motion, reduced motion, semantic structure, touch targets and large fonts guide presentation within Radiant Dew. This supersedes the Review-only interaction in MOD-DEC-UC24-010.

#### MOD-DEC-UC24-012: Same product is one tap
**Date / decision owner**: 2026-12-19, Annat.
**Decision**: Same product on the card always merges in one tap. `RoutineService.productMergeLosses` replaces `productMergeNeedsConfirmation`; the card names a removed routine slot, notes, own photo or category correction before the tap, and the message repeats it beside Undo. The comparison stays available by tapping the products and for manual replacement. This supersedes the loss gate in MOD-DEC-UC24-011.
**Rationale**: New custom products default to morning and evening, so the gate opened for most merges and asked the same question twice. Stating the loss up front plus a 30-day exact Undo protects the data without a second answer.
**Undo fix**: Rows created by a merge carried microseconds while the database keeps milliseconds, so Undo treated them as edited and left an explicit schedule or order row behind. Undo now compares at stored precision, which also covers merges made by earlier versions.

#### MOD-DEC-BAR-002 — Bundle scans (2026-12-19)

BarcodeScanView uses all products sharing the code, then explicit product names for unmapped codes. Taking the first hit loses members and guessing from marketing copy risks unintended selections. The matcher ignores package sizes on both sides and retains concentration because it identifies the formulation. Two units of one cream share a single routine entry. Keep the original external prefill on incomplete matches. No new storage is required.
