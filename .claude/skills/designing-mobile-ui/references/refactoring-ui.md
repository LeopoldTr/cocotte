# Refactoring UI (Wathan & Schoger)

Source: https://www.refactoringui.com

## Hierarchy

- Not everything is equal: pick the primary element, then de-emphasize the rest rather than enlarging the primary.
- Build hierarchy with **weight and color before size**. `onSurface` for primary text, `onSurfaceVariant` for secondary, a lighter weight for tertiary.
- Labels are a last resort: "4 portions" beats "Portions : 4". Keep label-value pairs for scan-heavy data only.
- Separate visual hierarchy from document hierarchy: a section title can be small (`titleSmall`, muted) when the content matters more.
- Button hierarchy follows action importance, not position. Destructive actions are secondary unless they are the point of the screen.

## Layout & spacing

- Start with too much white space, then remove.
- Use a constrained scale (4, 8, 12, 16, 24, 32, 48 dp), never arbitrary values.
- More space between groups than within them (proximity).
- Don't fill the width just because it's there. Text blocks stay ≤ ~70 characters per line (matters in landscape and on tablets).

## Text

- Few sizes, from the type scale. Line height tighter for large text and looser for body.
- Never grey text on a colored background: use the matching `on*` role or reduce opacity of the same hue.
- Align numbers (prices, quantities) with `FontFeature.tabularFigures()`.

## Color

- Define a palette (the M3 `ColorScheme` is it) and pick from it. Never eyeball a new shade.
- Use accent colors for meaning (success, warning, flags), sparingly.

## Depth

- Elevation means "closer": use it only for things above the content (sheets, menus, FAB). In M3, prefer tonal surfaces to shadows.
- Fewer borders: separate with spacing, background tone, or a shadow, instead of a line.

## Details

- Empty states deserve design: illustration or icon, one sentence, one action.
- Supercharge defaults: icons in list items, accent borders on the active card, custom checkboxes where brand matters.
- Real content, not lorem ipsum. French strings, long ingredient names, 12 people in a household.
