# Functionality Specification
Project: Skincare Routine Tracker
Created: 2026-05-26
Completeness: 100%

---

## 1. Core Purpose
**Problem Statement:** Skincare users don't know the correct order, frequency, or safe combinations of products to use. An expert (admin) should encode that knowledge once, and each user should get a correctly-ordered, personalized routine derived from that expertise.

**Solution Summary:** A personal skincare routine tracker where an admin curates a master product list (with ordering, frequency, and incompatibility rules) bundled into the app; users select the products they own and receive a personalized, correctly-ordered daily routine with optional lightweight tracking.

---

## 2. Project Type
- [x] **UI** — Flutter app (Graphical User Interface, phone-first)
- [x] **Cross-platform** — Single Flutter codebase → Android (sideloaded APK) + Web (for iPhone/Safari and any browser)

The Admin authors content at **build time** (bundled data, not a runtime UI). The User app is the primary UI target.

---

## 3. Target Users

**Primary Users:**
- **Admin:** The app author. One person. Authors the master product list, deprecates products, issues optional premium license keys — all at build/config time, not within the running app.
- **User:** Hebrew-speaking individuals (personal network of admin) who follow a skincare routine. Non-technical general users. Use the app on their own Android phone or iPhone (via Web build).

**Technical Level:** General user (non-technical). App must be intuitive enough for someone who simply wants to know what to put on their face today.

**Use Context:**
- Daily: open app, see what products to use today (Morning and/or Evening), optionally tap to record what was used.
- Periodic: review history (calendar), browse skin photo journal, manage product selections.
- Setup: once at start, and when routine changes.
- Both platforms are phone-sized touch interfaces (Web used primarily on iPhone).

---

## 4. Inputs

