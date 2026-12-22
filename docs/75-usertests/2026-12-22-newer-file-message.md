# User test: the advice when the data file can't be opened

The screen "Can't Open Your Data" gives different advice for a file from a newer OpenBoard, for a damaged file and for a file it can't read. The script also checks the name an agent gets when it sends none. Sample data only.

## Start

Branch `fix/solid-w1-fixes`, or `fix/solid-wave-1` once it holds that branch. Build it in a checkout that no agent app runs the server from, because `./build.sh` replaces `dist/OpenBoard.app`. Quit your everyday OpenBoard first, so only the test copy is on screen.

In Terminal, from the root of that checkout:

```sh
./build.sh
data=$(mktemp -d)
cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
OPENBOARD_DATA="$data" dist/OpenBoard.app/Contents/MacOS/OpenBoard &
```

Run every command below in the same Terminal window.

## A file from a newer OpenBoard

1. Look at the app.
   **Expect:** the sample projects are in the sidebar.
2. Run `printf '{"format":"openboard","version":99}' > "$data/Library.json"; shasum "$data/Library.json"` and note the checksum.
   **Expect:** within a few seconds the app shows "Can't Open Your Data".
3. Read the text on the screen.
   **Expect:** it says the board was saved by a newer OpenBoard, the file hasn't been changed, and to quit this copy and open the newer one. Below that: "This file is from a newer OpenBoard (format 99)." The word "backup" appears nowhere.
4. Click "Show in Finder".
   **Expect:** Finder opens the temporary data folder.
5. Go back to OpenBoard and press ⌘Q.
   **Expect:** the app quits.
6. Run `shasum "$data/Library.json"`.
   **Expect:** the same checksum as step 2.

## A damaged file

7. Run `printf 'nonsense' > "$data/Library.json"; shasum "$data/Library.json"` and note the checksum.
   **Expect:** a checksum is printed.
8. Run `OPENBOARD_DATA="$data" dist/OpenBoard.app/Contents/MacOS/OpenBoard &`.
   **Expect:** the app opens on "Can't Open Your Data". It says the file hasn't been changed and to put back a copy from the Backups folder, then open OpenBoard again.
9. Press ⌘N.
   **Expect:** no new item sheet opens.
10. Run `shasum "$data/Library.json"`.
    **Expect:** the same checksum as step 7.
11. Run `cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"`.
    **Expect:** within a few seconds the sample projects are back.

## A file that can't be read

A running app doesn't notice a change of permissions, so quit it first.

12. Press ⌘Q in OpenBoard.
    **Expect:** the app quits.
13. Run `shasum "$data/Library.json"; chmod 000 "$data/Library.json"` and note the checksum.
    **Expect:** a checksum is printed.
14. Run `OPENBOARD_DATA="$data" dist/OpenBoard.app/Contents/MacOS/OpenBoard &`.
    **Expect:** the app opens on "Can't Open Your Data". It says "The file hasn't been changed." Below that: "OpenBoard can't read", the path to `Library.json`, and that you don't have permission to view it. The words "backup" and "newer" appear nowhere.
15. Run `chmod 644 "$data/Library.json"; shasum "$data/Library.json"`.
    **Expect:** the same checksum as step 13, and within a few seconds the sample projects are back.

## An agent that gives no name

16. Run `printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"claim_item","arguments":{"id":"OB-1"}}}' | OPENBOARD_DATA="$data" dist/OpenBoard.app/Contents/Helpers/openboard-mcp`. Keep `OPENBOARD_DATA` in the command: without it the server changes your real board.
    **Expect:** one line of JSON with `claimed_by` and `unnamed agent`.
17. In the project OpenBoard App, click the card OB-1 and, if the inspector is hidden, press ⌥⌘I.
    **Expect:** the inspector says "unnamed agent is working on this".
18. In the inspector choose "History".
    **Expect:** the newest entry ends with "by unnamed agent".

## Refusal: importing a newer file

19. Run `printf '{"format":"openboard","version":99}' > "$data/newer.json"; echo "$data"; shasum "$data/Library.json"` and note the folder and the checksum.
    **Expect:** both are printed.
20. In OpenBoard choose File > Import… (⇧⌘I).
    **Expect:** a file picker opens.
21. Press ⇧⌘G, paste the folder path and press Return.
    **Expect:** the picker shows the temporary folder.
22. Open `newer.json`.
    **Expect:** an alert "Something Went Wrong" with "This file is from a newer OpenBoard (format 99)." and no advice to quit or to use a backup.
23. Press Return.
    **Expect:** the alert closes and the sample projects are unchanged.
24. Run `shasum "$data/Library.json"`.
    **Expect:** the same checksum as step 19.
25. Press ⌘Q in OpenBoard.
    **Expect:** the app quits.
26. Run `rm -rf "$data"`.
    **Expect:** the temporary folder is gone.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| | | | |
