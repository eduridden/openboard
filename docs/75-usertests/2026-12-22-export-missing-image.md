# User test: an export says which images it left out

2026-12-22 · Feature: an export names the images it couldn't include (OBD-10, [wave 2 brief](../60-plans/2026-12-22-solid-wave-2-brief.md))

## Start

1. Open a terminal in a worktree of the branch under test (`fix/solid-wave-2` or `fix/solid-w2-b`), never the main checkout: the agent apps run their server from its `dist/`.
   **Expect:** `git branch --show-current` prints that branch.
2. Quit OpenBoard if it is running.
   **Expect:** no OpenBoard window is open.
3. Run `./build.sh`.
   **Expect:** it ends with `Built`.
4. Make sample data and two test pictures, then start the app on it ([conventions](../00-project/conventions.md)), never on the real board:

   ```sh
   data=$(mktemp -d)
   cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
   echo iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg== | base64 -d > "$data/site-shot.png"
   cp "$data/site-shot.png" "$data/web-shot.png"
   OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard &
   echo "$data"
   ```

   **Expect:** the sample projects show, and the folder's path is printed.

Run every command below in the same Terminal window. In each file picker and save panel, ⇧⌘G lets you paste that folder's path.

## Set up

5. In the project **OpenBoard App**, select the card OB-1 and show the inspector (⌥⌘I).
   **Expect:** the **Images** section shows "Drop images here".
6. Under **Images**, choose **Choose…** and open `site-shot.png` from the sample folder.
   **Expect:** one thumbnail.
7. Run `first=$(ls "$data/Images"); echo "$first"`.
   **Expect:** one file name ending in `.png`.
8. In the project **Personal Website**, select the card WEB-1 and attach `web-shot.png` the same way.
   **Expect:** one thumbnail.
9. Run `second=$(ls "$data/Images" | grep -v "$first"); echo "$second"`.
   **Expect:** one other file name ending in `.png`.

## A clean export

10. Choose File > **Export Everything…**, go to the sample folder, name the file `clean.json` and choose **Save**.
    **Expect:** no alert shows.
11. Run `ls "$data"/clean.json`.
    **Expect:** the file is listed.

## Export everything with a missing image

12. Run `rm "$data/Images/$first" "$data/Images/$second"`.
    **Expect:** no output.
13. Choose File > **Export Everything…** and save as `all.json` in the sample folder.
    **Expect:** an alert "Something Went Wrong" says "2 images are missing from the export:", lists `OB-1 site-shot.png` and `WEB-1 web-shot.png`, and ends "The file was saved without them."
14. Choose **OK**.
    **Expect:** the alert closes.
15. Run `ls "$data"/all.json`.
    **Expect:** the file is listed.

## Export one project

16. Select the project **OpenBoard App**, choose File > **Export Project…** and save as `project.json` in the sample folder.
    **Expect:** the alert says "1 image is missing from the export:", lists only `OB-1 site-shot.png`, and ends "The file was saved without it."
17. Choose **OK**, then run `ls "$data"/project.json`.
    **Expect:** the file is listed.
18. Right-click the project **Personal Website**, choose **Export…** and save as `web.json` in the sample folder.
    **Expect:** the alert lists only `WEB-1 web-shot.png`.
19. Choose **OK**.
    **Expect:** the alert closes.

## Keyboard

20. Press ⇧⌘E, keep the suggested name, go to the sample folder with ⇧⌘G and press Return until the file is saved.
    **Expect:** the same alert as step 13.
21. Press Return.
    **Expect:** the alert closes.

## Refusal: a file that import would not take

22. Run `printf 'not a picture' > "$data/Images/$first"`.
    **Expect:** no output.
23. Choose File > **Export Everything…** and save as `refused.json` in the sample folder.
    **Expect:** the alert still names both `OB-1 site-shot.png` and `WEB-1 web-shot.png`.
24. Choose **OK**, then run `grep -c "$(printf 'not a picture' | base64)" "$data/refused.json"`.
    **Expect:** `0`.

## Finish

25. Press ⌘Q in OpenBoard.
    **Expect:** the app quits.
26. Run `rm -rf "${data:?}"`.
    **Expect:** the temporary folder is gone.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
|  |  |  |  |
