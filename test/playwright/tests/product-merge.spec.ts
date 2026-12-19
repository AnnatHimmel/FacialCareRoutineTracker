import { test, expect, Page } from '@playwright/test';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import {
  BOOT_TIMEOUT, bootFlutter, enableSemantics, seedPrefs, fillField, tapText, text, button, expectText,
} from '../helpers/flutter';

const root = resolve(__dirname, '../../..');
const catalog = JSON.parse(readFileSync(resolve(root, 'assets/data/master_products.json'), 'utf8'));
const master = catalog.products.find((p: { id: string }) => p.id === 'prod-041');
const customName = 'vitamin c 30% serum';

// CanvasKit exposes only visible rows; scroll the actual form to reveal controls.
async function reveal(page: Page, label: string): Promise<void> {
  for (let i = 0; i < 14; i++) {
    if (await text(page, label).first().isVisible()) return;
    await page.mouse.move(206, 480);
    await page.mouse.wheel(0, 350);
    // Wheel dispatch resolves before Flutter paints its next semantics frame.
    await page.waitForTimeout(150);
    try {
      await text(page, label).first().waitFor({ state: 'visible', timeout: 500 });
      return;
    } catch {
      // The next portion of this virtualized form may contain the control.
    }
  }
  await expectText(page, label);
}

async function navigate(page: Page, path: string): Promise<void> {
  await bootFlutter(page, '/#' + path);
  // Changing only the hash does not restart the Flutter router.
  await page.reload({ waitUntil: 'domcontentloaded' });
  await page.waitForSelector('flutter-view', { timeout: BOOT_TIMEOUT });
  await enableSemantics(page);
}

async function press(page: Page, label: string): Promise<void> {
  const target = button(page, label).first();
  await target.waitFor({ state: 'visible' });
  await target.dispatchEvent('click');
}

async function createCustom(
  page: Page, l: Record<string, string>, locale: string, morningOnly: boolean,
): Promise<void> {
  await navigate(page, '/products');
  // Keep the non-exact compound accessible name: title and description merge.
  const manualCard = page.getByRole('button', { name: l.productSelManualCardTitle }).first();
  await manualCard.waitFor({ state: 'visible' });
  await manualCard.dispatchEvent('click');
  await fillField(page, l.customProductNameHint, customName);
  await reveal(page, l.customProductSmartCompleteManual);
  await press(page, l.customProductSmartCompleteManual);
  // The app classifies this name by itself a moment after the form opens.
  const hint = text(page, l.customProductCategoryHint);
  await hint.waitFor({ state: 'hidden', timeout: 5_000 }).catch(() => {});
  if (await hint.isVisible()) {
    await tapText(page, l.customProductCategoryHint);
    const category = catalog.categories.find((c: { id: string }) => c.id === master.categoryId);
    await tapText(page, category.name[locale]);
  }
  if (morningOnly) {
    // This serum defaults to both slots; turn evening off for a lossless merge.
    await reveal(page, l.slotEveningRoutine);
    await press(page, l.slotEveningRoutine);
  }
  await reveal(page, l.customProductSave);
  await press(page, l.customProductSave);
  await expect(text(page, l.customProductTitle)).toHaveCount(0);
}

