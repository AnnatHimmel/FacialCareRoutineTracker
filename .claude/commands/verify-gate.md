# /verify-gate - Canonical Full Verification Gate

The single definition of "all tests pass" for this project (per CLAUDE.md). Other commands and skills reference this gate instead of redefining it. A change is NOT verified until every applicable step below is green.

## Steps (in order, from repo root)

1. **Static analysis** — always:
   ```bash
   flutter analyze
   ```
2. **Dart unit & widget tests** — always:
   ```bash
   flutter test
   ```
3. **Playwright e2e** — mandatory if the change touches selection, scheduling, ordering, onboarding, any screen flow, or when declaring a release/feature "done" (first run is slow — it builds Flutter web):
   ```bash
   cd test/playwright && npx playwright test
   ```
4. **Admin tests** — only if `admin/` changed:
   ```bash
   cd admin && npx jest
   ```

Delegate execution to the `test-runner` agent when protecting the main context window.

## Report

```
Verification gate
═════════════════════════════════
flutter analyze     ✅ clean / ❌ N issues
flutter test        ✅ N passed / ❌ list failures
playwright e2e      ✅ N passed / ❌ list failures / ⏭ skipped (reason)
admin jest          ✅ N passed / ⏭ not applicable
═════════════════════════════════
```

## Rules

- **Never report "all tests pass" from `flutter test` alone** — the e2e suite catches UI/flow regressions the Dart tests cannot.
- A skipped step must state why (e.g. "no admin changes"). "Slow" is not a reason to skip step 3 when it applies.
- On failure: report the exact failing tests verbatim; do not rationalize failures away or mark the gate passed.
