# Project Settings and quitting keep what an agent saved

Saving Project Settings or an item writes only what you changed, so an agent's archive or rename stays. What you typed and had not submitted is saved when you quit.

## Start

1. Branch: `fix/solid-wave-3`.
2. Quit your everyday OpenBoard.
3. In a terminal, at the top of a worktree of that branch that no agent app runs the server from, build and start the app on sample data. Never build in the main checkout. Keep this terminal open: the later commands use its variable and its two functions.

```sh
./build.sh
data=$(mktemp -d)
cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
open_app() { OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard & }
agent() {
  printf '%s\n' \
    '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","clientInfo":{"name":"hand-test","version":"1"},"capabilities":{}}}' \
    "{\"jsonrpc\":\"2.0\",\"id\":2,\"method\":\"tools/call\",\"params\":{\"name\":\"$1\",\"arguments\":$2}}" \
    | OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/Helpers/openboard-mcp
}
open_app
```

Every `agent` command should answer with two lines of JSON, neither with `"isError":true`.

## Beating the autosave

The inspector saves by itself one second after typing stops. A step that says "within a second" proves the save on quit only if you were faster than that. So first put the text on the clipboard, click where it goes, then press `⌘V` and at once `⌘Q` (or click the red button). If you paused between the two, the step proves nothing: run it again with new text. The same holds for any step that types and then quits or closes.

## Steps

### An agent's archive stays

1. In the sidebar, right-click "Home Renovation" and choose "Project Settings…".
   **Expect:** the sheet shows its name and the key `HOME`.
2. In the terminal, run `agent delete_project '{"project":"HOME"}'`.
   **Expect:** the answer says archived, not deleted.
3. In the sheet, click the star icon, then click "Done".
   **Expect:** the project is not in the sidebar. No alert.
4. Run `grep -B12 -A12 '"key" : "HOME"' "$data/Library.json" | grep -E '"(archived|icon)"'`.
   **Expect:** `"archived" : true` and `"icon" : "star"`.

### Refusal: a project can't lose its name

5. Open Project Settings for "Learning Japanese", delete the whole name and press Return.
   **Expect:** the old name comes back. An alert shows now or after step 6.
6. Click "Done". If an alert shows, click "OK".
   **Expect:** one alert in all, and the project is still called "Learning Japanese".

### A name not yet submitted is saved on quit

7. Open Project Settings for "Learning Japanese" again. Add ` one` to the end of the name. Do not press Return. Press ⌘Q at once.
   **Expect:** the app quits. If ⌘Q does not quit, the test has **failed** (AC-10 and AC-21): record FAIL in the result. Do not click "Done" to get round it, because "Done" saves the name and hides the fault. To go on, run `kill %1` in the terminal (`jobs` shows the number if it is not 1), still run `open_app` in step 8 but skip its check, and read "Learning Japanese" for "Learning Japanese one" from step 9.
8. Run `open_app`.
   **Expect:** the project is called "Learning Japanese one".

### Notes and a title are saved on quit

9. Open "Learning Japanese one", click the card JP-3 and, if the inspector is hidden, press ⌥⌘I.
   **Expect:** the inspector shows the title and a "Notes" section.
10. Copy `typed before quit`, click "Add notes…" (or "Edit"), press ⌘V and at once ⌘Q.
    **Expect:** the app quits.
11. Run `open_app` and open JP-3 again.
    **Expect:** the notes contain `typed before quit`, once.
12. Copy ` two`, click at the end of the title, press ⌘V and at once ⌘Q. Run `open_app`.
    **Expect:** the title ends in ` two`.

### Closing the main window

13. Open JP-3. Copy ` three`, click at the end of the title, press ⌘V and at once close the window with its red button.
    **Expect:** the app quits.
14. Run `open_app`.
    **Expect:** the title ends in ` two three`.
15. Press ⌘, to open Settings and click the main window. Copy `with settings open`, open JP-3, click "Edit", start a new line, press ⌘V and at once close the main window. Then press ⌘Q.
    **Expect:** the app quits.
16. Run `open_app` and open JP-3.
    **Expect:** the notes contain `with settings open`, once.
17. Choose Window > Agent Changes and click the main window. Copy `with changes open`, open JP-3, click "Edit", start a new line, press ⌘V and at once close the main window. Then press ⌘Q.
    **Expect:** the app quits.
18. Run `open_app` and open JP-3.
    **Expect:** the notes contain `with changes open`, once.

### With nothing typed, an agent's change stays

19. Leave JP-3 open in the inspector and type nothing. Run `agent update_item '{"id":"JP-3","title":"Renamed by the agent","notes":"Written by the agent"}'`, then press ⌘Q in the app at once.
    **Expect:** the app quits.
20. Run `open_app` and open JP-3.
    **Expect:** the title is "Renamed by the agent" and the notes are "Written by the agent".
21. Close the main window with its red button while Settings (⌘,) is open. Run `agent update_item '{"id":"JP-3","title":"Renamed again"}'`, then press ⌘Q. Run `open_app`.
    **Expect:** the title is "Renamed again".

### Keyboard

22. Open JP-3, click in the title, add ` four`, press Return, then press ⌘Q. Run `open_app`.
    **Expect:** the title is "Renamed again four".

## Clean up

Quit the app, then run `rm -rf "${data:?}"`.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| | | | |
