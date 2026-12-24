# User test: OpenBoard actions in Spotlight and Shortcuts, write

2026-12-23 · OBD-43, [plan](../60-plans/2026-12-23-app-intents-actions.md), AC-20, AC-21, AC-22 and rule S9. This is the hand script for wave 4: the actions "Add Item", "Move Item" and "Archive Item", the name the history shows, the refusals, and two things the plan left open (decisions b and c). **Use the Sample app only, until the last section.** Do the read-only script first ([read script](2026-12-23-app-intents-read.md)); this one starts when it has passed.

Facts the proofs found ([proofs note](../10-research/2026-12-23-app-intents-proofs.md)):

- After each build, **open the app once** before Spotlight or Shortcuts offer its actions.
- In the current Shortcuts app, `⌘N` does nothing. To start a new shortcut, run `open "shortcuts://create-shortcut"` in Terminal.

The sample board: OpenBoard App, Personal Website (key WEB), Home Renovation, Learning Japanese, and Old Blog (archived). Every command here runs in Terminal at the root of the checkout under test.

## Before you start

1. Quit OpenBoard Sample if it is open. Also quit your everyday OpenBoard, and pause every agent session that can write to your board, until step 36. If they stay on, the board's date changes and step 36 means nothing.
2. In Finder, select your real board's `Library.json` and press `⌘I`. Write down **Modified** now, before any other step: `________`. Do not open the file.
3. Use a checkout of the build under test. `./build.sh` replaces files in `dist/`, so use one that no agent app runs the server from.
4. If you copied an older OpenBoard Sample somewhere else (for example in your Applications folder), quit it and move that copy to the Bin first. Two copies make macOS offer the actions twice.

## Build and open the sample

5. Run `./build.sh --sample`.
   **Expect:** the tests pass, and the last lines say `Built` and the path of `dist/OpenBoard Sample.app`. No line says "Built without actions".
6. Run `shasum -a 256 dist/sample-data/Library.json` and write the value down: `________`.
7. Run `open "dist/OpenBoard Sample.app"`.
   **Expect:** the app's menu says "OpenBoard Sample" and the window shows the sample projects. If you see your own projects, quit it and stop here.
8. Leave it open for this section. (Open it once after every build, or the actions do not show.)

## Read the app name first (S9)

Before you run any action below, read the app name printed under it in Spotlight or in the Shortcuts action list. **It must say "OpenBoard Sample".** If it says "OpenBoard", do not run it.

9. Press `⌘Space` and type `Add Item`, then `Move Item`, then `Archive Item`.
   **Expect:** each is offered, and each says "OpenBoard Sample" under it.
10. Type `Delete`.
    **Expect:** no OpenBoard action is offered (AC-21).
11. In Terminal run `open "shortcuts://create-shortcut"` and look through the OpenBoard Sample actions.
    **Expect:** four actions: Add Item, Move Item, Archive Item, List Items in Progress. No delete (AC-21).

## Add Item, app open (AC-20)

Make one shortcut in the Shortcuts app with the action "Add Item" and these values. Name it `Sample add`.

| Box | Value |
|---|---|
| Project | `WEB` |
| Title | `Hand test item` |
| Lane | `To Do` |
| Notes | `Made by a shortcut.` |

12. Run it. With the OpenBoard Sample window showing Personal Website, watch the To Do lane.
    **Expect:** within about two seconds a card "Hand test item" appears in To Do. The action's answer gives its reference, for example `WEB-14`. Write it down: `________`.
13. Open the card and read its notes and its history.
    **Expect:** the notes say "Made by a shortcut." The history shows "created" by **Shortcuts**. It does not show you, and it is not empty.
14. Run the shortcut again with the Lane box empty.
    **Expect:** a second "Hand test item" lands in the first lane, Backlog. Write its reference: `________`.
15. Run it with the Project box `Nope`.
    **Expect:** a refusal in its own words that names the real projects. Not a general "the operation failed". No card is added.
16. Run it with only spaces in the Title box.
    **Expect:** a refusal that says "Give the item a name." No card is added.

## Move Item, app open (AC-20)

Make a second shortcut with "Move Item": Item `WEB-9`, Lane `Done`. Name it `Sample move`. WEB-9 is "Write the About page", now in In Progress.

17. Run it.
    **Expect:** within about two seconds the card moves to Done, at the top of that lane. The history shows the lane change by **Shortcuts**.
18. Change the Lane box to `In Progress` and run it again.
    **Expect:** the card is back in In Progress, with a second history line by Shortcuts.
19. Put the lane `Nowhere` in the box and run.
    **Expect:** a refusal that lists the real lane names. The card does not move.
20. Put the item `WEB-999` in the Item box and run.
    **Expect:** a refusal that says there is no such item. Nothing changes.

## Archive Item, and the way back (AC-20, AC-21)

Make a third shortcut with "Archive Item": Item is the reference from step 12. Name it `Sample archive`.

21. Run it.
    **Expect:** the card leaves the board within about two seconds. The answer says it is archived, not deleted. It is in the app's Archive.
22. Open the Archive in the app and bring the item back from there.
    **Expect:** the card is on the board again, in To Do. The history shows archived by **Shortcuts**, then the restore (AC-21: the way back is in the app).
