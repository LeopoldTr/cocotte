# Nielsen Norman Group

Sources: https://www.nngroup.com/articles/ten-usability-heuristics/ · https://www.nngroup.com/topic/mobile-and-tablet-design/

## 10 usability heuristics (Nielsen), applied here

1. **Visibility of system status**: show what is happening: sync, save, timer running, who is on which step.
2. **Match with the real world**: use kitchen words ("cs", "gousse", "rayon"), in the order the user shops or cooks.
3. **User control & freedom**: undo over confirm. Leaving a flow never loses the input.
4. **Consistency & standards**: same action, same place and same word on every tab. Follow Android and Material conventions.
5. **Error prevention**: constrain input (steppers, pickers, units from a list) rather than validating afterwards.
6. **Recognition over recall**: show choices (recent ingredients, household members) instead of asking the user to type them.
7. **Flexibility & efficiency**: shortcuts for regulars (long-press, reuse last week) that don't get in the way of new users.
8. **Aesthetic & minimalist design**: every extra element competes with the one that matters.
9. **Help users recover from errors**: plain language, what happened, how to fix it, next to the cause.
10. **Help & documentation**: in-context hints on first use, not a manual.

## Mobile findings

- **Response time limits**: 0.1 s feels instant, 1 s keeps the flow, 10 s loses attention. Beyond 1 s show progress. Beyond 10 s show a determinate bar and allow leaving.
- **Skeleton vs spinner**: a skeleton when the layout is known (lists, cards). A spinner only for short, unknown-shape waits. Never a full-screen spinner on refresh when stale content exists.
- **Hidden navigation hurts discoverability**: keep the main sections visible (`NavigationBar`), not behind a menu.
- **Fat-finger and thumb reach**: frequent actions at the bottom half. Destructive actions away from frequent ones.
- **Progressive disclosure**: show the essentials, reveal details on demand (step details, nutrition). But ≤ 2 levels deep.
- **Empty states**: explain why it is empty, and the one action that fills it.
- **Forms**: labels above or floating (never placeholder-only), the right keyboard (`TextInputType.number`), inline validation after the field loses focus, not on every keystroke.
- **Error messages**: visible, near the problem, constructive, human (no codes), and they preserve the user's input.
- **Confirmation dialogs**: overuse trains users to tap through. Reserve them for irreversible, high-cost actions.
