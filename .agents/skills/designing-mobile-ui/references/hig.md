# Apple Human Interface Guidelines: principles to borrow

Sources: https://developer.apple.com/design/human-interface-guidelines/ · https://developer.apple.com/wwdc26/guides/design/

This app is Android and Material. Take the **principles** from the HIG, never its iOS **patterns** (swipe-back from the edge, bottom action sheets with "Annuler", iOS tab/nav bar styling, Liquid Glass materials).

## Principles

- **Hierarchy**: content first. Controls support the content and recede (the Liquid Glass idea: controls float over content, content stays the hero).
- **Harmony and consistency**: the same interaction is always done the same way. Follow the platform conventions.
- **Clarity over cleverness**: WWDC26 revised Liquid Glass for readability (less transparency, a tint slider). Legibility wins over effect.
- **Feedback**: every action gets an immediate, proportionate response (visual, haptic via `HapticFeedback.selectionClick()`, sound for timers).
- **Deference to user control**: people can undo, cancel, and leave. The app never traps them in a flow.

## Practices worth copying

- **Modality**: use a modal only for a focused, self-contained task, with an obvious way out. Keep it short. No modal on top of a modal.
- **Onboarding**: get people to value fast. Defer settings, ask for information when it is needed, not upfront.
- **Destructive actions**: prefer undo. When confirming, the button names the action ("Supprimer la recette") and uses the error color.
- **Writing** (WWDC26 "Craft clear names for features and labels"): short, specific, verb-first buttons, the user's words not internal jargon, the same term for the same thing everywhere.
- **Search** (WWDC26 "Design intuitive search experiences"): show recent and suggested terms before typing, results as you type, a helpful no-results state.
- **Dynamic Type**: layouts adapt to large text, which is the same requirement as WCAG 1.4.4.
- **Minimum target**: 44×44 pt (Material's 48 dp applies here).
