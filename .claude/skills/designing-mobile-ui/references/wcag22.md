# WCAG 2.2 AA (mobile subset)

Source: https://www.w3.org/TR/WCAG22/ · Understanding docs: https://www.w3.org/WAI/WCAG22/Understanding/

This is the floor: no other source can override it. 2.2 removed 4.1.1 Parsing. The criteria new in 2.2 are marked ★.

## Criteria that apply to this app

| SC | Level | Rule in Flutter terms |
|---|---|---|
| 1.1.1 Non-text content | A | Every meaningful icon or image has a label: `tooltip` on `IconButton`, `semanticLabel` on `Icon`/`Image`. Decorative icons get `excludeFromSemantics` / `ExcludeSemantics` |
| 1.3.1 Info & relationships | A | Headings `Semantics(header: true)`; related text merged with `MergeSemantics` (e.g. a whole `ListTile`) |
| 1.3.4 Orientation | AA | Don't lock to portrait unless essential |
| 1.4.1 Use of color | A | State (done, selected, vote, over budget) is never color-only: add an icon, text or shape |
| 1.4.3 Contrast | AA | Text 4.5:1, large text (≥ 24 px or ≥ 18.66 px bold) 3:1 |
| 1.4.4 Resize text | AA | Works at 200% text scale: no fixed heights on text containers, no clipping. Test with `MediaQuery(textScaler: TextScaler.linear(2))` |
| 1.4.10 Reflow | AA | No horizontal scroll for reading content at 320 dp width |
| 1.4.11 Non-text contrast | AA | Icons, borders of inputs, focus rings, chart marks 3:1 against adjacent colors |
| 2.4.3 Focus order | A | Reading order = visual order (check with TalkBack) |
| 2.4.6 Headings & labels | AA | Labels describe the purpose ("Ajouter aux courses", not "Ajouter") |
| ★ 2.4.11 Focus not obscured | AA | A focused field is not hidden behind the keyboard, a sticky header or a bottom bar |
| 2.5.1 Pointer gestures | A | Every multi-finger or path gesture (swipe, pinch) has a single-tap alternative |
| 2.5.2 Pointer cancellation | A | Actions fire on release (default for buttons). Don't act on `onTapDown` |
| 2.5.3 Label in name | A | The accessible name contains the visible text |
| ★ 2.5.7 Dragging movements | AA | Drag-to-reorder (recipe order, step order) also offers "Monter / Descendre" actions or a menu |
| ★ 2.5.8 Target size (min) | AA | ≥ 24×24 px or enough spacing. Material's 48 dp already exceeds it: keep it |
| ★ 3.2.6 Consistent help | A | Help and contact entry points stay in the same place across screens |
| 3.3.1 / 3.3.3 Errors | A / AA | Name the field in error and say how to fix it (the API returns `erreurs`: show them next to the field, not only in a SnackBar) |
| 3.3.2 Labels | A | Persistent label (`InputDecoration.labelText`), not a placeholder-only `hintText` |
| ★ 3.3.7 Redundant entry | A | Don't ask again for data already given in the same flow. Prefill it |
| ★ 3.3.8 Accessible authentication | AA | No cognitive test to log in. Invite codes can be pasted (keep paste enabled, no split OTP boxes that block paste) |
| 4.1.2 Name, role, value | A | Custom tappables use `Semantics(button: true, label:, value:)`, or better, a Material widget |
| 4.1.3 Status messages | AA | Timer done, item added, save error: announce with `SemanticsService.sendAnnouncement` or a `liveRegion` |

## Flutter checks (put them in widget tests)

```dart
final handle = tester.ensureSemantics();
await tester.pumpWidget(app);
await expectLater(tester, meetsGuideline(androidTapTargetGuideline));   // 48x48 dp
await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));   // every tappable has a label
await expectLater(tester, meetsGuideline(textContrastGuideline));       // 4.5:1 / 3:1
handle.dispose();
```

Then check manually on the emulator with TalkBack on and the system font size at max.
