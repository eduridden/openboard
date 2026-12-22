# User test: hand checks in the app

2026-12-22 · OBD-15, [wave 2 brief](../60-plans/2026-12-22-solid-wave-2-brief.md#builder-c-obd-15-the-two-scripts). Dragging cards, dropping and pasting images, Quick Look, and the notes editor when the app loses focus. Sample data only. The agent apps have [their own script](2026-12-22-hand-checks-agent-apps.md).

## Start

Use a worktree of the build under test, never the main checkout: the agent apps run their server from its `dist/`. Quit your everyday OpenBoard first. In Terminal, at the top of that worktree:

```sh
./build.sh
data=$(mktemp -d)
files=$(mktemp -d)
cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
sips -s format png Resources/AppIcon.icns --out "$files/one.png"
sips -s format jpeg "$files/one.png" --out "$files/two.jpg"
sips -r 180 "$files/one.png" --out "$files/three.png"
printf 'not a picture' > "$files/fake.png"
printf 'just text' > "$files/notes.txt"
note() { printf '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"update_item","arguments":{"id":"OB-10","append_notes":"%s"}}}\n' "$1" | OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/Helpers/openboard-mcp; }
OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard &
```

Run every command below in the same Terminal window. `note` adds a paragraph to the notes of OB-10, as an agent would, on the sample board only.

The app's settings are shared with your everyday copy.

## Set up

1. Open **Settings…** and write down **Show the backlog**, **Show done items from** and **Ask before deleting**.
   **Expect:** you can put them back at the end.
2. Turn **Show the backlog** on, set **Show done items from** to **The last 30 days**, and close Settings.
   **Expect:** the sample projects are in the sidebar.
3. Open **OpenBoard App** and show the board (⌘1).
   **Expect:** **To Do** holds OB-7 to OB-11 in that order, **In Progress** OB-12 and OB-13, **Review** OB-14 and OB-15. **Done** says "Drop items here".

## Dragging cards

4. Drag OB-11 above OB-7.
   **Expect:** **To Do** reads OB-11, 7, 8, 9, 10.
5. Press ⌘Z.
   **Expect:** OB-11 is at the bottom again.
6. Press ⇧⌘Z, then ⌘Q, then run the last line under Start again.
   **Expect:** **To Do** still reads OB-11, 7, 8, 9, 10.
7. Drag OB-7 to **In Progress**, between OB-12 and OB-13.
   **Expect:** it stays where you dropped it.
8. Click OB-7 and choose **History** in the inspector.
   **Expect:** "Changed status from To Do to In Progress", with no name after the time.
9. Drag OB-12 to the **Done** lane.
   **Expect:** it shows in **Done**.
10. Click OB-12 and choose **Details**.
    **Expect:** a **Completed** date shows.
11. Drag OB-12 back to **In Progress**.
    **Expect:** it moves, and **Completed** is gone from the inspector.
12. Click OB-14, then hold ⌘ and click OB-15.
    **Expect:** those two cards, and no other, show as selected.
13. Drag one of the two into **In Progress**.
    **Expect:** both move. This is to be proven: if only one moves, fail this step and write down which.
14. Press ⌘Z.
    **Expect:** **Review** holds OB-14 and OB-15 again.

### Keyboard

15. Click OB-8, then press ⌘].
    **Expect:** it is at the top of **In Progress**.
16. Press ⌘[.
    **Expect:** it is at the top of **To Do**.
17. Press ⌘↩.
    **Expect:** it is in **Done**.

## Images

18. Click OB-9. Run `open "$files"` and put the Finder window beside OpenBoard.
    **Expect:** the inspector's **Images** section says "Drop images here".
19. Drag `one.png` from Finder onto the **Images** section.
    **Expect:** the section is tinted while you hover, then shows one thumbnail. Hovering it shows `one.png`. The card shows the picture.
20. Select `two.jpg` and `three.png` together and drag them on.
    **Expect:** three thumbnails.
21. Run `open -a Preview "$files/one.png"`, choose View > Thumbnails, and drag the thumbnail from Preview's sidebar onto the **Images** section.
    **Expect:** four thumbnails. Write down the new one's name.
22. In Preview press ⌘A, then ⌘C.
    **Expect:** the picture is on the clipboard.
23. In the **Images** section, click **Paste**.
    **Expect:** five thumbnails. Write down the new one's name. It may be "Image".

### Refusal: not an image

24. Drag `notes.txt` onto the **Images** section.
    **Expect:** no tint, nothing added, no alert.
25. Drag `fake.png` onto the **Images** section.
    **Expect:** an alert "Something Went Wrong": "fake.png isn't an image OpenBoard can keep. Use PNG, JPEG, GIF, WebP, HEIC or TIFF."
26. Press Return.
    **Expect:** still five thumbnails.

## Quick Look

27. Click the first thumbnail.
    **Expect:** Quick Look opens on that picture.
28. Press →, then → again.
    **Expect:** the next picture each time. The third is upside down.
29. Press ←.
    **Expect:** the one before.
30. Press Esc.
    **Expect:** Quick Look closes. The inspector still shows OB-9.
31. Right-click a thumbnail and choose **Quick Look**, then press Esc.
    **Expect:** it opens on that picture and closes.

## Notes when the app loses focus

Notes are saved a second after typing stops. Type the quoted words exactly.

32. Click OB-10, click **Add notes…** and type `first line`.
    **Expect:** the editor holds `first line`.
33. Press ⌘Tab to Terminal and type `note 'agent line one'`, **without** pressing Return.
    **Expect:** the command waits at the prompt.
34. Press ⌘Tab to OpenBoard and click **Edit** if it shows. Click at the end of the notes, press Return, type `typed then left`, then press ⌘Tab and Return at once, within a second.
    **Expect:** Terminal answers with one line of JSON.
35. Wait three seconds, then press ⌘Tab back to OpenBoard.
    **Expect:** the notes hold `first line`, `typed then left` and `agent line one`, each once, in that order. If the editor closed, the formatted notes show them.
36. Press ⌘Tab to Terminal and run `(sleep 8; note 'agent line two' >/dev/null) &`.
    **Expect:** a job number is printed.
37. Go back to OpenBoard, click **Edit** if it shows, click at the end of the notes, press Return and type `busy` over and over, never pausing for a second, for about 15 seconds. Then, without pausing, press ⌘Tab to Terminal.
    **Expect:** no alert. Write down where the cursor went when the agent's line arrived.
38. Wait three seconds, then press ⌘Tab back to OpenBoard.
    **Expect:** the notes hold the three lines from step 35, `agent line two` and every `busy` you typed. Nothing is repeated or cut.
39. Press ⌘Q, then run the last line under Start again and open OB-10.
    **Expect:** the same text.

## Clean up

40. Put the three settings back as written down in step 1.
    **Expect:** they are as you found them.
41. Press ⌘Q, close Preview, and run `rm -rf "${data:?}" "${files:?}"`.
    **Expect:** both temporary folders are gone.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
|  |  |  |  |
