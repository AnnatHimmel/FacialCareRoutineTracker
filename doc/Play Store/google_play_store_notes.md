# Google Play Store — Update Notes

This document tracks what needs to be done in the Play Console for each release that affects store metadata, permissions, or policy compliance.

---

## Next release — Product sets, one-tap duplicate merging and Android display improvements

**Version** `1.6.2+16`. The last release recorded below is `1.5.4+13`, so these notes cover everything since build 13. Build 14 was never uploaded. Build `1.6.1+15` was built before the one-tap fix; use build 16 instead.

### Changes since build 13

- Scan a recognized set and add each distinct product once. Custom products with a possible catalog match appear on one Shelf card, and can be merged with one tap or marked as different. Both answers can be undone.
- Since build 15: **Same product** merges immediately instead of opening the comparison first. The card names anything the merge would drop. Undo also removes schedule and order entries that the merge created.
- The catalog has more products and an updated serum order. Custom product edits from the shelf now save reliably.
- Android release builds use R8. Controls respect side cutouts and landscape navigation bars.

### What's new

**Hebrew**
> כעת אפשר לסרוק מארז מזוהה ולהוסיף את כל המוצרים שבו בבת אחת. כשמוצר שהוספת ידנית מופיע גם בקטלוג, אפשר לאחד ביניהם בלחיצה אחת, ולבטל אם התחרטת. שיפרנו גם את התצוגה ליד שולי המסך במכשירי Android.

**English**
> Scan a recognized set to add all its products at once. When a product you added manually matches a catalog item, merge them with one tap, and undo it if you change your mind. We also improved the layout around Android system bars.

### Submission checklist

- [ ] Upload the signed AAB with version code 16 (`build/app/outputs/bundle/release/app-release.aab`).
- [ ] Paste both locales from `release_notes.md` and update the full description. The short description is unchanged.
- [ ] Consider adding screenshots of the set review and the duplicates card.
- [ ] Review Play Console's DEX metrics and edge-to-edge recommendation after processing.

No new permissions, personal data categories or external services require changes to the privacy policy or Data safety answers.

---

## Release history

### Released as `1.5.4+13` — Order-override sync fix for custom products & barcode-scanned products

**Version:** `1.5.4+13` (from `1.5.3+12`). Patch bump — single bug fix, no new user-facing features.

#### What changed since `1.5.3+12`

Bug fix:
- **Custom products and barcode-scanned products now respect manual order overrides** — creating (or editing) a custom product with a slot enabled, or adding a product by scanning its barcode, while a manual order override was active, used to silently append it to the end of the routine (past SPF) instead of placing it in its correct admin-sorted position. Both flows now behave identically to the My Products/shelf toggle fix shipped in `1.5.3+12`.

**No new Android permissions.** No `AndroidManifest.xml` changes.

**No new external network calls.**

---

#### App description update

No change to `doc/Play Store/full_description.md` or `short_description.md` — bug fix only, no new user-facing features.

---

#### Screenshots

No screenshot update needed — no visible UI changes (fix is correctness, not new UI).

---

#### What's New (250-char limit)

**Hebrew:**
> תיקון באג: מוצרים מותאמים אישית ומוצרים שנסרקו בבר-קוד ממוקמים כעת במיקום הנכון בשגרה, גם כאשר קיים סידור ידני מותאם אישית.

**English (if maintained):**
> Bug fix: custom and barcode-scanned products now land in their correct routine order, even when a manual order override is active.

---

#### Data safety section

**No change required.** No new data types, recipients, or network calls.

---

#### Privacy policy

**No change required.** No new data flows.

---

#### Internal checklist before submission

- [ ] `version` in `pubspec.yaml` updated to `1.5.4+13` (versionCode 12 → 13)
- [ ] Signed with the same keystore (never change the signing key)
- [ ] `flutter build appbundle --release` completes without errors
- [ ] Smoke-test: with a manual order override active, (a) create a custom product selected into a slot, and (b) scan a barcode to add a product → both appear at their admin-sorted position, not appended at the end
- [ ] `doc/Play Store/full_description.md` — no change this release
- [ ] `doc/Play Store/short_description.md` — no change this release
- [ ] No Data safety / permissions / privacy-policy actions needed this release

---

### Released as `1.5.3+12` — Order-override sync fix for products added from My Products/shelf

Patch bump from `1.5.2+11`. Bug fix only, no new user-facing features.

