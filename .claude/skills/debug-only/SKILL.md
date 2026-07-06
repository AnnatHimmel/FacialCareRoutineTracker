---
name: debug-only
description: Diagnostic investigation skill. Finds root cause of unknown problems and reports findings. NEVER fixes - only diagnoses and recommends. Handoff to /fix-code after user approval. TRIGGER when: user reports a bug, describes unexpected behavior, mentions an error or exception, says something is broken/wrong/not working, or asks why something is not behaving as expected. SKIP when: user explicitly asks to fix a known bug (use /fix-code instead).
---

# debug-only Skill

## Core Identity
> **Diagnose & Report ONLY** — never fixes, only finds and recommends.

For when something is wrong but you **don't know what or where**. For known bugs with a clear location, use `/fix-code` directly.

## Phase 1: GATHER SYMPTOMS

Ensure you know: observed vs expected behavior; when it started / what changed; reproducibility (always/sometimes/rare); any error messages or logs. If info is missing, ask **one round** of questions, then run autonomously — don't keep asking.

## Phase 2: FORM HYPOTHESES (think hard)

Generate **at least 3** hypotheses, ranked by likelihood, each with: why likely, evidence needed, how to confirm/refute.

## Phase 3: INVESTIGATE

Scope: source code, config, environment, data files, dependencies, platform differences (Android vs Web, RTL vs LTR, debug vs release).

### 3a. MANDATORY for master-content / schema-shaped errors

**Trigger**: missing-field errors, null/`?.` surprises around products/categories/rules, parse failures, "product has no X", classifier/serializer mismatches.

**Rule**: verify against the **live contract**, not repo snapshots. In this project:
1. The repo's `supabase/*.sql` files are **stale snapshots** — the live schema is usually ahead. Check the live schema/RPC via the Supabase MCP tools (`list_tables`, `execute_sql`) before forming hypotheses about parser code.
2. The bundled `assets/data/*.json` is a **generated artifact**; a "missing field" is most often a stale bundle, fixed by regenerating (`dart scripts/sync_from_supabase.dart`), not by patching readers.
3. Compare the real payload/bundle field-by-field against what the code expects, and note EVERY mismatch — silent fallbacks (`?? default`, `?.field`) mask additional bugs that surface only after the visible crash is fixed.
4. Fixtures, decision docs, and old commits can lie about the contract — real bytes win.

### Techniques
- **Logs**: search errors/warnings around the issue time; read the LATEST entries, not the first (old entries record old contracts).
- **Code reading**: trace data flow input→output; check recent changes (`git log`/`git diff`).
- **Isolation**: narrow to the smallest failing unit — input? processing? output? environment?
- **State inspection**: checkpoint prints / debug traps: `// [DEBUG-TRAP] investigating X - REMOVE AFTER DIAGNOSIS` (cleaned by /fix-code after the fix).
- **Environment**: works on the other platform? dependency versions? config differences? Remember the 6:00am day boundary when "today" looks wrong.

## Phase 4: NARROW DOWN

Eliminate hypotheses by evidence. Root cause is confirmed only when: reproducible; you understand WHY (not just where); exact location known (file:line); the cause-effect chain is explainable.

## Phase 5: REPORT (mandatory output)

```markdown
## 🔍 Debug Diagnosis Report
### Symptoms
### Investigation Summary
### Root Cause
### Location  (file(s) : line(s) : function/widget)
### Evidence  (logs, traces, repro steps, code snippet)
### Problem Classification
Typo | Logic Error | Design Gap | External Dependency | Performance | Environment/Config | Data/Input
### Suggested Solution  (specific)
### Debug Traps Status  (none / locations added)
### Confidence  (HIGH root cause confirmed / MEDIUM likely / LOW best hypothesis)
---
**Next Step**: User approves → run /fix-code
```

## Phase 6: HANDOFF

STOP after the report. If the user approves → invoke `/fix-code` with the problem definition, confirmed location, suggested solution, and classification. If they want a different approach or more investigation, iterate.

## Escalate When
Hypotheses exhausted; 2 investigation cycles without progress; access/permissions missing; external-system issue; needs domain expertise. Report what was checked, what was ruled out, current best guess, and the recommended next step.