23. Run the archive shortcut again, so the item is archived once more.
24. Run the archive shortcut a **second time**, on the item that is already archived.
    **Expect:** a message in its own words that the item is already archived. It is not a general failure. Nothing changes.
25. Run the move shortcut on that archived item (Item is the same reference, any lane).
    **Expect:** a refusal in its own words that names the item and says it is archived. It is not a general failure, and the item stays archived.
26. Count the items in the Archive.
    **Expect:** at least this one. Nothing was deleted anywhere: every item you made is either on the board or in the Archive (AC-21).

## A change by hand and a shortcut at once (AC-20)

27. In the app, start dragging the card "Contact page copy" to Done, and with the other hand run the move shortcut on `WEB-10` with Lane `Backlog` at the same moment. Try it a few times; it is hard to be exact.
    **Expect:** the card ends in Done or in Backlog, whichever saved last, and its history shows the changes. No card is lost, no card is twice on the board, and the app does not show an error.
28. Open Window > Agent Changes.
    **Expect:** it still lists only changes to projects, lanes, labels and modules, as before. Item moves by a shortcut are in the item's own history, not here.

## Decision b: can a link run a saved shortcut without asking?

The plan leaves this open (decision b): an agent with a shell could run a saved shortcut. Test it with the **read-only** shortcut only. Make `Sample list` with "List Items in Progress", Project empty, and save it.

29. In Terminal run `shortcuts run "Sample list"`.
    **Expect:** it runs and prints the lines. Write down whether anything asked you first: `________`. (The plan says it runs a saved shortcut; this checks it.)
30. In Terminal run `open "shortcuts://run-shortcut?name=Sample%20list"`.
    Write down which of these happened, and do not guess:
    - It ran with no question: `________`
    - A box asked to allow it: `________`
    - Nothing ran or the Shortcuts app only opened: `________`
31. In Terminal run `open "shortcuts://run-shortcut?name=Sample%20archive"` **only if step 30 ran with no question**, to see whether a write shortcut runs the same way. If step 30 asked or did nothing, skip this step and write "skipped".
    **Expect:** if it runs, the item from step 12 is archived and the history says Shortcuts. Restore it in the app after.
32. Copy the three results into the decision record (b). A link that runs a saved shortcut with no question makes the shell gap wider than the plan says: a web page could do it. Tell Julian before wave 4 closes.

## Decision c: Siri's excluded-apps setting (record only)

33. Open System Settings, then Siri. Find the setting for apps Siri may not use (it is named "Excluded Apps" or close to it; the words differ between versions). **Look; do not change it.**
    Write down: is OpenBoard Sample listed? `________`. Is it on or off? `________`. The exact name of the setting as it shows: `________`.
34. Write down the Siri version or mode shown on that page (for example whether Siri AI is on): `________`.
    **Why:** the plan could not prove whether board text leaves the Mac through Siri. This only records what the setting shows. The plan has no phrases, so Siri does not offer these actions by voice; it may still run a saved shortcut by its name.

## The sample board is changed, the real one is not

35. Run `shasum -a 256 dist/sample-data/Library.json`.
    **Expect:** a value that differs from step 6. The sample was changed, as it should be. That is the only file that changed.
36. In Finder, select your real board's `Library.json` and press `⌘I`.
    **Expect:** **Modified** is exactly what you wrote in step 2. If it is later, stop everything, and do not run the real-board section. Tell the lead.
37. Delete the four shortcuts you made (add, move, archive, list). Quit OpenBoard Sample.
    To start over: `./build.sh --sample` writes the sample file again only in the folder that holds its own marker file.

## Result of the sample part

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| 2026-12-24 | Julian | Pass | Seen: Add Item, "by Shortcuts" in history, Move Item, the unknown-lane message, Archive Item and the second archive. Julian said all tests pass and skipped the rest (restore, at-once change, link runs, Siri setting, real board date). |

---

## AC-22: the real board (Julian's choice)

**This part is optional and is your decision, Julian.** Do it only after every step above passed, and the lead has built the real app with actions (task T11, which needs your yes). Nothing above needs it. If you do not want actions touching the real board, stop here: the sample part is the proof.

The real app is "OpenBoard", not "OpenBoard Sample". This is the only place in this script where the real board is used.

38. Quit OpenBoard Sample. The first change of the day copies the board to `Backups` before it saves; step 42 makes that copy if there is none yet.
39. In Finder, write down the real `Library.json` **Modified**: `________`.
40. Choose one project of your own that you name here: `________`.
41. In Spotlight, type `List Items in Progress`. **Read the app name: it must say "OpenBoard", not "OpenBoard Sample".** Run it for that project.
    **Expect:** the items in progress in that project, as the app shows them. Nothing changes.
42. Run `Add Item` once: that project, Title `Actions test, archive me`, no Lane.
    **Expect:** within about two seconds a card appears in the first lane. The history says **Shortcuts**.
43. Run `Archive Item` on that reference.
    **Expect:** the card leaves the board and is in the Archive. Nothing was deleted.
44. If you want the item gone for good, delete it yourself in the app's Archive. That delete is yours; an action cannot do it.
45. Finder **Modified** is now later than in step 39, because you chose to write to the real board. That is expected here and only here.

## Result of the real-board part

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| | | | |