| Input | Format | Source | Validation / Rules |
|-------|--------|--------|------------|
| Master product list | Live from Supabase at runtime, with bundled JSON (`assets/data/master_products.json`) as offline fallback | Admin (authored out of band) | Stable IDs; name, optional brand, optional image, optional comment, category/subcategory, slot(s), order, frequency rule, optional barcodes, deprecated flag |
| Incompatibility rules | Live from Supabase at runtime, with bundled JSON (`assets/data/incompatibility_rules.json`) as offline fallback | Admin | Product↔product or category↔category pair + scope (within Morning / within Evening / same-day across both) |
| User product selection | Toggle per product per slot | User tap | Deprecated products not selectable; empty selection is valid |
| Schedule (weekday toggles) | Days of week per occasional product | User tap, Sunday-first | Soft cap: warn if over admin's "max N/week" limit (non-blocking) |
| Order override | Drag-to-reorder within a slot | User gesture | Optional; defaults to admin order; "Reset" action discards override |
| Manual-order indicator (S3, onboarding) | Per-slot chip on the order-customization screens titled "סדר המריחה בבוקר/בערב", shown only when the slot's global custom order differs from the recommended order | Derived from the slot's global `OrderOverride` | Label carries the real count of moved products; tap opens a sheet listing those products (with their recommended position) + a "ביטול השינויים הידניים" action that resets the slot to the recommended order. Replaces the former inline reset button. Hidden when the override matches the recommended order (nothing moved) |
| Daily record ("done") | Toggle per product per day | User tap | Reversible; optional; credited to the calendar day active at time of tap, respecting 6am boundary |
| Skin log text | Free text (Hebrew expected) | User keyboard input | Optional per day; can coexist with or without photos |
| Skin log photos | Image files | Camera or gallery (Android) / browser file/camera picker (Web) | Stored locally at bounded resolution; multiple photos per day |
| Import archive | Portable archive file (user's prior export) | User file picker | Must be a valid previously-exported archive; triggers Replace or Merge flow |
| License key (deferred, Web only) | Text string | User entry (key issued by admin out-of-band) | Validated against admin-issued key; unlocks premium cloud backup & restore (post-v1.0) |

---

## 5. Outputs

| Output | Format | Destination | Notes |
|--------|--------|-------------|-------|
| Resolved daily routine | Screen display (S4 Daily Home) | User, on device | Morning + Evening per slot; only products scheduled for today; in effective order |
| Routine-ready summary | Full-screen confirmation (S17) | User, in-app | Shown every time the auto-sorter builds a routine (mid-onboarding after category approval, add/remove product); product counts + "what we arranged" (auto-adjustments) + "worth noting" (advisories); CTA to the routine |
| Streak display | Screen display (S10, embedded in S4) | User, on device | Current streak + all-time longest streak (the record survives current-streak resets); optional weekly-miss budget |
| Calendar history | Monthly grid (S6) + day detail (S7) | User, on device | Four completion states: complete / partial / missed / future; colorblind-safe |
| Skin journal | Chronological photo gallery (S9) | User, on device | Past skin-log photos for visual comparison over time |
| Product collection / inventory | Screen display (`/collection`) | User, on device | Flat list of owned products (master + custom); status grouping and the PAO meter were removed with the Pro tier (2026-07) |
| Week-at-a-glance | Screen display (`/week-glance`) | User, on device | Per-weekday view of products scheduled in Morning and Evening |
| Incompatibility warnings | Soft inline/banner warnings | User, in-app | Advisory only; never blocks; names both conflicting products verbatim |
| Deprecation notices | Inline row marker (S4/S5/S7) | User, in-app | "No longer recommended" on products admin has deprecated |
| Backup reminder | Dismissible in-app nudge (S16) | User, in-app | Gentle, non-blocking; shown when no recent export exists |
| Weekly skin-tracking reminder | Inline card at top of S4 | User, in-app | Prompts a weekly skin photo + note; inline capture writes to today's skin log; hidden once a skin-log photo exists within the last 7 days (rolling); "אחר כך" dismisses it for the rest of the day; "אל תציג שוב" turns it off permanently; only shown when a routine exists. Can be re-enabled from Settings → "תזכורת תיעוד שבועי" |
| Export archive | Single portable, open-format archive | User file system / share sheet | Contains all user data (selections, schedules, overrides, day records, skin log + photos); master list excluded |
| Update review | First-run screen after version change (S14) | User, in-app | New unselected products; newly deprecated flagged; data-intact confirmation; export offer |
| Version + changelog | Screen (S13 About/What's New) | User, in-app | Current version ID and per-version changelog of master-list changes |

---

## 6. Core Features (Priority Order)

### Setup & Personalization
1. **Product Selection (UC-4, S1 — setup wizard):** Step-by-step per-category flow for first-time setup. User marks owned products per slot (Morning/Evening). Daily incompatibility conflicts surface here with mutable soft warnings. **Write-drain contract:** every toggle fires an async write chain (`upsertSelection` → `_ensureCappedSchedule` → `_resolveSlotConflicts`); its future is tracked in `_pendingWrites`. The "Next" CTA (`_V3BottomTray.onNext`) awaits `_flushWrites()` before navigating, ensuring no in-flight write races with the `buildRoutineSummary` read that immediately follows. Summary loaders (`_loadSummary` in `ProductsWizardScreen` and `OnboardingScreen`) log exceptions via `debugPrint` and retry once after a `Future.delayed(Duration.zero)` before falling back (never silently skip).
2. **Product Browse / Selection (S1b — browse mode, `/products`):** Standalone (non-nav) flat searchable product list grouped by category. Search bar + slot filter chips (All / Morning / Evening). Same toggle/timing controls as S1. Selected-count badge. "Add custom product" CTA at bottom. Barcode scan FAB on Android. Reached from the Collection tab and the returning-user add-product flow — it is **not** itself a bottom-nav tab.
3. **Barcode Scan (S1c — Android only):** Camera-based barcode scanner bottom sheet (`BarcodeScanSheet`). On barcode detection: (1) checks master product list by `barcodes` field — if matched, shows "Recognized product" card with product name/brand/slots and a one-tap "Add to Routine" CTA; if already in all applicable slots, shows "Already in your routine" badge. (2) If no master match: queries 5 external APIs in parallel (OpenBeautyFacts, OpenFoodFacts, UPCItemDB, InciBeauty, BarcodeSpider), merges results by priority (OBF wins), pre-fills AddCustomProductSheet. (3) If all APIs return nothing: "Not found" state with manual entry CTA. Requires `CAMERA` permission on Android; FAB hidden on Web (`kIsWeb` guard). Barcode field is present on all master products (24/33 have confirmed barcodes as of v1.0.1).
4. **Custom Products:** User can add their own products (name, slot, timing) via the Add Custom Product sheet, accessible from S1, S1b, and post-barcode-scan. Custom products are stored locally, not in the admin master list. They are identified by `MasterProduct.editable == true` (the `addedInVersion` field has been removed). Custom products now correctly appear in: the Order Customization "manual changes" chip, day-warning conflict/overuse detection, and receive default spread schedules via `ensureDefaultSchedules`. All custom-product reads and writes go through `RoutineService` (which exposes `watchCustomProducts`, `upsertCustomProduct`, `deleteCustomProduct` as pass-throughs).
5. **Schedule Setup (UC-5, S2):** For "max N/week" products, user assigns specific weekdays (Sunday-first toggles). Soft over-cap warning; day-dependent incompatibility conflicts surface here.
6. **Order Customization (UC-6, S3):** Optional drag-to-reorder within a slot. Personal override stored locally. On the onboarding per-slot screens (titled "סדר המריחה בבוקר/בערב"), a **manual-changes chip** sits on the "general order" row, shown only when the slot's order differs from the recommended one; it carries the real count of moved products and opens a bottom sheet listing them (with their recommended position) plus a "ביטול השינויים הידניים" action that resets the slot to the recommended order (this replaces the former inline reset button).
7. **Routine-Ready Summary (S17):** A full-screen confirmation shown **every time the auto-sorter builds a routine** — mid-onboarding (right after sub-category approval, before scheduling and order customization) and after adding or removing a product. It reflects the sorter's actual decisions: product counts (total + per slot), a "what we arranged" list of auto-adjustments (days moved to avoid a conflict, weekly frequency reduced) and a "worth noting" list of advisories the sorter intentionally left alone (kept-together pairs). Always shown (header-only when nothing changed); no Undo — adjustments are edited manually in S2/S3. In the onboarding wizard the CTA label is `routineReadyReviewSlotCta(slot)` — "נתחיל עם שגרת הבוקר" for a morning-first routine, "נתחיל עם שגרת הערב" for an evening-only routine — and advances directly to the first active slot's schedule screen (not the shelf). Evening-only routines skip the AM schedule and AM order stages entirely. The onboarding wizard concludes on the Week-at-a-Glance screen in onboarding mode (no back button; CTA `weekGlanceStartGlowingCta` — "הכול מסודר, אפשר להתחיל" → `/today`). Outside onboarding the single CTA navigates to the shelf (`/collection`).

### Daily Use
4. **Daily Home / Today's Routine (UC-8, UC-9, S4):** Primary screen. Shows today's Morning + Evening resolved routine (all daily products + occasional products scheduled today), in effective order. Users optionally record each product as "done" — reversible, never required. 6am day boundary governs which day it's credited to. A **weekly skin-tracking reminder** card appears near the top (only when a routine exists) nudging the user to photograph and note her skin. Capture is inline — picking a photo appends it (plus any typed note) to today's skin-log entry — and the card auto-hides once any skin-log photo exists within the last 7 days (rolling cadence). The "אחר כך" (later) button dismisses it for the remainder of the day; it reappears the next day if still no photo that week.
5. **Product Detail Expand (UC-10, S5):** Routine item row expands to reveal admin-authored product image and persistent comment. Same comment displayed identically everywhere the product appears.
6. **Collection / "My Products" Tab (`/collection`):** A persistent bottom-nav tab presenting the user's owned products — selected master products, products with retained shelf ownership, and custom products — as a flat list. Tapping a product opens a **read-only detail view** (image, category, comment, routine/frequency info, ingredients) with an edit shortcut for custom products. The former lifecycle machinery (In-use/Sealed/Archive sub-tabs, opened-date/PAO editing, PAO meter) was removed with the Pro tier (2026-07); `CollectionItem.paoMonths`/`status` remain in the data model and export format for forward compatibility. Entry point to the Product Browse/Selection screen and Week-at-a-glance.
7. **Week at a Glance (`/week-glance`):** A week-overview screen (reached from the Collection tab) showing, per weekday, which products are scheduled across Morning and Evening — letting the user see their whole week's routine at once.

### History & Motivation
6. **Calendar History (UC-11, S6/S7):** Monthly RTL grid showing past days as complete / partial / missed / future. Tap a day for the Day Detail — the routine as it was that day, which items were recorded, and the skin log. Past records are editable.
7. **Streak Tracking (UC-13, S10):** Continuously computed current streak and longest streak. Slot done = ≥1 product recorded. Complete day = both slots done. Miss = one empty scheduled slot. 3 slot-misses forgiven per Sun–Sat week; 4th resets streak; unused grace does not carry over. Unscheduled slots never count as misses. Longest streak is the **all-time record**, recomputed from the entire day-record history by scanning forward across past streak breaks (a week with no records at all contributes 0 days but does not break a run) — a current-streak reset never lowers it. (Fixed 2026-07-07: it previously mirrored the current streak and collapsed to 0 on every reset.)
8. **Skin Log Entry (UC-14, S8):** Per-day optional free-text notes and/or photos (camera or gallery; browser picker on Web). Photos stored locally at bounded resolution (1080 short side, quality 85, applied at capture on both platforms). On Web, a full localStorage (iOS Safari ~5MB) raises `PhotoStorageQuotaException` — surfaced as a localized SnackBar (`photoStorageFullError`), and no orphaned DB row is written.
9. **Skin Journal (UC-15, S9):** Chronological gallery of past skin-log photos for visual review over time.

### Data Portability & Updates
10. **Export (UC-16, S12):** On user request, produces a single portable archive of all user data including photos. Manual only — no auto-backup in the free product.
11. **Import / Restore (UC-17, S12):** User picks a prior export and chooses Replace (overwrite all) or Merge (sequential per-conflict chooser for each differing record). Merge uses the guarded local-wins-unless-resolved pattern for EVERY entity — including muted conflicts (an archive never silently un-mutes a local mute) and category overrides (carried through the merge, never dropped). Export archives are stamped with the live app version and master content version.
12. **Backup Reminder (UC-20, S16):** Gentle, non-blocking, dismissible in-app nudge when no recent backup exists. Critical for Web users whose browser storage can be evicted.
13. **Update Review (UC-18, S14):** After a master-list version change, presents new unselected products, newly deprecated products the user has selected, and a data-intact confirmation with an export offer. A **same-version** content update that deprecates a selected product (admin flips `isDeprecated` in Supabase without bumping contentVersion) still surfaces S14 — the version early-out only skips the new-products diff. New-product detection uses an **ID-snapshot mechanism**: `ReconciliationService` diffs the current master product-ID set against a persisted snapshot stored via `SettingsRepository.getKnownProductIds()/setKnownProductIds()`; `acknowledgeUpdate(version, masterProductIds)` persists the snapshot. The previous `addedInVersion` semver comparison is no longer used.
14. **Version & Changelog (UC-19, S13):** Displays current version ID and a per-version changelog.
15. **Incompatibility Feedback (UC-4b):** Advisory warnings when two products that an admin rule marks as incompatible appear in the same daily routine context (within the rule's scope). Daily↔daily clashes mutable by user; day-dependent clashes shown at scheduling and on daily view.
16. **Deprecation Handling (UC-12):** Deprecated products not offered for new selection; if user already uses one, it's marked "no longer recommended" everywhere it appears, but continues to function until removed. History preserved regardless.

### Custom-to-master product merge (UC-24)

- Master photo presentation: comparison, candidate/manual choosers and the resulting product page retain the master product image URL. Thumbnails, the product-page and Shelf details master heroes, and Daily Home product photos show a matching bundled photo while loading and after network failure; the flower is used only when that copy is unavailable or cannot decode. A single-match Shelf card shows labelled custom and master identities; multiple-match cards keep the count and defer individual identities to the chooser.

- Presentation: comparison disclosures are grouped into master details, personal details not carried over, and retained history/order in the remaining routine with 30-day Undo. Success copy uses the same qualified promise. All remain visible before confirmation; complete notes stay selectable and copyable. A single explicit leading checkbox names lost slots inside a warning-colored card with a warning icon. Different/None explain that their answer is retained after updates. Close leaves the suggestion unanswered without saving a decision. These centered supporting hints are grouped closely with their respective buttons. Search emptiness differs from lack of eligible products and offers Clear search. Cards/actions wrap at large text sizes, with 48px targets and directional-start secondary actions.

- Compare active custom products, including shelf-only products, with active master products offline. Ignore case, punctuation, spacing, repeated brands, packaging, plurals and minor spelling differences; reject different strengths, short active words (Vitamin C/E, AHA/BHA) and clearly different brands. Compact/spaced brands and Hebrew packaging units normalize consistently. Suggestions never authorize a merge.
- Shelf and Update Review each offer one stable counted card. A single candidate shows both photos, names and brands with Same/Different actions; several candidates offer Choose the matching product/None of these. A short disclosure covers app details, preserved history and 30-day merge Undo. One tap on Same always merges. If the merge would drop a routine slot, notes in any locale, an own photo or a category correction, the disclosure line names exactly that before the tap, with a warning icon, and the message with Undo repeats it. Selecting a candidate in the chooser merges the same way; its message names the losses. Undo restores everything, including the absence of rows the merge created. Tapping the labelled identities always opens comparison; manual replacement from details always shows it. Save/refresh/sheet-exit/transition locking prevents stale or late taps. Save errors unlock retry; refresh errors recover from confirmed state. The frame, title and buttons stay while details move for 200ms; reduced motion changes directly, outgoing details are inaccessible. The title alone is a live header. Adaptive 48px buttons and compact shared rows keep the first Shelf product visible at 360x800 normal text.
- Manual replacement shows up to three local best matches, then every other active app product once, sorted by name/ID. Between equally good matches the closest full name comes first. Ranking measures coverage of what the user typed against product names and brands, including brands within the typed name and small typos. Generic type words/plurals alone (cream, serum, toners) do not produce guesses; category is only supporting evidence. A requested strength present in a combination product agrees, while a contradicting strength ranks lower. Short names can find longer app names. Ranking remains offline and deterministic, independently of automatic matching. Search covers the whole list; no matching names gives a useful empty state/Clear search. Unsupported occupied-slot products remain visible and disabled with an explanation. No separate duplicate-check screen, entry point or saved state exists.
- Comparison names share the same first-line position using structural rows at normal and 1.3x text, regardless of wrapped labels or optional brands; brands follow names. Large-text cards stack. Product/brand text uses nameDirection and isolateName. User-facing terminology consistently refers to the app's product/list in English, Hebrew and Hebrew masculine.
- Merge transfers all product references atomically through RoutineService: selections, effective weekdays, global/per-day positions, planned/recorded history, derived use dates and shelf lifecycle. Both-product cases union days, keep the earliest position and deduplicate history with recorded union. The master category applies; source category corrections are retained only for Undo. Completion and streaks remain unchanged; warnings remain advisory and mutes stay intact.
- Distinct bottle/lifecycle rows retain their details under the master ID. A shelf-only replacement retains explicit merge ownership without entering a routine. Legacy collection rows alone do not expose unselected masters. Normal shelf removal clears merge ownership once both slots are off. Undo of several copies targeting one master preserves the other merges and their original expiry.
- Every answer replaces the previous feedback message with its own Undo. Different/None Undo removes exactly newly saved pairs using an operation-specific receipt, preserving prior and unrelated answers; merge Undo works as before and both return the item to the card. Different product is permanently remembered by custom/app-product IDs, across content/product changes, restarts and backup; None of these records every displayed pair. There is no Not now state or fingerprint dependency. Legacy false answers are ignored as unanswered, without read-time writes or a schema bump. Manual replacement remains available, including for mistaken Different answers; merge then Undo restores the prior answer. Update Review does not also list a suggested master as an unrelated new product.
- A separate hidden merged-copy marker retains the custom photo, notes and exact Undo information for 30 effective days. Master details show Undo and its last available date, including prominent shared Undo cards in the Shelf details sheet. Card-origin merges dismiss comparison and stay on Shelf/Update Review; details-origin merge/Undo dismisses stale sheets and opens result details while preserving Back to the Shelf or original screen. Undo restores original custom state; later master references in both new and existing records and orders return to the custom product when the master was not already present. Unrelated later activity is retained.
- Startup expiration uses the 06:00 day boundary and deletes only deprecated, marked merged copies with no references in selections, schedules, orders, day records, lifecycle rows or category corrections, and their unreferenced photos. Normally removed custom products remain indefinitely. Database cleanup and retryable photo deletion do not alter routine/history.
- Backup exports and imports all custom products and photos, merged copies with Undo data, and remembered match answers. Old backups without customProducts preserve local custom products and photos on replacement; referenced hidden copies become active again. Explicit empty lists still replace the catalogue. Backup merge resolves custom products together with markers and normalizes imported source references to retained masters with exact Undo provenance and unchanged completion. Restoring pre-merge state permits matching again. Backup conflicts displayed by product name use localized Name labels, while actual record IDs retain ID labels. Product-detail categories follow the app language.

### Admin Authoring (at build time — not a runtime UI)
17. **Master List Authoring (UC-1):** Admin defines products (stable ID, name, optional brand, optional image, optional comment, category/subcategory, slot membership, canonical order, frequency rule, optional barcodes). Content is maintained in Supabase (the single source of truth). The bundled JSON (`assets/data/master_products.json`) shipped as the offline fallback is a **generated artifact — never hand-edited**; regenerate it from Supabase with `dart scripts/sync_from_supabase.dart` (also run as `release-prep` Phase 0 with a drift guard).
18. **Incompatibility Rule Authoring (UC-1b):** Admin defines advisory product/category pair rules with scope. Bundled into the release.
19. **Product Deprecation (UC-2):** Admin marks a product deprecated. Ships in next release. Product remains in data forever (never deleted).
20. **Release (UC-3):** Admin assigns version ID and master-list content version; records changelog. Distributed as APK (Android) or updated web host.

### Admin Portal (web-only, separate tool — UC-AP)
A standalone local web app (`admin/`) that the admin runs on their machine to build and maintain the master product list without hand-editing JSON.

**UC-AP1 — Bulk URL Import:** Admin pastes one or more product page URLs (YesStyle, OliveYoung, iHerb) into an import panel. The portal's server-side scraper fetches each page and auto-extracts: product name, brand, image URL, and any available description. One card is created per URL. Graceful fallback if scraping fails — card is created in blank/manual-entry mode with the URL saved as reference.

**UC-AP2 — Product Card Editing:** Each scraped or manually-created product is displayed as an editable card with fields: name (pre-filled from scrape), category (dropdown from existing categories), morning slot (on/off, order, frequency), evening slot (on/off, order, frequency), comment (Hebrew text, admin-authored), image asset path, deprecated flag. Category list and current products are loaded from the live `assets/data/master_products.json`.

**UC-AP3 — Category Management:** Admin can add new categories (id + Hebrew name) directly in the portal. New categories appear immediately in product card dropdowns.

**UC-AP4 — Product List Review:** A sidebar shows all current products (from the bundled JSON), grouped by category, with inline deprecation toggle. Admin can reorder products within a category by drag-and-drop to set canonical `order` values.

**UC-AP5 — Export JSON:** "Save to file" button downloads the updated `master_products.json` ready to drop into `assets/data/`. The admin then commits and rebuilds the Flutter app. The portal never auto-writes to the file system — download is always explicit.

**Access model:** Local only — runs as `node admin/server.js`, opens on `localhost:3001`. No authentication needed (local-machine tool). Not deployed to any public URL in v1.0.

### Deferred Premium (post-v1.0, Web only)
21. **License Activation (UC-21, S15):** Web-only. User enters admin-issued license key to unlock cloud backup & on-demand restore. Not sync. Restore reuses UC-17's Replace/Merge logic. No in-app purchasing — key issued by invitation out of band.

---

## 7. Edge Cases & Error Handling

| Scenario | Expected Behavior |
|----------|-------------------|
| Empty slot today | Graceful "nothing scheduled" rest state; not counted as a missed slot for streak purposes (UC-8, UC-13) |
| Empty overall selection | Permitted; user can proceed with an empty routine |
| Daily product + daily product incompatibility | Soft warning at selection time (S1); persists as quiet marker on daily view; user may mute that specific conflict pair (UC-4b) |
| Day-dependent incompatibility | Soft warning at scheduling (S2) and on daily view (S4) for affected days; never blocks (UC-4b) |
| Over-cap scheduling | Soft, non-blocking warning shown at scheduling (S2); user may proceed regardless (UC-5) |
| Deprecated product in active routine | Marked "no longer recommended" in S4/S5/S7; still usable; not offered for new selection; history preserved (UC-12) |
| Same product in both Morning and Evening slots | Independent selection, order, frequency rule, and daily record per slot; one shared image and admin comment (UC-4) |
| 6am day boundary | Activity before 6am credits to the prior calendar day. Home screen's "today," day records, and streak all respect this (UC-8, UC-13) |
| Streak: blank day (no recording at all) | Counts as 2 misses if both slots were scheduled; 1 miss if only one slot was scheduled; 0 if no slots were scheduled |
| Streak: grace exhausted | After 3 slot-misses in a Sun–Sat week, the 4th miss resets streak to zero; unused grace resets each Sunday (UC-13) |
| Post-update reconciliation | On first run after master-list version change: matching products keep selection/schedule/order; new products appear unselected; deprecated products flagged; user data intact; export offered (UC-18) |
| Import: Replace | Overwrites all local data with archive; irreversible action (UC-17) |
| Import: Merge conflict | For each record present in both archive and local data with differing content, sequential per-conflict chooser is presented — one conflict at a time (UC-17) |
| Web browser storage eviction | iOS Safari may clear browser storage after periods of non-use. Risk surfaced to web users; mitigated by backup reminders (UC-20) and manual export (UC-16); deferred premium cloud backup is the durable solution (UC-21) |
| Android system bars | Keep interactive content clear of camera cutouts and navigation bars in portrait and landscape, including Hebrew and English layouts. |
| Android signing key change | A key change forces uninstall/reinstall and destroys local data — unacceptable. Same signing key must be used for all releases with strictly increasing versionCode (NFR-M5) |
| Large master list | Selection remains scannable via category grouping; day view resolves promptly with up to ~100 products (PRD §10) |
| Bidirectional text | Latin-script brand names (LTR) embedded in Hebrew lines (RTL) must render correctly — e.g., in routine rows, category headers, changelog, admin comments (NFR-L2) |
| Order override vs. admin default | Effective order = personal override if set, else admin order. Occasional products sit in their admin position. Override state indicated; "Reset" action available (UC-6) |
| Scanning a bundle (UC-22) | Review all products sharing the code or uniquely identified by an explicit lookup title. One tap fills each missing slot. If all slots are already selected, show the existing confirmation. Incomplete or ambiguous bundles keep the usual custom-product prefill or manual entry with no automatic selections. |
| Sizes and concentrations (UC-22) | “70 ml Real Barrier Extreme Cream double pack” and “Realbarrier - Extreme Cream Jumbo 2pcs Bundle Set” each resolve to one Extreme Cream selection per applicable slot, even if the catalog lists a different jar size. A 5% serum and a 10% serum are distinct products. Never infer a missing strength from a different variant. |
| Product names containing “+” (UC-22) | “Beauty of Joseon Relief Sun Rice+Probiotics 50ml Triple Set” contains three units of “Relief Sun: Rice + Probiotics”. Show one card and select it once in the morning. The plus sign belongs to the formula name. |
| Pack quantities (UC-22) | “Daily Soft Touch Sunscreen 60ml (4EA)” contains four units of the same sunscreen. Counts can vary across retailer formats such as EA, pcs, ×, pack of, double and triple sets. The routine tracks each distinct product once, regardless of unit count. |
| Selecting a new product while a manual order override is active | The product is synced into the active override at its admin-sorted position (not appended at the end) — a manual override otherwise wins for every id it lists, so anything missing from it would silently sort last. Applies to the guided add-product flow, toggling a product on from My Products/the shelf, creating or editing a custom product with a slot enabled, and adding a product via barcode scan |
| Editing a custom product | Works the same from every entry point (shelf, product browse, category review, schedule step). Saving keeps everything the user did not change: photo, comments in all languages, frequency, scheduled days, and position in a manual order. A slot the user did not touch in the form keeps its current on/off state, so a slot switched off on the shelf is not switched back on. The photo can be replaced or removed, and the product deleted, from the same form |
| Moisture lotion-before-cream | Within the Moisturizer category and the same sub-category grouping, a product whose name contains "lotion" is ordered before one containing "cream" (lotions are lighter, applied first), overriding the admin numeric order. Names with neither/both keywords keep their existing order; the rule does not apply across different sub-categories or outside the Moisturizer category |
| Muted incompatibility conflict that no longer exists | If the user's selection/schedule changes so that the conflicting pair no longer coexists, any mute for that pair is cleared (UC-7) |

---

## 8. Constraints

- **Platform:** Android (≥ API 29 / Android 10) and Web (current mobile browsers, primarily iPhone/Safari). Single Flutter codebase for both targets.
- **Distribution:** Android via directly-shared sideloaded APK (no app store); Web via admin-hosted URL. No automatic update delivery; users install/refresh manually.
- **Language & Layout:** Entire interface in Hebrew, RTL. Product names and category names displayed verbatim (admin-authored, bidirectional-safe). No translation or localization of admin content.
- **Offline-First:** Free product requires no network to run. Master content loads from bundled JSON (or a previously-cached newer copy) with no network needed; a background refresh from Supabase merges newer admin content when reachable and silently keeps the existing data when offline. No user accounts, no user-data sync. Barcode external-API lookups and admin-portal scraping require network but are non-essential, opt-in actions.
- **Privacy:** No analytics, telemetry, or third-party data collection in v1.0.
- **Storage:** All user data and bundled images stored locally on-device/in-browser. User-captured photos stored at bounded resolution.
- **Performance:** Day view resolves promptly with up to ~100 master products. Typical routine ~10 products per slot; monthly history opens promptly.
- **Data durability:** User data must survive app updates. Schema versioned independently of master-list content. Products referenced by stable IDs (never by name/position). Products never deleted — only deprecated.
- **Android signing:** Same signing key across all releases; strictly increasing versionCode. Key loss = data loss for all users (unacceptable).
- **Premium-readiness (for v1.0 data model):** Local data structured so a full dataset can be serialized/restored as a unit; records carry stable IDs and last-modified metadata. Free-product behavior must never depend on any backend.
- **No reminders/push notifications** in v1.0.
- **No multiple user profiles** on a single device.
- **Custom products are local only** — users may add their own products via the Add Custom Product sheet; these are stored only on-device and are not part of the admin master list. Custom products are not subject to incompatibility rules or frequency validation.
- **Design system:** "Radiant Dew" — warm golden-hour aesthetic; soft minimalism + glassmorphism; Quicksand + Plus Jakarta Sans (both must render Hebrew well); pill buttons, extreme roundness; cream surface (#FFF8F6); primary Vibrant Peach (#9E412C).

---

## 9. Open Questions (TBD)

*(None — the PRD v4.0 and UX brief fully specify all functional requirements for v1.0.)*

Post-v1.0 items explicitly deferred:
- Premium cloud backup & restore for Web users (UC-21) — data model designed for, implementation deferred.
- In-app / backend-fed master-list updates.
- Per-user tailored master lists.
- Push notifications / reminders.
- Adherence statistics beyond streaks.
- Before/after skin-log comparison.
- Additional languages.
