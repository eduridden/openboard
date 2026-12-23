# User test: a missing board file

When `Library.json` is gone from a folder that had a board, OpenBoard says so and writes nothing. A new folder still starts an empty board and takes an import. Sample data only.

## Start

Branch `fix/solid-wave-3`. Build it in a checkout that no agent app runs the server from, because `./build.sh` replaces `dist/OpenBoard.app`. Quit your everyday OpenBoard first, so only the test copy is on screen.

In Terminal, from the root of that checkout:

```sh
./build.sh
data=$(mktemp -d); fresh=$(mktemp -d)
cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard &
```

Run every command below in the same Terminal window. Keep `OPENBOARD_DATA` in every command that starts the app or the server: without it they use your real board.

## The file goes while the app is open

1. Look at the app.
   **Expect:** the sample projects are in the sidebar.
2. Run `mkdir -p "$data/Backups" && cp "$data/Library.json" "$data/Backups/Library 2026-01-01.json"`, then `mv "$data/Library.json" "$data/moved.json"`.
   **Expect:** within a few seconds the app shows "Can't Open Your Data".
3. Read the text on the screen.
   **Expect:** it says OpenBoard can't find its board file, how to put a backup back and how to start afresh.
4. Click the OpenBoard window, press ⌘N, then run `ls "$data"`.
   **Expect:** no new item sheet opens, and there is no `Library.json`.

## An agent on the missing board

5. Run `printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"list_projects","arguments":{}}}' | OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/Helpers/openboard-mcp; ls "$data"`.
   **Expect:** an error that names the missing file and ends "Tell the user. Don't create, move or restore any file yourself." There is still no `Library.json`.

## Put the backup back

6. Run `cp "$data/Backups/Library 2026-01-01.json" "$data/Library.json"`.
   **Expect:** within a few seconds the sample projects are back.
7. Press ⌘Q, run `mv "$data/Library.json" "$data/moved.json"`, then start the app again with the last command of Start.
   **Expect:** the app opens on "Can't Open Your Data", as in step 3.

## Start afresh, then import with images

8. Press ⌘Q. Run `cp "$data/moved.json" "$data/Library.json"` and start the app again. Drag a picture onto any item, choose File > Export Everything… and save the file in `$data` as `export.json` (`echo "$data"` prints the folder).
   **Expect:** `export.json` is written with no message about missing images.
9. Press ⌘Q. Run `OPENBOARD_DATA="${fresh:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard &`.
   **Expect:** the app opens with no projects.
10. Press ⇧⌘I, then ⇧⌘G, paste the `$data` path, press Return and open `export.json`.
    **Expect:** the sample projects appear, and the item from step 8 shows its picture.

## A file that is not OpenBoard data

11. Run `printf '{"format":"openboard","version":16}' > "$data/broken.json"` and import it as in step 10.
    **Expect:** an alert that begins "That file couldn't be read as OpenBoard data." The board is unchanged.
12. Press ⌘Q. Run `rm -rf "${data:?}" "${fresh:?}"`.
    **Expect:** both temporary folders are gone.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| | | | |
