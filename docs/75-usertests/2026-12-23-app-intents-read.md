# User test: OpenBoard actions in Spotlight and Shortcuts, read-only

2026-12-23 · OBD-42, [plan](../60-plans/2026-12-23-app-intents-actions.md), AC-5, AC-6, AC-8, AC-19 and rules S1 and S9. This is the hand script for waves 2 and 3: the build, the sample app, and the one read-only action, "List items in progress". **Use the Sample app only.** The write actions come later, in their own script.

Facts the proofs found ([proofs note](../10-research/2026-12-23-app-intents-proofs.md)):

- After each build, **open the app once** before Spotlight or Shortcuts offer its action.
- In the current Shortcuts app, `⌘N` does nothing. To start a new shortcut, run `open "shortcuts://create-shortcut"` in Terminal.

## Before you start

1. Quit OpenBoard Sample if it is open. Your everyday OpenBoard may stay open; leave it alone.
2. In Finder, select your real board's `Library.json` and press `⌘I`. Write down **Modified**: `________`. Do not open the file.
3. Use a checkout of the build under test. `./build.sh` replaces files in `dist/`, so use one that no agent app runs the server from.

## Build the sample (AC-8)

4. In Terminal, from the root of that checkout, run `./build.sh --sample`.
   **Expect:** the tests run first and pass. The last lines say `Built` and then the path of `dist/OpenBoard Sample.app`. No line says "Built without actions".
5. Run `ls "dist/OpenBoard Sample.app/Contents"`.
   **Expect:** no `Helpers` folder.
6. Run `plutil -extract CFBundleIdentifier raw "dist/OpenBoard Sample.app/Contents/Info.plist"`.
   **Expect:** `local.openboard.native.sample`. It is not the real app's id.
7. Run `plutil -extract LSEnvironment.OPENBOARD_DATA raw "dist/OpenBoard Sample.app/Contents/Info.plist"`.
   **Expect:** a path that ends in `dist/sample-data`.
8. Run `ls -a dist/sample-data`.
   **Expect:** `Library.json` and `.openboard-sample-data`.
9. Run `git diff --stat Resources/Info.plist`.
   **Expect:** nothing printed.
10. Run `./build.sh --sample --no-actions`.
    **Expect:** it stops at once and says `--sample needs actions`. No app changes.

## The build has actions (AC-5)

11. Run `ls "dist/OpenBoard Sample.app/Contents/Resources/Metadata.appintents"`.
    **Expect:** `extract.actionsdata` and `version.json`.
12. Run `codesign --verify --deep --strict "dist/OpenBoard Sample.app"; echo $?`.
    **Expect:** `0`. Then run `codesign -dv "dist/OpenBoard Sample.app" 2>&1 | grep -c Signature=adhoc`.
    **Expect:** `0`, so the sample is signed with your certificate. The signature of the helper in the real app is not checked here.
13. Build once more and keep the words it prints. Run `log=$(mktemp); ./build.sh --sample > "$log" 2>&1; echo $?`.
    **Expect:** `0`.
14. Run `grep -c "Apple Development" "$log"`.
    **Expect:** `0`.
15. Run `grep -E '(^|[^A-Za-z0-9])[A-Z0-9]{10}([^A-Za-z0-9]|$)' "$log"`.
    **Expect:** nothing printed. If a line prints, check that it is not a team ID. Then run `rm -f "$log"`.

## The sample fails closed (S1)

16. Run `ls "dist/OpenBoard Sample.app/Contents/MacOS"` and note the file name.
17. Run that file straight from Terminal, so macOS does not give it its data folder: `env -u OPENBOARD_DATA "dist/OpenBoard Sample.app/Contents/MacOS/<name>"`.
    **Expect:** a box titled "OpenBoard Sample cannot start" that says the sample app has no data folder of its own. Click OK. The app quits. No board window opens.

## The plain build has no actions (AC-6)

Skip this part if the only checkout you have is one that agents run the server from: it replaces `dist/OpenBoard.app`. It does not touch the board.

18. Run `./build.sh`, then `./build.sh --no-actions`.
    **Expect:** the tests pass. The plain build ends with `Built without actions: not asked for, use --actions.` The second ends with `Built without actions: turned off with --no-actions.`
19. Run `ls "dist/OpenBoard.app/Contents/Resources/Metadata.appintents"`.
    **Expect:** `No such file or directory`.
20. Open `dist/OpenBoard.app`, quit it, and search Spotlight for `List Items in Progress`.
    **Expect:** no action named "OpenBoard" is offered, only the "OpenBoard Sample" one.
    Then run `codesign -dv dist/OpenBoard.app 2>&1 | grep -i signature`.
    **Expect:** `Signature=adhoc`.

## Open the app once, then check the name (S9)

21. Run `shasum -a 256 dist/sample-data/Library.json` and write the value down: `________`.
22. Run `open "dist/OpenBoard Sample.app"`.
    **Expect:** the app's menu says "OpenBoard Sample" and it shows the sample projects (OpenBoard App, Personal Website, Home Renovation, Learning Japanese). If you see your own projects, quit it and stop here.
23. Quit it. Wait about a minute.

## Spotlight, app not open (AC-19)

24. Press `⌘Space` and type `List items in progress`.
    **Expect:** the action is offered. **Read the app name under it. It must say "OpenBoard Sample".** If it says "OpenBoard", do not run it.
25. Run it.
    **Expect:** an answer that lists these ten items, in board order, one line each, with the project: Smooth drop animation on the board, Labels with colors and filtering, Migration to schema 3: keys, numbers, labels, Settings window with four tabs, Write the About page, Contact page copy, Dishwasher, delivery window Nov 24 to 26, Cabinet handles (24), Remove the old kitchen tiles, JLPT N4 mock test. Nothing from the archived Old Blog project. No item is shown as claimed by anyone.
26. Check that the sample app is not shown in a window you did not ask for. If a window opened, write that down.

## Shortcuts, app not open (AC-19)

27. In Terminal run `open "shortcuts://create-shortcut"`.
28. Search the action list for `List items in progress`.
    **Expect:** it is listed. **Read the app name under it. It must say "OpenBoard Sample".** Add it.
29. Run the shortcut.
    **Expect:** the same ten items as step 25.
30. If the action has a project box, put in `Web` and run again.
    **Expect:** only the two Web items: Write the About page, Contact page copy. Then put in a name that is not a project, for example `Nope`, and run.
    **Expect:** a refusal that names the real projects. Nothing changes.
31. Check the list of actions for OpenBoard Sample.
    **Expect:** only the read-only list action. No add, move, archive or delete.

## The board is untouched

32. Run `shasum -a 256 dist/sample-data/Library.json` again.
    **Expect:** the same value as step 21. A list changes nothing.
33. In Finder, select your real board's `Library.json` and press `⌘I`.
    **Expect:** **Modified** is the same as in step 2.
34. Delete the shortcut you made, and quit OpenBoard Sample.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| 2026-12-24 | Julian | Pass for the steps run | Ran: sample build (4), sample projects shown (22), list in Spotlight (24, 25), fail closed (17), list in Shortcuts with Project "Personal Website" (27 to 30). Not run: the other steps. The real board's date was not noted first, so step 33 could not be checked. |