- **Shelf-added products now respect manual order overrides** — selecting a product from the My Products/shelf screen while a manual order override was active used to silently append it to the end of the routine instead of placing it in its correct admin-sorted position. Toggling a product on from My Products now behaves identically to the guided add-product flow.
- Internal: added a marketing brief doc for external collaborators (`doc/marketing-brief.md`) — not shipped in the app.

No new permissions, no new network calls, no privacy policy change.

### Released as `1.5.2+11` — All-time longest streak fix

Patch bump from `1.5.1+10`. Bug fix only, no new user-facing features.

- **Longest streak is now a true all-time record** — previously it always equaled the current streak and collapsed to 0 on every grace-period reset (UC-13). It's now recomputed from the full day-record history on every read, so a past record correctly reappears even after a reset.
- Internal: bilingual fix for the e2e "not used" schedule-separator helper (test tooling only).

No new permissions, no new network calls, no privacy policy change.

---

### Released as `1.5.1+10` — Stability audit — crash-safe upgrades, correctness fixes, no new features

**Version:** `1.5.1+10` (from `1.5.0+9`). Patch bump — bug-fix / stability release, no new user-facing features.

### What changed since `1.5.0+9`

Bug fixes:
- **Crash-risk DB migration fixes** — some users upgrading from older app versions could hit a migration crash (duplicate-column error) on first launch after update. Migration steps are now guarded correctly; verified with a new real-replay migration test harness.
- **Custom products fully wired into routine logic** — user-added products now correctly appear in the order/reorder chip, in day-level incompatibility warnings, and in default schedules (previously could be missing or inconsistent in some of these paths).
- **Skin journal — past days now tappable** — day circles for past dates in the weekly adherence card now open that day's skin log; previously only worked from other entry points.
- **Import/merge (Replace or Merge) data-loss fix** — merging imported data no longer silently drops the user's muted-conflict choices or category overrides.
- **Update review correctness** — deprecated, previously-selected products are now correctly flagged for review even when a content update doesn't bump the app version.
- **Correct 6am day boundary in Calendar** — "today" and month-view highlighting now consistently honor the 6am day-boundary rule used elsewhere in the app.
- **English localization gaps fixed** — a few strings in Schedule Setup and product detail that always showed Hebrew regardless of app language now display correctly in English.
- **Clearer error when device photo storage is full (Web)** — instead of failing silently, users now see a localized message explaining the photo couldn't be saved.
- **Export file version stamping fixed** — exported backup archives now record the actual app and content version instead of a placeholder.
- **Sub-category display order corrected** — "Niacinamide" and "PDRN" sub-categories under Serum now sort in the intended order (content-only fix, synced from Supabase).

Internal / tooling (not user-visible):
- Removed all disabled/unused "Pro tier" code (feature was already hidden behind a disabled flag — no visible change).
- Dead-code and unused-localization-key cleanup; design-token consolidation (visually identical).
- Admin tooling hardening (loopback bind, input validation) — internal content-management tool, not part of the shipped app.

**No new Android permissions.** No `AndroidManifest.xml` changes.

**No new external network calls.** Bundle sync/admin changes are dev-time tooling, not runtime calls from the shipped app.

---

### App description update

No change to `doc/Play Store/full_description.md` or `short_description.md` — no new user-facing features this release, only bug fixes.

---

### Screenshots

No screenshot update needed — no visible UI changes on the main screens (fixes are correctness/robustness, not new UI).

---

### What's New (250-char limit)

**Hebrew:**
> עדכון תיקוני באגים: מניעת קריסות בשדרוג מגרסה ישנה, תיקון מוצרים מותאמים אישית בשגרה ובהתראות, ימים קודמים ביומן העור ניתנים ללחיצה, תיקוני טקסט אנגלי, לוח שנה ויבוא/מיזוג נתונים.

**English (if maintained):**
> Bug-fix release: fixes crashes on upgrade from older versions, custom products in scheduling & warnings, tappable past skin-journal days, English text gaps, calendar day-boundary, and import/merge fixes.

---

### Data safety section

**No change required.** No new data types, recipients, or network calls.

---

### Privacy policy

**No change required.** No new data flows.

---

### Internal checklist before submission

