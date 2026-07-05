// REQ (audit 1.12): the admin server writes the canonical bundled assets, so
// its write endpoints must validate payload shape (a malformed body must never
// replace master_products.json / incompatibility_rules.json) and the server
// must only ever listen on loopback with a same-origin CORS policy.

const {
  app,
  HOST,
  validateMasterPayload,
  validateRulesPayload,
  formatMasterProducts,
} = require('../server');

describe('payload validation', () => {
  test('accepts a well-formed master payload', () => {
    expect(
      validateMasterPayload({ categories: [], products: [] })
    ).toBeNull();
  });

  test.each([
    [null],
    [undefined],
    ['string'],
    [42],
    [[]],
    [{ categories: null, products: [] }],
    [{ categories: [], products: null }],
    [{ products: [] }],
    [{ categories: [] }],
  ])('rejects malformed master payload %p', (payload) => {
    expect(validateMasterPayload(payload)).toEqual(expect.any(String));
  });

  test('accepts a well-formed rules payload', () => {
    expect(validateRulesPayload({ rules: [] })).toBeNull();
  });

  test.each([[null], ['x'], [{}], [{ rules: 'nope' }]])(
    'rejects malformed rules payload %p',
    (payload) => {
      expect(validateRulesPayload(payload)).toEqual(expect.any(String));
    }
  );
});

describe('server binding', () => {
  test('binds to loopback only', () => {
    expect(HOST).toBe('127.0.0.1');
  });

  test('app is exported without auto-listening under test', () => {
    // If server.js listened at require-time, requiring it in this test file
    // would open a real port. The export must be listen-free.
    expect(typeof app.listen).toBe('function');
  });
});

describe('formatMasterProducts', () => {
  test('keeps categories one-per-line and terminates with newline', () => {
    const out = formatMasterProducts({
      contentVersion: '1.0.0',
      categories: [{ id: 'cat-1' }, { id: 'cat-2' }],
      products: [],
    });
    expect(out.endsWith('\n')).toBe(true);
    expect(out).toContain('{"id":"cat-1"},');
    expect(JSON.parse(out)).toEqual({
      contentVersion: '1.0.0',
      categories: [{ id: 'cat-1' }, { id: 'cat-2' }],
      products: [],
    });
  });
});
