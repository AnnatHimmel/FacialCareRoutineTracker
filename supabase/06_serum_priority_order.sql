-- ============================================================
-- Skincare Tracker — Migration 06: serum priority order
-- Adds the "Resorcinol" serum sub-category and re-ranks all
-- cat-serum sub-categories (MOD-DEC-SORT-002).
--
-- APPLIED to the live project (ddrxzzeplokmkzizailn) on 2026-12-18.
-- It changes the recommended order for EVERY user without a manual
-- order, in both the morning and the evening routine.
-- The new row was first inserted as 'sub-brightening' (Brightening) and
-- renamed live the same day (migration rename_brightening_to_resorcinol).
--
-- The bundle was regenerated afterwards with:
--   dart scripts/sync_from_supabase.dart
--
-- Data only (no schema/RPC change). Safe to re-run.
-- sub-unclassified keeps sort_order 99 (always last).
--
-- Rollback — previous values:
--   vitamin-c 1, glutathione 2, argireline 3, azelaic 4, tranexamic 5,
--   tea-tree 6, peptides 7, licorice 8, galactomyces-serum 9, bifida 10,
--   bakuchiol 11, nad 12, niacinamide 13, centella 14, pdrn 15
--   Keep the sub-resorcinol row: users may have filed products under it.
-- ============================================================

-- 1) New sub-category: resorcinol brighteners, which had no
--    sub-category of their own. No classifier keywords, so it is chosen by hand.
INSERT INTO subcategories (id, name_he, name_en, category_id, sort_order, is_active)
VALUES ('sub-resorcinol', 'רזורצינול', 'Resorcinol', 'cat-serum', 2, TRUE)
ON CONFLICT (id) DO NOTHING;

-- 2) Serum priorities
UPDATE subcategories AS s
SET sort_order = v.sort_order
FROM (VALUES
  ('sub-glutathione', 1),
  ('sub-resorcinol', 2),
  ('sub-vitamin-c', 3),
  ('sub-argireline', 4),
  ('sub-tranexamic', 5),
  ('sub-azelaic', 6),
  ('sub-tea-tree', 7),
  ('sub-licorice', 8),
  ('sub-peptides', 9),
  ('sub-galactomyces-serum', 10),
  ('sub-bifida', 11),
  ('sub-bakuchiol', 12),
  ('sub-niacinamide', 13),
  ('sub-nad', 14),
  ('sub-centella', 15),
  ('sub-pdrn', 16)
) AS v(id, sort_order)
WHERE s.id = v.id
  AND s.category_id = 'cat-serum';
