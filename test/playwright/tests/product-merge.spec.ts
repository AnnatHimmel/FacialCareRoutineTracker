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

for (const locale of ['en', 'he']) {
  const l = JSON.parse(readFileSync(resolve(root, `lib/core/l10n/app_${locale}.arb`), 'utf8'));
  test(`UC24 suggestion, confirmed merge and persistent Shelf Undo (${locale})`, async ({ page }) => {
    test.setTimeout(180_000);
    await seedPrefs(page, {
      onboarding_completed: true, app_language: locale,
      user_name: 'Merge Test', user_gender: 'female', tap_hint_seen: true,
    });
    await navigate(page, '/products');
    // The card exposes its title and description as one accessible name.
    const manualCard = page.getByRole('button', { name: l.productSelManualCardTitle }).first();
    await manualCard.waitFor({ state: 'visible' });
    await manualCard.dispatchEvent('click');
    await fillField(page, l.customProductNameHint, customName);
    await reveal(page, l.customProductSmartCompleteManual);
    await press(page, l.customProductSmartCompleteManual);
    // The offline classifier may already choose a category from the name.
    if (await text(page, l.customProductCategoryHint).isVisible()) {
      await tapText(page, l.customProductCategoryHint);
      const category = catalog.categories.find((c: { id: string }) => c.id === master.categoryId);
      await tapText(page, category.name[locale]);
    }
    await reveal(page, l.customProductSave);
    await press(page, l.customProductSave);
    await expect(text(page, l.customProductTitle)).toHaveCount(0);

    await navigate(page, '/collection');
    // Shelf rows combine the product name with other details in their button name.
    const customRow = page.getByRole('button', { name: customName }).first();
    await customRow.waitFor({ state: 'visible' });
    await customRow.dispatchEvent('click');
    await reveal(page, l.uc24ReplaceProduct);
    await press(page, l.uc24ReplaceProduct);
    await expect(page.getByRole('textbox', { name: l.uc24SearchMasterProducts })).toBeVisible();
    await press(page, l.uc24Close);

    await navigate(page, '/collection');
    await expectText(page, l.uc24ReviewMatch);
    await press(page, l.uc24ReviewMatch);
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
    // Pushing details preserves Back without necessarily updating the hash.
    // Wait for the completed transaction and dismissed comparison before reload.
    // The message text leaves the semantics tree quickly, so use the Undo card.
    await expect(button(page, l.uc24UndoMerge).first()).toBeVisible({ timeout: 20_000 });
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
    await expectText(page, l.uc24ReviewMatch);
  });
}
