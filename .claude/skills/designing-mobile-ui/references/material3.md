# Material 3 + material_ui

Sources: https://m3.material.io · https://pub.dev/packages/material_ui · token values checked against androidx Compose `ShapeTokens.kt` (2026-09), package state checked at material_ui 1.9.0 (2026-11).

## material_ui (Flutter)

- Official package (publisher flutter.dev) that replaces `package:flutter/material.dart`. Import `package:material_ui/material_ui.dart`. Requires Flutter ≥ 3.47 / Dart ≥ 3.13.
- Migration: `dart fix --apply --code=migrate_design_widgets` rewrites the imports. `GlobalMaterialLocalizations.delegates` comes from `material_ui`.
- A third-party widget that still imports `flutter/material.dart` needs `MaterialUiCompatibilityBridge` in `MaterialApp.builder`.
- **Expressive status** (1.9.0): `enum StyleVariant { material3, material3Expressive }` exists, but only `IconButtonThemeData(variant:)` consumes it, and the package still says Expressive is "under development". Since 1.8, `MaterialShapes` (the Expressive shape catalog), `RoundedPolygon` and `MaterialShapeBorder` (an `OutlinedBorder` that morphs when lerped) are shipped: use them for Expressive shapes and morphs. Do not hand-build Expressive buttons, loaders or the flexible navigation bar; for the bar, only its 64 dp height is set in `NavigationBarThemeData`.
- When `material_ui` ships a new version, re-check this section against its CHANGELOG and update the date above.
- Before using a widget, read its source and defaults in `~/.pub-cache/hosted/pub.dev/material_ui-<version>/lib/src/`. The API moves faster than any memory of it.

## Color

- Theme = `ColorScheme.fromSeed(seedColor: Color(0xFF5E7A3A))`, the app's olive green. Never hard-code a color in a widget.
- Pair each color role with its `on*` role: `primary`/`onPrimary`, `primaryContainer`/`onPrimaryContainer`, `secondary*`, `tertiary*` (accent, e.g. cuisine flags), `error*`.
- Surfaces use `surface` plus tonal levels `surfaceContainerLowest` < `Low` < (default) < `High` < `Highest`, not shadows. `surfaceVariant` is deprecated, replaced by `surfaceContainerHighest`.
- Secondary text is `onSurfaceVariant`. Borders and dividers are `outline` / `outlineVariant`.

## Typography (sp)

| Role | L | M | S |
|---|---|---|---|
| display | 57 | 45 | 36 |
| headline | 32 | 28 | 24 |
| title | 22 | 16 | 14 |
| body | 16 | 14 | 12 |
| label | 14 | 12 | 11 |

`title*` is for section or card headings, `body*` for reading, `label*` for buttons, chips and captions. Use `display*` only for a single hero value (e.g. a timer in the Cuisine tab).

Text read from a distance (Cuisine steps) still uses a reading role, just bigger: wrap the screen in `Theme(data: theme.copyWith(textTheme: ...))` with a bumped `bodyLarge`, or use `titleLarge`. Don't use `headline*` for multi-sentence text, and don't add `copyWith(fontSize:)` at the call site.

## Shape (corner radius, dp)

none 0 · extraSmall 4 · small 8 · medium 12 (cards) · large 16 · largeIncreased 20 · extraLarge 28 (dialogs, sheets) · extraLargeIncreased 32 · extraExtraLarge 48 · full (pill, FAB, chips). The "Increased" and 48 values come from Expressive.

## Layout

- 4 dp grid. Phone (compact < 600 dp) margins are 16 dp, with 8 or 16 dp between cards.
- Window classes: compact < 600, medium 600–839, expanded 840–1199, large 1200–1599, extra-large ≥ 1600. Compact uses `NavigationBar`, medium and up use `NavigationRail`.
- Touch targets are ≥ 48×48 dp even when the visual is smaller (`materialTapTargetSize: padded`, the default).

## Components: pick by intent

| Intent | Component |
|---|---|
| Top-level sections (3–5) | `NavigationBar` |
| Main action of the screen | `FloatingActionButton` (one) or `FilledButton` |
| Emphasis scale | `FilledButton` > `FilledButton.tonal` > `ElevatedButton` (only on patterned backgrounds) > `OutlinedButton` > `TextButton` |
| 2–5 mutually exclusive options | `SegmentedButton` |
| Filter a list | `FilterChip` row |
| Suggested input (ingredient, cuisine) | `ActionChip` / `InputChip` |
| Grouped content | `Card` (filled / outlined / elevated), list items as `ListTile` |
| Secondary task in context | `showModalBottomSheet` (with drag handle) |
| Must-decide interruption | `AlertDialog`: title as a question, buttons with specific verbs ("Supprimer", not "OK") |
| Brief feedback plus undo | `SnackBar` with one action. Not for errors that block the task |
| Search | `SearchAnchor` / `SearchBar` |
| Progress | `LinearProgressIndicator` (determinate when you know the %), `CircularProgressIndicator` for short waits |

## Motion

- Use the `Durations` / `Easing` constants (`Durations.medium2`, `Easing.emphasizedDecelerate`), not magic numbers.
- Motion explains a change: a container transform to open detail, fade-through between tabs. Nothing moves just for decoration.
- Respect `MediaQuery.disableAnimationsOf(context)`.
