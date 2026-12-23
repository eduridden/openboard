# Typed notes survive a failed save

Checks that notes typed in the inspector are kept when they can't be saved, and are saved later.

## Start

1. Branch: `fix/solid-wave-1`.
2. Quit OpenBoard if it is running.
3. In a terminal, at the top of a worktree of that branch, build and start the app on sample data. Never build in the main checkout: that replaces the app the connected agents run. Keep this terminal open: the later commands use its two variables.

```sh
./build.sh
data=$(mktemp -d)
good=$(mktemp)
cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard &
```

Use only this sample board. Run these as your own user, not as root.

## Steps

### Set up

1. Click a card on the board. If the inspector is hidden, press ⌥⌘I.
   **Expect:** the inspector shows the card's title and a "Notes" section.
2. Click "Add notes…" (or "Edit"), type `first line`, then click "Done".
   **Expect:** the notes show `first line`. No alert.
3. In the terminal, run `chmod 555 "$data"`.
   **Expect:** no error. The app can now read the board and can't save it.

### A save fails

4. Add ` changed` to the end of the title, then wait two seconds.
   **Expect:** one "Something Went Wrong" alert.
5. Click "OK", wait five seconds, then click an empty part of the inspector.
   **Expect:** no second alert. The title still shows ` changed`.
6. Click "Edit", type a new line `second line`, then wait two seconds.
   **Expect:** one "Something Went Wrong" alert.
7. Click "OK", wait five seconds, then click "Done" if it still shows.
   **Expect:** no second alert. The notes show `first line` and `second line`.

### Another item and back

8. Click a different card.
   **Expect:** its own title and notes. No alert.
9. Click the first card again and wait two seconds.
   **Expect:** `second line` is still in the notes. One alert, because opening the item tries the save again. The title shows the old one: a title that could not be saved is not held.
10. Click "OK".
    **Expect:** no further alert.

### The file can't be opened

11. In the terminal, run `cp "$data/Library.json" "$good"` and then `printf 'nonsense' > "$data/Library.json"`.
    **Expect:** within a few seconds the window shows "Can't Open Your Data".
12. In the terminal, run `cp "$good" "$data/Library.json"`, then wait two seconds. If the inspector does not come back, click the first card and press ⌥⌘I.
    **Expect:** the board is back and `second line` is still in the notes. One alert, because the folder is still read-only.
13. Click "OK".
    **Expect:** no further alert.

### Access comes back

14. In the terminal, run `chmod 755 "$data"`, then wait five seconds.
    **Expect:** no alert. Nothing is saved yet: the app waits for a change or for the item to be opened again.
15. Click a different card, then the first card, and wait two seconds.
    **Expect:** no alert. The notes show `second line` exactly once.
16. Quit the app, then run the last command under Start again and open the first card.
    **Expect:** the notes show `first line` and `second line`, each once.

### Keyboard

17. In the terminal, run `chmod 555 "$data"`. Click "Edit", type a new line `third line`, and wait for the alert. Press Return to close it.
    **Expect:** one alert.
18. Press Esc to leave the editor. Press ⌘K, type part of another item's title and press Return. Press ⌘K again and go back to the first item.
    **Expect:** `third line` is still in the notes. One alert on coming back.
19. Press Return to close the alert. Run `chmod 755 "$data"`. Click "Edit" and type one more character.
    **Expect:** the notes save within two seconds, with no alert.

### A box ticked while unsaved

20. In the terminal, run `chmod 555 "$data"`.
    **Expect:** no error.
21. Click "Edit" if the notes are not open, type a new line `- [ ] tick me`, and wait two seconds.
    **Expect:** one "Something Went Wrong" alert.
22. Click "OK", then click "Done" if it still shows.
    **Expect:** no second alert. `tick me` shows with an empty box.
23. Click the box beside `tick me`.
    **Expect:** one alert, because a tick tries the save again.
24. Click "OK" and wait five seconds.
    **Expect:** no further alert. The box stays ticked.
25. In the terminal, run `chmod 755 "$data"`. Click a different card, then the first card, and wait two seconds.
    **Expect:** no alert. The box is still ticked.
26. Quit the app, run the last command under Start again and open the first card.
    **Expect:** `tick me` shows once, ticked.

### Refusal: an item can't lose its title

27. Delete the whole title, then click "Edit" in the Notes section.
    **Expect:** the old title comes back.

Text that has not been saved is held in memory only. Quitting tries once to save the title and notes in the open inspector. Text that still can't be saved, and drafts for other cards, are lost.

## Clean up

Quit the app, then run `chmod 755 "$data"` and `rm -rf "$data" "$good"`.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| | | | |
