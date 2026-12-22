# User test: ask before every permanent delete

2026-12-22 · Feature: every delete or remove in the app asks first (OBD-11, [wave 1 brief](../60-plans/2026-12-22-solid-wave-1-brief.md))

## Start

1. Open a terminal in a worktree of the branch under test (`fix/solid-wave-1` or `fix/solid-w1-f`), never the main checkout: the agent apps run their server from its `dist/`.
   **Expect:** `git branch --show-current` prints that branch.
2. Quit OpenBoard if it is running.
   **Expect:** no OpenBoard window is open.
3. Run `./build.sh`.
   **Expect:** it ends with `Built`.
4. Start the app on sample data ([conventions](../00-project/conventions.md)), never on the real board:

   ```sh
   data=$(mktemp -d)
   cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
   OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard
   ```

   **Expect:** the sample projects show.

The **Ask before deleting** setting is shared with your normal copy of OpenBoard.

## Set up

5. Open **Settings…** and note how **Ask before deleting** is set.
   **Expect:** you can put it back at the end.
6. Turn **Ask before deleting** on.
   **Expect:** the toggle is on.
7. Open the project **OpenBoard App**, select any item and show the inspector.
   **Expect:** the **Links** and **Images** sections show.
8. In **Add link**, type `https://example.com/one` and press Return.
   **Expect:** one link is added.
9. Under **Images**, choose **Choose…** and add a test picture with nothing private in it.
   **Expect:** one thumbnail.
10. Right-click another item and choose **Archive**.
    **Expect:** it leaves the board.
11. Right-click one more item and choose **Archive**.
    **Expect:** it leaves the board.
12. Right-click the project and choose **Project Settings…**. On **Lanes**, add a lane named `Test`.
    **Expect:** it is listed.
13. In the same way add a lane named `Test 2`.
    **Expect:** it is listed.
14. On **Labels**, add a label named `Test label`.
    **Expect:** it is listed.
15. On **Modules**, add a module named `Test module`.
    **Expect:** it is listed.
16. Choose **Done**.
    **Expect:** the sheet closes.

## Setting on: the seven places

### Archived item

17. Right-click the project, choose **Show Archived Items…**, and choose **Delete** (the trash icon) on one item.
    **Expect:** `Delete “<its title>”?` shows over the Archived Items sheet.
18. Choose **Cancel**.
    **Expect:** the item is still listed.
19. Choose the trash icon again, then **Delete**.
    **Expect:** the item leaves the list.

### Link

20. In the inspector, open the link's **Link options** menu and choose **Remove**.
    **Expect:** `Delete the link “<its name>”?` shows.
21. Choose **Cancel**.
    **Expect:** the link stays.
22. Choose **Remove** again, then **Delete**.
    **Expect:** the link is gone.

### Image

23. Right-click the thumbnail and choose **Remove**.
    **Expect:** `Delete the image “<its name>”?` shows.
24. Choose **Cancel**.
    **Expect:** the image stays.
25. Choose **Remove** again, then **Delete**.
    **Expect:** the image is gone.

### Lane in Project Settings

26. Open **Project Settings…**, **Lanes**, and choose **Delete** (the minus icon) on `Test`.
    **Expect:** `Delete the lane “Test”?` shows over the sheet.
27. Choose **Cancel**.
    **Expect:** the lane stays.
28. Choose the minus icon again, then **Delete**.
    **Expect:** the lane is gone.

### Label

29. On **Labels**, choose the minus icon on `Test label`.
    **Expect:** `Delete the label “Test label”?` shows over the sheet.
30. Choose **Cancel**.
    **Expect:** the label stays.
31. Choose the minus icon again, then **Delete**.
    **Expect:** the label is gone.

### Module

32. On **Modules**, choose the minus icon on `Test module`.
    **Expect:** `Delete the module “Test module”?` shows over the sheet.
33. Choose **Cancel**.
    **Expect:** the module stays.
34. Choose the minus icon again, then **Delete**.
    **Expect:** the module is gone.
35. Choose **Done**.
    **Expect:** the sheet closes.

### Lane on the board

36. On the board, open the `Test 2` lane's **Lane Options** menu and choose **Delete Lane**.
    **Expect:** `Delete the lane “Test 2”?` shows.
37. Choose **Cancel**.
    **Expect:** the lane stays.
38. Right-click the lane's header and choose **Delete Lane**.
    **Expect:** the same question shows.
39. Choose **Delete**.
    **Expect:** the lane is gone.
40. Press ⌘Z.
    **Expect:** the lane is back.

## Keyboard

Return must never delete.

41. Open **Show Archived Items…** and choose the trash icon on the remaining item.
    **Expect:** the question shows.
42. Press Return.
    **Expect:** the item is not deleted.
43. Choose the trash icon again and press Escape.
    **Expect:** the question closes and the item is still there.
44. In **Project Settings…**, on **Lanes**, choose a minus icon and press Return.
    **Expect:** nothing is deleted.
45. Add a label and a module, then choose the minus icon on each and press Return.
    **Expect:** nothing is deleted.
46. Add a link and an image as in steps 8 and 9, choose **Remove** on each and press Return.
    **Expect:** nothing is removed.
47. On the board, open the `Test 2` lane's **Lane Options** menu, choose **Delete Lane** and press Return.
    **Expect:** the lane is not deleted.

## Refusal: the last lane

48. Open the project **Personal Website** and delete its lanes until one is left.
    **Expect:** items move to a neighbouring lane each time.
49. Open that lane's **Lane Options** menu.
    **Expect:** **Delete Lane** is disabled.
50. Open **Project Settings…**, **Lanes**.
    **Expect:** the minus icon is disabled.

## Setting off

Return to **OpenBoard App** for these.

51. Turn **Ask before deleting** off in **Settings…**.
    **Expect:** the toggle is off.
52. In **Show Archived Items…**, choose the trash icon on an item (archive one first if none is left).
    **Expect:** it goes at once, with no question.
53. Choose **Remove** on a link.
    **Expect:** it goes at once.
54. Choose **Remove** on an image.
    **Expect:** it goes at once.
55. In **Project Settings…**, **Lanes**, choose a minus icon.
    **Expect:** the lane goes at once.
56. On **Labels**, choose a minus icon.
    **Expect:** the label goes at once.
57. On **Modules**, choose a minus icon.
    **Expect:** the module goes at once.
58. On the board, choose **Delete Lane** in a lane's **Lane Options** menu.
    **Expect:** the lane goes at once.

## Setting never set

A setting that was never set must count as on.

59. Press ⌘Q.
    **Expect:** the app quits.
60. In the same terminal, run `defaults delete local.openboard.native asksBeforeDeleting`.
    **Expect:** no output.
61. Run `OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard`.
    **Expect:** the sample projects show.
62. Open **Settings…**.
    **Expect:** **Ask before deleting** is on.
63. Close Settings. Open the **Project Settings…** of **OpenBoard App** and, on **Labels**, add a label named `Never set`.
    **Expect:** it is listed.
64. Choose the minus icon on `Never set`.
    **Expect:** `Delete the label “Never set”?` shows.
65. Choose **Cancel**, then **Done**.
    **Expect:** the sheet closes.
66. Put **Ask before deleting** back as noted in step 5.
    **Expect:** it is as you found it.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
|  |  |  |  |
