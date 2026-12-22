# User test: ask before every permanent delete

2026-12-22 · Feature: every delete or remove in the app asks first (OBD-11, [wave 1 brief](../60-plans/2026-12-22-solid-wave-1-brief.md))

## Start

1. Check out the branch under test (`fix/solid-wave-1`, or the task branch `fix/solid-w1-f`).
2. Quit OpenBoard if it is running.
3. In the repository folder, run `./build.sh`.
4. Start the app on sample data ([conventions](../00-project/conventions.md)), never on the real board:

   ```sh
   data=$(mktemp -d)
   cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
   OPENBOARD_DATA="$data" dist/OpenBoard.app/Contents/MacOS/OpenBoard
   ```

The "Ask before deleting" setting is shared with your normal copy of OpenBoard. Note how it is set now, and put it back at the end.

## Set up

Do these in the project **OpenBoard App**.

1. Open any item's inspector and paste `https://example.com/one` in **Add link**, then press Return. Add `https://example.com/two` the same way.
   **Expect:** two links.
2. Under **Images**, use **Choose…** to add two test pictures with nothing private in them.
   **Expect:** two thumbnails.
3. Right-click two other items and choose **Archive**.
   **Expect:** both leave the board.
4. Open **Project Settings…** and add two lanes named `Test` and `Test 2`, two labels named `Test A` and `Test B`, and two modules named `Test A` and `Test B`. Choose **Done**.
   **Expect:** all six are listed on their tabs.
5. Open **Settings…** and turn **Ask before deleting** on.
   **Expect:** the toggle is on.

## Setting on

For each dialog, **Expect:** it names the thing, and has **Delete** and **Cancel** buttons.

| # | Where and what | Cancel | Then delete |
|---|---|---|---|
| 1 | Right-click the project, **Show Archived Items…**, the bin button on one item | **Expect:** the item stays in the list | Press the bin button again, choose **Delete**. **Expect:** it leaves the list |
| 2 | Inspector, a link's **Link options** menu, **Remove** | **Expect:** the link stays | Again, **Delete**. **Expect:** the link is gone |
| 3 | Inspector, right-click an image, **Remove** | **Expect:** the image stays | Again, **Delete**. **Expect:** the image is gone |
| 4 | **Project Settings…**, **Lanes** tab, the minus button on `Test` | **Expect:** the lane stays | Again, **Delete**. **Expect:** the lane is gone |
| 5 | **Project Settings…**, **Labels** tab, the minus button on `Test A` | **Expect:** the label stays | Again, **Delete**. **Expect:** the label is gone |
| 6 | **Project Settings…**, **Modules** tab, the minus button on `Test A` | **Expect:** the module stays | Again, **Delete**. **Expect:** the module is gone |
| 7 | On the board, the `Test 2` lane's **Lane Options** menu, **Delete Lane** | **Expect:** the lane stays | Again, **Delete**. **Expect:** the lane is gone |

8. Add one more lane named `Test 3`. Right-click its header and choose **Delete Lane**.
   **Expect:** the same dialog as in row 7. Choose **Delete**; the lane is gone.
9. Press ⌘Z after that delete.
   **Expect:** the lane is back.

## Keyboard and the sheets

1. In **Show Archived Items…**, press the bin button on the remaining item.
   **Expect:** the dialog shows over the Archived Items sheet, not behind it or after it closes.
2. Press Return.
   **Expect:** the item is not deleted.
3. Press the bin button again, then press Escape.
   **Expect:** the dialog closes and the item is still there.
4. In **Project Settings…**, on each of the **Lanes**, **Labels** and **Modules** tabs, press a minus button.
   **Expect:** the dialog shows over Project Settings.
5. Press Return in each.
   **Expect:** nothing is deleted.
6. Open the dialog for a link, then for an image, and press Return in each.
   **Expect:** nothing is removed.

## Refusal: the last lane

1. In the project **Personal Website**, delete lanes until one is left (**Delete** in each dialog).
   **Expect:** items move to a neighbouring lane each time.
2. Look at **Delete Lane** in that lane's **Lane Options** menu, and at its minus button in **Project Settings…**, **Lanes**.
   **Expect:** both are disabled, and no dialog can be opened.

## Setting off

1. Open **Settings…** and turn **Ask before deleting** off. Add new links, images, archived items, lanes, labels and modules as in Set up.
2. Repeat rows 1 to 7 and step 8, using each button or menu command once.
   **Expect (each):** no dialog; the thing goes at once.
3. Put **Ask before deleting** back to how you found it.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
|  |  |  |  |
