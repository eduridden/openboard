# User test: an import asks before it changes the board

2026-12-23 · OBD-5, OBD-28, [wave 4 brief](../60-plans/2026-12-23-solid-wave-4-brief.md), AC-1 to AC-7. Sample data only.

## Start

Use the build under test, in a checkout that is not the main one and that no agent app runs the server from, because `./build.sh` replaces `dist/OpenBoard.app`. Quit your everyday OpenBoard first.

In Terminal, from the root of that checkout:

```sh
./build.sh
data=$(mktemp -d)
cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard &
```

## Over a board that has the items

| # | Do this | You should see | Pass |
|---|---|---|---|
| 1 | File > **Export** the whole board to the Desktop. Then change the notes of one item, A. | The export is written and the notes are saved. | ☐ |
| 2 | File > **Import** and choose that export. | **Import and Replace?** with counts, item A first and marked "newer on your board", at most 10 items and "and N more". | ☐ |
| 3 | Press Return. | The dialog closes (Cancel is the default). A still has your new notes. | ☐ |
| 4 | Import it again and press Escape. | The dialog closes and nothing changes. | ☐ |
| 5 | Open A, click in its notes, type a few words and at once choose File > Import, the same file, then **Import**. If the dialog comes back saying the board changed, press **Import** again. | A shows the notes of the export. Wait five seconds: they stay, and no typed words come back. | ☐ |
| 6 | Choose Edit > **Undo** once. | A has your notes from before the import. | ☐ |

## Typing for another item is kept

| # | Do this | You should see | Pass |
|---|---|---|---|
| 7 | Export one project only, as P. Open an item of another project, B, and type in its notes without leaving the field. Import P and press **Import**. Open B again. | B still has what you typed. | ☐ |

## A new, empty folder

| # | Do this | You should see | Pass |
|---|---|---|---|
| 8 | Quit. Start with `OPENBOARD_DATA="$(mktemp -d)" dist/OpenBoard.app/Contents/MacOS/OpenBoard &`. Import the export. | No question: it is imported at once. | ☐ |
| 9 | Quit. In a copy of the export, repeat one item in `tasks`. Start on another empty folder, keeping its path, and import the copy. | **Import This File?** says it leaves out 1 item and names it. | ☐ |
| 10 | Press **Cancel**, quit, look in the folder, then open the app on it again. | The folder holds no `Library.json`, `Backups`, `Images` or `Library.lock`. The app opens an empty board, with no message about a missing file. | ☐ |
