---
name: designing-mobile-ui
description: Use when designing, building, or reviewing any screen, widget, flow, or interaction in the Flutter app (app/lib) — choosing a Material component, layout, spacing, typography, color, motion, empty/error/loading states, wording, or checking accessibility, touch targets, contrast, or usability.
---

# Designing mobile UI (batch-cooking app)

## Overview

The app is an Android-first Flutter client built with `material_ui` (Material 3), in French and English, for a household that plans meals together and then cooks from the phone. Design decisions come from six sources, applied in this order when they conflict:

| Rank | Source | Role | Reference |
|---|---|---|---|
| 1 | WCAG 2.2 AA | Floor, never traded away | `references/wcag22.md` |
| 2 | Material 3 (m3.material.io) + `material_ui` | Platform and components | `references/material3.md` |
| 3 | NN/g | Evidence on usability | `references/nngroup.md` |
| 4 | Laws of UX | Cognitive rules of thumb | `references/laws-of-ux.md` |
| 5 | Refactoring UI | Visual polish | `references/refactoring-ui.md` |
| 6 | Apple HIG | Principles only, not iOS patterns | `references/hig.md` |

Read only the reference(s) you need for the decision in front of you.

## Usage context of this app

- **Cuisine** (full screen, opened from the session card of Semaine, not a tab): wet or busy hands, phone propped up 50 cm away, several cooks, timers running, screen kept on (`wakelock_plus`). Needs large text, large targets, one step at a time, state readable at a glance.
- **Semaine / Recettes / Courses / Foyer tabs**: shared household planning, often on the couch or in the shop. Courses is used one-handed while walking, so check-off actions go in the thumb zone and are reversible.
- UI text is French by default, English when chosen on this phone (Foyer, welcome screens): every string is a key in both `app/lib/l10n/app_fr.arb` (source) and `app_en.arb`, read through `context.t`. French labels are often 30% longer than English ones, so check in French that buttons and chips don't truncate.

## Workflow for a screen

1. State the user's goal on this screen in one sentence, and its context (see above).
2. Pick the M3 component from `references/material3.md`. Before using it, read its API in the installed `material_ui` version (`~/.pub-cache/hosted/pub.dev/material_ui-*/lib/src/`).
3. Apply the numbers in the Quick reference table.
4. Design the four states: content, empty, loading, error.
5. Add a11y checks to the widget test (`references/wcag22.md` › Flutter checks).
6. Render with `flutter test --update-goldens test/shots_test.dart` and look at `test/shots/*.png`. Code that compiles is not a verified UI.

## Quick reference

| Value | Rule |
|---|---|
| Touch target | ≥ 48×48 dp (WCAG floor 24 px). Material buttons, chips and `IconButton` pad themselves (`materialTapTargetSize: padded`, the default). `InkWell`, `GestureDetector` and `shrinkWrap` don't: size them yourself. Verify with `androidTapTargetGuideline` |
| Spacing | multiples of 4 dp; screen margin 16 dp on phones |
| Body text | `bodyLarge` 16 sp minimum for reading |
| Cuisine text (read at ~50 cm) | step text ≥ 22 sp: `titleLarge`, or a larger `bodyLarge` defined once in a `Theme` around the Cuisine screen. Never an inline `fontSize` |
| Contrast | text 4.5:1, large text and icons/borders 3:1 |
| Primary action | one `FilledButton` or FAB per screen region |
| Navigation | `NavigationBar` 3–5 destinations (current: 4 tabs) |
| Feedback | < 100 ms visual response; > 1 s shows progress |
| Destructive | prefer undo (SnackBar action) over a confirm dialog |
| Colors | always `Theme.of(context).colorScheme` roles, never hex literals |
| Text styles | always `Theme.of(context).textTheme`, never raw `fontSize` |

## Common mistakes

- Hand-building a Material 3 Expressive component: `material_ui` only ships `StyleVariant` for IconButton and the `MaterialShapes` catalog so far (see material3.md).
- An icon-only button without `tooltip`, so no screen-reader label.
- Drag-to-reorder with no alternative (WCAG 2.5.7). Offer move up/down actions.
- Color as the only signal (done/not done, vote). Add an icon or text.
- A spinner on a blank screen for data that has a known shape. Use a skeleton or keep the stale content.
- Copying iOS patterns (swipe-back, bottom action sheets with Cancel) into this Android app.
- Tapping around the emulator to check a design: it runs on production data. Use `shots_test` fixtures.
