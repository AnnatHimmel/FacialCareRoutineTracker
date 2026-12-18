const fs = require('fs');
const path = require('path');
const { PRODUCT_IMAGES, selectImages } = require('../upload_images');

describe('upload_images', () => {
  test('without ids, every product image is selected', () => {
    expect(selectImages([])).toEqual(PRODUCT_IMAGES);
  });

  test('with ids, only those products are selected', () => {
    expect(selectImages(['prod-040', 'prod-007']).map((p) => p.id).sort())
      .toEqual(['prod-007', 'prod-040']);
  });

  test('an unknown id is rejected instead of silently skipped', () => {
    expect(() => selectImages(['prod-040', 'prod-999'])).toThrow('prod-999');
  });

  test('every mapped image exists and no id or file is mapped twice', () => {
    const dir = path.join(__dirname, '..', '..', 'assets', 'images', 'products');
    for (const { file } of PRODUCT_IMAGES) {
      expect(fs.existsSync(path.join(dir, file)) ? file : `missing ${file}`).toBe(file);
    }
    expect(new Set(PRODUCT_IMAGES.map((p) => p.id)).size).toBe(PRODUCT_IMAGES.length);
    expect(new Set(PRODUCT_IMAGES.map((p) => p.file)).size).toBe(PRODUCT_IMAGES.length);
  });
});
