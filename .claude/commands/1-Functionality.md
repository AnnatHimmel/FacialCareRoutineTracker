# /1-Functionality - Functionality Discovery Interview

## ⚠️ LIVING-DOC GUARD (read first)

`doc/FUNCTIONALITY.md` is a **living doc describing the shipped app** (CLAUDE.md keeps it in sync with code on every change), and `docs/skincare-tracker-prd.md` is the authoritative requirements source. If `doc/FUNCTIONALITY.md` exists and is non-template:

- Switch to **update-in-place mode**: interview only about the NEW/CHANGED functionality, then edit only the affected sections. Keep the doc's existing structure and numbering.
- **Never regenerate the doc from the template below** and never reset its structure. The template is for genuinely new documents only.

## Purpose
Interactive interview to discover, document, and refine functionality. Conduct a conversation with the user until the functionality description is complete.

## Interview Categories (track completion per category)

| Category | Weight | Key Questions |
|----------|--------|---------------|
| Core Purpose | 15% | What does this do? What problem does it solve? |
| Project Type | 10% | CLI / UI / Hybrid / API / Library? |
| Target Users | 10% | Who uses this? Technical level? |
| Inputs | 15% | What data comes in? Formats? Sources? Validation? |
| Outputs | 15% | What does it produce? Formats? Destinations? |
| Core Features | 15% | Main features? Priority order? |
| Edge Cases | 10% | What can go wrong? Error handling? |
| Constraints | 10% | Platform? Performance? Security? Dependencies? |

For app-feature interviews, also cover the project-specific angles: Android vs Web behavior, offline-first, Hebrew RTL + English, the 6:00am day boundary, and master-content vs user-data domain.

## Process

1. Load the existing doc (or create from the template for a brand-new document) and assess completeness per category.
2. Interview: ONE focused question at a time; summarize understanding before moving on; probe vague answers; accept "I don't know yet" as TBD.
3. After each exchange, show a short completeness score (per category, total 0–100%) and the top remaining gaps.
4. Loop until ≥90% complete, updating the doc as you go.
5. When ≥90%: save the doc, summarize, and **recommend** running `/2a-Architect` next. Do not auto-execute it.

## Template (new documents only)

```markdown
# Functionality Specification
Project: [Name] | Created: [Date] | Completeness: [XX]%

## 1. Core Purpose
**Problem Statement** / **Solution Summary**
## 2. Project Type
CLI / UI / Hybrid / API / Library
## 3. Target Users
Primary users, technical level, use context
## 4. Inputs
| Input | Format | Source | Validation |
## 5. Outputs
| Output | Format | Destination | Example |
## 6. Core Features (Priority Order)
## 7. Edge Cases & Error Handling
| Scenario | Expected Behavior |
## 8. Constraints
Platform / Performance / Security / Dependencies
## 9. Open Questions (TBD)
```

## Do NOT:
- Ask multiple questions at once
- Move on without confirming understanding
- Regenerate or restructure an existing living doc
- Auto-execute the next phase command
