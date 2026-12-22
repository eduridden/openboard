# User test: the Agent Changes window

2026-12-22 · OBD-29, [wave 2 brief](../60-plans/2026-12-22-solid-wave-2-brief.md#builder-d-the-agent-changes-window). Window > Agent Changes lists what agents changed in projects, lanes, labels and modules, newest first, each with a **Put back** button. Sample data only.

## Start

Use the build under test, in a checkout that no agent app runs the server from, because `./build.sh` replaces `dist/OpenBoard.app`. Quit your everyday OpenBoard first, so only the test copy is on screen.

In Terminal, from the root of that checkout:

```sh
./build.sh
data=$(mktemp -d)
cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard &
agent() {
  { printf '%s\n' '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","clientInfo":{"name":"hand-test","version":"1"},"capabilities":{}}}'
    printf '{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"%s","arguments":%s}}\n' "$1" "$2"
  } | OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/Helpers/openboard-mcp
}
```

Run every command below in the same Terminal window. `agent` sends one tool call to the server, on the sample board only.

In OpenBoard's **Settings…**, write down **Ask before deleting**, then turn it on. Your everyday copy shares this setting.

## Opening the window

1. Look at what opened.
   **Expect:** the main window only, no Agent Changes window.
2. Choose Window > **Agent Changes**.
   **Expect:** a second window that says "No Agent Changes".

## Each kind of record

3. Run:

   ```sh
   agent create_label '{"project":"JP","name":"Kanji","color":"red"}'
   agent create_module '{"project":"JP","name":"Grammar","description":"Particles"}'
   agent set_lanes '{"project":"JP","lanes":[{"name":"Backlog","status":"backlog"},{"name":"To Do","status":"todo"},{"name":"In Progress","status":"doing"},{"name":"Check","status":"doing"},{"name":"Done","status":"done"}]}'
   agent create_project '{"name":"Garden","key":"GAR"}'
   agent archive_project '{"project":"HOME"}'
   ```

   **Expect:** no answer has `"isError":true`. Within a few seconds the window has five rows, from the top: Home Renovation archived, Garden created, the lane Check added, the module Grammar created, the label Kanji created. Each row shows the project, what changed, a date and time, "by hand-test" and **Put back**. Each also says "Put back would change 0 items and 0 claims".
4. In the Home Renovation row, choose **Put back**.
   **Expect:** no question. Home Renovation is back in the sidebar of the main window. The row is still listed, now without that line.
5. In the Garden row, choose **Put back**.
   **Expect:** no question. Garden leaves the sidebar. It is archived, not deleted.
6. In the Check row, choose **Put back**.
   **Expect:** a question that names the lane "Check". Nothing has changed yet.
7. Press Return.
   **Expect:** the question closes and the lane Check is still in Learning Japanese.
8. Choose **Put back** on the same row again, then **Delete**.
   **Expect:** the lane Check is gone. The other lanes and their cards are as before.
9. In the Grammar row, choose **Put back**, then **Delete**.
   **Expect:** the question names the module "Grammar", and the module is gone.
10. In the Kanji row, choose **Put back**, then **Delete**.
    **Expect:** the question names the label "Kanji", and the label is gone.
11. Click the main window and press ⌘Z. Open Learning Japanese, choose Project > **Project Settings…** and then **Labels**.
    **Expect:** the label Kanji is listed again. Close the sheet.

## Refusal

12. Run:

    ```sh
    agent set_lanes '{"project":"WEB","lanes":[{"name":"Backlog","status":"backlog"},{"name":"To Do","status":"todo"},{"name":"In Progress","status":"doing"},{"name":"Waiting","status":"doing"},{"name":"Done","status":"done"}]}'
    agent set_lanes '{"project":"WEB","lanes":[{"name":"Backlog","status":"backlog"},{"name":"Next","status":"todo"},{"name":"In Progress","status":"doing"},{"name":"Waiting","status":"doing"},{"name":"Done","status":"done"}]}'
    ```

    **Expect:** two new rows for Personal Website. Only the upper one has a "Put back would change" line.
13. Choose **Put back** on the older of the two (the lower one), then **Delete**.
    **Expect:** a question that names the lane "Waiting". After **Delete**, this window says once that the lanes have changed since. The board does not change.
14. Choose **OK**, then click the main window.
    **Expect:** no second message there.

## The keys that act on cards

15. In the main window open Learning Japanese, click one card, and note where it is. Then click the Agent Changes window.
    **Expect:** the card stays selected behind it.
16. Open the **Item** menu, then the **Project** menu.
    **Expect:** every entry is grey.
17. Press ⌘Return, then ⌘⌫, ⌘], ⌘[ and ⌃⌘A.
    **Expect:** the card has not moved, is not done, not archived and not deleted, and no question appears.
18. In **Settings…** turn **Ask before deleting** off, close Settings, click Agent Changes and press ⌘⌫.
    **Expect:** the card is still there. Turn the setting on again.
19. Run `agent create_label '{"project":"JP","name":"Verbs"}'`. Choose **Put back** on its row and, with the question open, press ⌘⌫ and ⌘], then choose **Cancel**.
    **Expect:** the card has not changed.
20. Click the main window.
    **Expect:** the Item menu is no longer grey and ⌘] moves the selected card. Press ⌘[ to move it back.

## Text from a file is shown as plain text

21. Run `agent create_project '{"name":"**Bold** [link](https://example.com)","key":"MD"}'`.
    **Expect:** a new top row that shows the asterisks, brackets and address as typed. Nothing in it is bold or can be clicked.
22. In the main window open that project, choose File > **Export Project…** and save it in the folder that `echo "$data"` prints, as `md.json`.
    **Expect:** the file is saved.
23. In the sidebar, right-click the project, choose **Delete Project…** and confirm.
    **Expect:** the project and its row are both gone.
24. Choose File > **Import…** and pick `md.json`.
    **Expect:** the project is back, and so is its row, as plain text.
25. Run `agent create_label '{"project":"JP","name":"**Strong** [site](https://example.com)"}'`.
    **Expect:** a new top row that shows the label's name as typed. Nothing in it is bold or can be clicked.
26. Choose **Put back** on that row.
    **Expect:** a question that names the label as typed, asterisks, brackets and address included. Nothing in it is bold or can be clicked.
27. Choose **Delete**.
    **Expect:** the question closes. Click the main window, open Learning Japanese, choose Project > **Project Settings…** and then **Labels**: that label is not listed. Close the sheet.

## Closing and reopening

28. Leave Agent Changes open, press ⌘Q, then run `OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard &`.
    **Expect:** the main window only.
29. Choose Window > **Agent Changes**, close the main window with its red button, and note what happens.
    **Expect:** either the app quits, or Agent Changes stays and Window > OpenBoard brings the main window back. **Put back** on a row still works or says why not.

## A board that cannot be read

30. Open the app again if it quit, and open Agent Changes. Run `cp "$data/Library.json" "$data/kept.json"; printf 'not a board' > "$data/Library.json"`.
    **Expect:** within a few seconds the window says "Can't Open Your Data" and has no buttons.
31. Run `cp "$data/kept.json" "$data/Library.json"`.
    **Expect:** the rows are back.
32. Put **Ask before deleting** back as you wrote it down, press ⌘Q, then run `rm -rf "${data:?}"`.
    **Expect:** the app quits and the temporary folder is gone.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| | | | |
