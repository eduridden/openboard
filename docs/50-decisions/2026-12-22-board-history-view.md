# A window for agents' changes

2026-12-22 · Status: proposed — the design in the [wave 2 scope brief](../60-plans/2026-12-22-solid-wave-2-brief.md#builder-d-the-agent-changes-window), taken by the build. Showing the records and the Put back button are Julian's choices.

## Context

Agents' changes to projects, lanes, labels and modules are [recorded](2026-12-22-board-history.md). The user needs to see them and take one back. This phase adds no new feature, so a new screen needed Julian's exception.

## Julian's answers of 2026-12-22, as relayed by the lead

- The records are shown in the app. He picked "Yes, show them"; the lead reports he was told this adds a new screen against the no-new-features rule.
- Each record gets a button: he picked "add the button" for Put back.
- He approved the line now in the [north star](../00-project/north-star.md), under Out of scope: "New features in this phase, except the Agent Changes window, which lets the user see and reverse agent changes (Julian, 2026-12-22)."

That line is the dated exception. The brief asks for no other.

## Decision

- A second window, "Agent Changes", opened from the Window menu. It is suppressed at launch and not restored from the last run.
- One list for all projects, newest first by time (changed after the wave 2 review: an import adds older records at the end of the kept list). Of two made at the same moment, the one kept later is first.
- Put back goes through `AppModel.edit`, so there is one save path and ⌘Z in the main window undoes it. It asks first when it removes something and "Ask before deleting" is on. A refusal is shown in this window only.
- The Item and Project menu commands act on the main window's selection, so each does nothing while this window, or a question of it, is the key window. That check is made when the command runs. Greying the menus uses a focused value and is only a sign; nothing depends on it.
- All text from a record is drawn verbatim. Long names and summaries are cut; each name in a summary after 80 characters, the summary after 1,000.
- Each row that can be put back shows how many items and claims that would change, found by putting it back on a copy. There is no new question.

## Sources

Apple's documentation, read on 2026-12-23:

- [defaultLaunchBehavior(_:)](https://developer.apple.com/documentation/swiftui/scene/defaultlaunchbehavior(_:)) and [suppressed](https://developer.apple.com/documentation/swiftui/scenelaunchbehavior/suppressed): no presentation at launch without restored state.
- [restorationBehavior(_:)](https://developer.apple.com/documentation/swiftui/scene/restorationbehavior(_:)): no restoring from the last run.
- [Window](https://developer.apple.com/documentation/swiftui/window): the title is listed in the Windows menu.
- [focusedSceneValue(_:_:)](https://developer.apple.com/documentation/swiftui/view/focusedscenevalue(_:_:)) and [FocusedValues](https://developer.apple.com/documentation/swiftui/focusedvalues): how commands read the active scene.

Developers report on [Apple's forums](https://developer.apple.com/forums/thread/763072) that `focusedSceneValue` may not work with a `Window` scene (only the title was seen; the page did not load). That is why the commands check the key window themselves.

## Consequences

- Nothing here has an automated test. The rules of putting back are tested in `BoardKit`; the screen and the menus are [checked by hand](../75-usertests/2026-12-22-agent-changes-window.md).
- A cut summary cannot be read in full in the window.
- Other commands (New Item, New Project, Go, export and import) work from this window as before. None changes the board without a further step in the main window.
- The Settings window does not stop the Item and Project commands. That was so before this change.
