# User test: the advice when the data file can't be opened

The screen "Can't Open Your Data" gives different advice for a file from a newer OpenBoard and for a damaged file. Sample data only.

## Start

Branch `fix/solid-wave-1`. Build it in a checkout that no agent app runs the server from, because `./build.sh` replaces `dist/OpenBoard.app`. Quit your everyday OpenBoard first, so only the test copy is on screen.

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

## Refusal: importing a newer file

12. Run `printf '{"format":"openboard","version":99}' > "$data/newer.json"; echo "$data"; shasum "$data/Library.json"` and note the folder and the checksum.
    **Expect:** both are printed.
13. In OpenBoard choose File > Import… (⇧⌘I).
    **Expect:** a file picker opens.
14. Press ⇧⌘G, paste the folder path and press Return.
    **Expect:** the picker shows the temporary folder.
15. Open `newer.json`.
    **Expect:** an alert "Something Went Wrong" with "This file is from a newer OpenBoard (format 99)." and no advice to quit or to use a backup.
16. Press Return.
    **Expect:** the alert closes and the sample projects are unchanged.
17. Run `shasum "$data/Library.json"`.
    **Expect:** the same checksum as step 12.
18. Press ⌘Q in OpenBoard.
    **Expect:** the app quits.
19. Run `rm -rf "$data"`.
    **Expect:** the temporary folder is gone.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| | | | |
