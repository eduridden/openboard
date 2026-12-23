# iPhone and iPad app: what "the same as the Mac" means

2026-12-23 · Status: proposed · Part of the [iCloud sync and iPhone and iPad brief](2026-12-23-icloud-sync-ios-brief.md) (OBD-36)

## Goal

One list, taken from the Mac app's code, that says for each thing the Mac app does what the iPad and the iPhone do.

## Why

Julian (2026-12-23): "The ipad should work exactly as the desktop one does but optimised for touch." A phrase cannot be tested. A list can: [acceptance criteria](2026-12-23-icloud-sync-ios-criteria.md) AC-34 and AC-35 check each row by hand, on sample data.

## How to read it

- **Same:** the same screen, the same words, the same rule in BoardKit.
- **Touch:** the same result, reached by touch. No action may need a pointer hover, a right-click or a key.
- **Not here:** the thing has no subject on the device. The reason is given.
- The iPad column is for iPad Pro 13" at full width. In a narrow window the iPad uses the iPhone layout.
- The iPhone column assumes every feature, in one column (open question 4 of the brief).

Read from `Sources/OpenBoard/` on 2026-12-23. Nothing was run.

## The list

| No. | On the Mac (file) | iPad | iPhone |
|---|---|---|---|
| 1 | Sidebar: Home, Projects, Pinned, Modules; drag to reorder projects (`Sidebar.swift`) | Same; reorder by touch drag | A first screen with the same lists |
| 2 | Home: open work by project, "New Project", "Import…", "Quick Open" (`HomeView.swift`) | Same | Same, one column |
| 3 | Board: lanes side by side, cards, drag a card to any place, "New item" field in a lane (`BoardView.swift`, `ItemCard.swift`) | Same; a long press lifts a card | One lane at a time, swipe between lanes; drag within a lane; "Move To" for another lane |
| 4 | Lane options: Add Lane, Rename, Counts As, Move Left, Move Right, Delete Lane | Touch: the same menu from a button on the lane | Same as iPad |
| 5 | List: a table that sorts by column (`ItemTable.swift`) | Same | Rows, with a sort menu |
| 6 | Overview: counts and modules (`OverviewView.swift`) | Same | Same, stacked |
| 7 | Inspector: title, notes with Markdown, lane, type, priority, due date, module, labels, history, who claimed it, "Release" (`InspectorView.swift`) | Same, as a column at the side | A full screen for one item |
| 8 | Item menu: Open, Mark as Done, Move To, Priority, Type, Pin, Copy Reference, Archive, Delete… | Touch: long press opens the menu | Same as iPad |
| 9 | Choose several items (Command-click), then act on all | Touch: a Select mode | Same as iPad |
| 10 | New Item sheet with "Create More"; archived items with Restore and Delete (`ItemSheets.swift`) | Same | Same |
| 11 | New Project; Project Settings tabs General, Lanes, Labels, Modules; colours and icon (`ProjectSheets.swift`) | Same | Same |
| 12 | Archive Project, Delete Project…, Export… from the project menu; archived projects restored in Settings | Same | Same |
| 13 | Your own icons from the Icons folder, "Show Icons Folder" | Not here: the folder is not synced. A `custom:` icon shows the standard icon (open question 6) | Same as iPad |
| 14 | Filter by type, priority, label, module; the search field (`RootView.swift`) | Same | Same |
| 15 | Quick Open, Command-K (`Palette.swift`) | Same key with a keyboard; a toolbar button by touch | A toolbar button |
| 16 | Links: add, open, copy, rename, remove (`AttachmentViews.swift`) | Same | Same |
| 17 | Images: drop, paste, "Choose…", Quick Look, rename, copy, remove | Touch: add from Photos or Files, paste, or drop from another app; Quick Look | Add from Photos or Files, paste; Quick Look |
| 18 | "Show in Finder" for an image, the data folder and a failed load | Not here: there is no Finder. An image has "Share…" instead | Same as iPad |
| 19 | Import with the confirm dialog; Export Everything; Export Project (`AppModel.swift`, `ImportPreview.swift`) | Touch: the Files picker; export through the share sheet. The same dialog and the same rules | Same as iPad |
| 20 | Settings: Appearance, project colour strength, Show the backlog, Show done items from, Ask before deleting (`SettingsView.swift`) | Same, as a screen in the app. Kept on each device, not synced | Same as iPad |
| 21 | Agent Changes window with "Put back" (`BoardHistoryView.swift`) | Same, as a screen | Same, as a screen |
| 22 | Ask before every delete (`DeleteConfirmation.swift`) | Same | Same |
| 23 | "Can't Open Your Data", with advice | Same message. The advice about copying a backup file is rewritten for a device with no Finder (wave 4) | Same as iPad |
| 24 | Undo and redo; cleared when a change arrives from elsewhere | Same; a change that arrives by sync clears it too | Same |
| 25 | Menu bar commands and their keys (`OpenBoardApp.swift`) | The same keys with a keyboard, and the iPad menu bar | Not here: no menu bar. Every command is on screen |
| 26 | Typed notes kept when a save fails; saved on quit (`NotesDraft.swift`) | Same; saved when the app goes to the background | Same as iPad |
| 27 | A daily backup, 14 kept (`Store.swift`) | Same, on the device | Same |
| 28 | The MCP server and the three agent apps | Not here: agents work on the Mac only. Their claims, changes and names show on every device | Same as iPad |
| 29 | Actions in Spotlight and Shortcuts ([plan](2026-12-23-app-intents-actions.md)) | Not here: a non-goal of both plans | Same as iPad |
| 30 | (new) iCloud section in Settings: on or off, state, last sync, "Sync Now" | Same | Same |

## Done means

- Each row marked Same or Touch has a numbered step in a hand script, for the iPad and for the iPhone.
- Each row marked Not here is said in the user guide.
- A change to a Mac screen after this plan ships changes this list's row and the iPad screen in the same commit (a line for `conventions.md`, written by the lead).

## Open questions

They are in the brief: 4 (the iPhone's features) and 6 (your own icons).