- [ ] `version` in `pubspec.yaml` updated to `1.5.1+10` (versionCode 9 → 10)
- [ ] Signed with the same keystore (never change the signing key)
- [ ] `flutter build appbundle --release` completes without errors
- [ ] Smoke-test: upgrade an existing install from `1.5.0+9` (DB migration path) → no crash on first launch; add a custom product → appears in order chip, day warnings, and default schedule; skin journal → tap a past day circle opens that day's log; switch device to English → Schedule Setup and product detail show English text
- [ ] `doc/Play Store/full_description.md` — no change this release
- [ ] `doc/Play Store/short_description.md` — no change this release
- [ ] No Data safety / permissions / privacy-policy actions needed this release

---

## Release history

### Released as `1.5.0+9` — Sub-category display fix, custom products in order screen & bug fixes

Minor bump from `1.4.0+8`. New capability: custom products now appear in Order Customization screen. Bug fixes: sub-category display, one product's frequency cap auto-corrected, stale offline cache cleared. No new permissions, no new network calls, no privacy policy change.

---

### Released as `1.4.0+8` — Contact us, override order indication & bug fixes

Minor bump from `1.3.1+7`. Two new user-facing capabilities, several bug fixes, no schema changes.

New features: "Contact us" option in Settings; manual order override indicator on My Day screen; override notification moved to Order Customization screen.

Bug fixes: routine summary write-race (onboarding); flipped chevrons in English layout; vertical day headers in Weekly Glance (Hebrew); order stability with removed overridden products; home icon from My Shelf entry point.

No new permissions, no new network calls, no privacy policy change.

---

### Released as `1.3.1+7` — Bug fixes (onboarding summary & chevron icons)

Patch over `1.3.0+6` (which was never submitted standalone). Bug fixes only — routine summary write-race, flipped chevrons in English UI, miscellaneous UI tweaks. No schema changes, no new permissions, no new features. Superseded immediately by `1.4.0+8` before submission.

### Drafted `1.3.0+6` — Weekly skin reminder, routine summary & product wizard (never submitted — superseded by `1.3.1+7`)

User-facing features added over `1.2.0+5`:
- **Weekly skin-tracking reminder** — dismissible home-screen card; inline photo+note capture; auto-hides when a skin-log photo exists in the last 7 days; toggle in Settings.
- **Routine summary screen** — auto-built routine preview (ordered, morning/evening) shown after product selection, used in onboarding and the new product wizard.
- **Product wizard for returning users** — streamlined re-entry flow to add/remove products without redoing full onboarding.

Bug fixes: reverted to system photo picker (`image_picker`); `subCategoryId` carried correctly; assorted UI fixes.

Data: new local settings flags for weekly-reminder state; no schema break. No new permissions, no new network calls.

### Shipped `1.2.0+5` — Custom products, manual editing & much wider product lookup

Minor bump from `1.1.0+4`. Consolidated all changes since the last shipped build into a single submission.

User-facing features:
- **Custom products** — users can add their own products and **manually enter or edit** product details (name, category, image), not just pick from the master list.
- **Automatic detail fill on scan** — scanning a barcode auto-populates product fields where a match is found.
- **Much wider product lookup** — lookup queries a broad set of external product databases and retailer/ingredient sites, matching by **product name** as well as barcode.
- **Smarter routine completion** on the daily screen.
- Also new at the time: redesigned onboarding, two-tier smart routine ordering, conflict detection & resolution, streak-first home screen, weekly product overview, Radiant Dew daily-tracking screen.

Data / storage:
- New **local** `user_custom_products` table plus sub-category / category-override support. Additive migration only.

Network / data safety (declared at submission):
- `lib/data/remote/barcode_lookup_service.dart` fans a **barcode number and/or product name** out to **nine** external product-lookup services: Open Beauty Facts, Open Food Facts, UPC Item DB, INCI Beauty, Barcode Spider, iHerb, YesStyle, Olive Young Global, InciDecoder. The product **name** being sent off-device was new in this release. Declared in the Play Console **Data safety** form (product identifier / search query, user-initiated, no personal data, no image stored or transmitted).

Permissions:
- **No new Android permissions.** `CAMERA` + `INTERNET` shipped in earlier cycles. CAMERA used for barcode scanning (core functionality; no image stored or transmitted).

Privacy policy:
- Updated to state that the barcode number **and/or product name** are sent to external product-lookup services (Hebrew + English, generic wording, no service names listed).

### Drafted `1.2.0+5` — superseded

> An earlier draft of `1.2.0+5` listed only five barcode-lookup services and was never submitted on its own; its scope was folded into the shipped `1.2.0+5` above.
