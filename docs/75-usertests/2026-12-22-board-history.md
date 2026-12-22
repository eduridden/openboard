# User test: agents' changes are recorded

An agent's change to a project, its lanes, labels or modules is now kept in the library, and an item shows in its History tab what a change of lanes did to it. The library is format 16. Sample data only.

This script does not cover the Agent Changes window, which has its own.

## Start

Branch `fix/solid-wave-2`. Build it in a checkout that no agent app runs the server from, because `./build.sh` replaces `dist/OpenBoard.app`. Quit your everyday OpenBoard first, so only the test copy is on screen.

In Terminal, from the root of that checkout:

```sh
./build.sh
data=$(mktemp -d)
cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
```

Run every command below in the same Terminal window. Keep `OPENBOARD_DATA` in each command that has it: without it the server changes your real board.

## An older file is upgraded on its first save

1. Run `grep '"version"' "$data/Library.json"; shasum "$data/Library.json"` and note the number and the checksum.
   **Expect:** a version lower than 16, and a checksum.
2. Run `OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard &`.
   **Expect:** the app opens with the sample projects in the sidebar.
3. Run `shasum "$data/Library.json"; ls "$data/Backups"`.
   **Expect:** the same checksum as step 1, and no file named `Before format 16.json` (there may be no Backups folder yet).

## An agent changes the lanes

4. Run the following, which claims an item and then makes the lane In Progress count as Done:

   ```sh
   printf '%s\n' \
     '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","clientInfo":{"name":"hand-test","version":"1"},"capabilities":{}}}' \
     '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"claim_item","arguments":{"id":"JP-3"}}}' \
     '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"set_lanes","arguments":{"project":"JP","lanes":[{"name":"Backlog","status":"backlog"},{"name":"To Do","status":"todo"},{"name":"In Progress","status":"done"},{"name":"Done","status":"done"}]}}}' \
     | OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/Helpers/openboard-mcp
   ```

   **Expect:** three lines of JSON, none with `"isError":true`.
5. Run `grep '"version"' "$data/Library.json"; ls "$data/Backups"`.
   **Expect:** version 16, and `Before format 16.json` beside today's `Library` copy.
6. Run `grep -c '"kind" : "lanes"' "$data/Library.json"; grep '"actor" : "hand-test"' "$data/Library.json"`.
   **Expect:** `1`, then lines naming `hand-test`.
7. In OpenBoard, open the project Learning Japanese.
   **Expect:** the lane In Progress is still there, and JP-3 is in it.
8. Click the card JP-3 and, if the inspector is hidden, press ⌥⌘I.
   **Expect:** no line says an agent is working on it.
9. In the inspector choose "History".
   **Expect:** "Changed status from In Progress to Done" and "Cleared agent (was hand-test)", both "by hand-test".
10. Click another card, then click JP-3 again and choose "History".
    **Expect:** the same entries, with none repeated.

## Refusal: a file with a higher number

11. Run `cp "$data/Library.json" "$data/kept.json"; printf '{"format":"openboard","version":17,"projects":[],"tasks":[]}' > "$data/Library.json"; shasum "$data/Library.json"` and note the checksum.
    **Expect:** within a few seconds the app shows "Can't Open Your Data", saying the board was saved by a newer OpenBoard. The word "backup" appears nowhere.
12. Run the command of step 4 again, then `shasum "$data/Library.json"`.
    **Expect:** the second and third answers say "This file is from a newer OpenBoard (format 17)." and the checksum is the one from step 11.
13. Run `cp "$data/kept.json" "$data/Library.json"`.
    **Expect:** within a few seconds the sample projects are back.
14. Press ⌘Q in OpenBoard, then run `rm -rf "$data"`.
    **Expect:** the app quits and the temporary folder is gone.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| | | | |