for (const locale of ['en', 'he']) {
  const l = JSON.parse(readFileSync(resolve(root, `lib/core/l10n/app_${locale}.arb`), 'utf8'));
  // Read the exact singular branch from ARB rather than duplicating UI copy.
  const oneMatch = l.uc24MatchCount.match(/=1\{([^{}]+)\}/)?.[1];
  if (!oneMatch) throw new Error(`Missing singular UC24 count for ${locale}`);
  test(`UC24 card answers: Different Undo and lossless Same Undo (${locale})`, async ({ page }) => {
    test.setTimeout(180_000);
    await seedPrefs(page, {
      onboarding_completed: true, app_language: locale,
      user_name: 'Merge Test', user_gender: 'female', tap_hint_seen: true,
    });
    await createCustom(page, l, locale, true);
    await navigate(page, '/collection');
    const heading = page.getByRole('heading', { name: oneMatch, exact: true });
    await expect(heading).toBeVisible({ timeout: 20_000 });
    await expect(button(page, l.uc24SameProduct)).toHaveCount(1);
    await expect(button(page, l.uc24DifferentProduct)).toHaveCount(1);
    await expectText(page, l.uc24CardDisclosure);

    // One tap records Different without opening any comparison.
    await press(page, l.uc24DifferentProduct);
    await expectText(page, l.uc24DifferentSaved);
    await expect(heading).toHaveCount(0);
    await expect(text(page, l.uc24MatchTitle)).toHaveCount(0);
    await press(page, l.uc24UndoAnswer);
    await expect(heading).toBeVisible({ timeout: 20_000 });
    await expect(button(page, l.uc24SameProduct)).toBeVisible();

    // No notes, photo, category correction or lost slot: merge on the card.
    await press(page, l.uc24SameProduct);
    await expect(button(page, l.uc24UndoMerge)).toBeVisible({ timeout: 20_000 });
    await expect(text(page, l.uc24MatchTitle)).toHaveCount(0);
    await expect(heading).toHaveCount(0);
    await expect(button(page, l.collectionAddRemoveProduct)).toBeVisible();
    await press(page, l.uc24UndoMerge);
    await expect(heading).toBeVisible({ timeout: 20_000 });
    await expect(button(page, l.uc24SameProduct)).toBeVisible();
    await expect(button(page, l.uc24DifferentProduct)).toBeVisible();
  });

  test(`UC24 comparison, one-tap merge with a lost slot and Shelf Undo (${locale})`, async ({ page }) => {
    test.setTimeout(180_000);
    // Flutter announces live regions through a separate, short-lived element,
    // so the widget tests check that part; here the count must be a heading.
    const matchHeading = page.getByRole('heading', { name: oneMatch, exact: true });
    await seedPrefs(page, {
      onboarding_completed: true, app_language: locale,
      user_name: 'Merge Test', user_gender: 'female', tap_hint_seen: true,
    });
    await createCustom(page, l, locale, false);

    await navigate(page, '/collection');
    // Shelf rows combine the product name with other details in their button name.
    const customRow = page.getByRole('button', { name: customName }).first();
    await customRow.waitFor({ state: 'visible' });
    await customRow.dispatchEvent('click');
    await reveal(page, l.uc24ReplaceProduct);
    await press(page, l.uc24ReplaceProduct);
    await expect(page.getByRole('textbox', { name: l.uc24SearchMasterProducts })).toBeVisible();
    await expectText(page, l.uc24BestMatches);
    // The matching app product is shown once, not repeated in the full list.
    await expect(page.getByRole('button', { name: master.name })).toHaveCount(1);
    await fillField(page, l.uc24SearchMasterProducts, master.name);
    await expect(page.getByRole('button', { name: master.name })).toHaveCount(1);
    await press(page, l.uc24Close);

    await navigate(page, '/collection');
    await expect(matchHeading).toBeVisible({ timeout: 20_000 });
    await expect(button(page, l.uc24CompareDetails)).toHaveCount(1);
    await press(page, l.uc24CompareDetails);
    await expectText(page, l.uc24MatchTitle);
    // Closing is not an answer. The same waiting card survives a real reload.
    await press(page, l.uc24Close);
    await expect(matchHeading).toBeVisible({ timeout: 20_000 });
    await navigate(page, '/collection');
    await expect(matchHeading).toBeVisible({ timeout: 20_000 });
    await expect(button(page, l.uc24SameProduct)).toBeVisible();
    // The card names the routine it will leave, before any answer.
    const leaves = l.uc24CardRemovedSlot.replace('{slots}', l.slotEvening);
    await expectText(page, `${leaves} ${l.uc24UndoWindow}`);
    await press(page, l.uc24CompareDetails);
    await expectText(page, l.uc24MatchTitle);
    await expectText(page, customName);
    await expectText(page, master.name);
    for (const disclosure of [
      l.uc24MasterDetailsTitle, l.uc24MasterDetailsBody,
      l.uc24PersonalDetailsTitle, l.uc24PersonalDetailsBody,
      l.uc24HistoryTitle, l.uc24HistoryBody,
    ]) {
      await reveal(page, disclosure);
      await expectText(page, disclosure);
    }
    await reveal(page, l.uc24SameProduct);
    // The new custom product defaults to morning + evening; prod-041 is AM only.
    const same = button(page, l.uc24SameProduct).first();
    await expect(same).toHaveAttribute('aria-disabled', 'true');
    const confirmation = page.getByRole('checkbox').first();
    await expect(confirmation).toHaveAttribute('aria-checked', 'false');
    await confirmation.dispatchEvent('click');
    await expect(same).not.toHaveAttribute('aria-disabled', 'true');
    await press(page, l.uc24SameProduct);
    // Card-origin confirmation stays on the Shelf, including snackbar Undo.
    await expect(button(page, l.uc24UndoMerge).first()).toBeVisible({ timeout: 20_000 });
    await expect(button(page, l.uc24SameProduct)).toHaveCount(0);
    await expect(button(page, l.collectionAddRemoveProduct)).toBeVisible();
    await expect(matchHeading).toHaveCount(0);
    await expect(button(page, l.uc24CompareDetails)).toHaveCount(0);
    await press(page, l.uc24UndoMerge);
    await expect(matchHeading).toBeVisible({ timeout: 20_000 });
    await expect(button(page, l.uc24SameProduct)).toHaveCount(1);
    await expect(button(page, l.collectionAddRemoveProduct)).toBeVisible();

    // Merge again so reload also verifies the persistent details-sheet Undo.
    // This time from the card: one tap, although the evening slot is lost.
    await press(page, l.uc24SameProduct);
    await expect(button(page, l.uc24UndoMerge).first()).toBeVisible({ timeout: 20_000 });
    // Flutter exposes a message with an action as a labelled group or as text.
    const merged = l.uc24MergedRemovedSlot.replace('{slots}', l.slotEvening);
    await expect(
      page.getByRole('group', { name: merged, exact: true }).or(text(page, merged)).first(),
    ).toBeVisible({ timeout: 20_000 });
    await expect(text(page, l.uc24MatchTitle)).toHaveCount(0);
    await expect(page.getByRole('checkbox')).toHaveCount(0);
    await expect(button(page, l.uc24SameProduct)).toHaveCount(0);

    // Reload deliberately: discover persistent Undo by tapping the actual Shelf
    // row, without relying on the success snackbar or a direct details address.
    await navigate(page, '/collection');
    const masterRow = page.getByRole('button', { name: master.name }).first();
    await masterRow.waitFor({ state: 'visible' });
    await masterRow.dispatchEvent('click');
    await expect(button(page, l.uc24UndoMerge)).toBeVisible();
    await press(page, l.uc24UndoMerge);
    await expectText(page, customName);
    await expect(button(page, l.customProductEditButton)).toBeVisible();

    await navigate(page, '/collection');
    await expectText(page, customName);
    // Restoring the source also restores eligibility for future match review.
    await expect(matchHeading).toBeVisible({ timeout: 20_000 });
    await expect(button(page, l.uc24SameProduct)).toBeVisible();
  });
}
