# A user's own project icons live outside the repository

2026-12-23 · Status: accepted — Julian chose a private folder

## Context

Julian wants their own artwork as project icons, in the project's color like the built-in ones. This repository is public, and history is never rewritten, so artwork committed here could not be taken back.

## Decision

The app reads SVG files from an `Icons` folder inside the data folder, so `OPENBOARD_DATA` moves it too. Only each picture's shape is used. A project keeps `custom:` and the file's name. That text is only compared with the names in the folder, never made into a path.

## Consequences

- New icons need no code change.
- The daily backups and exports don't include the icon files. Without its file, a project shows the plain folder.
- Renaming a file loses the choice for projects that used it.
- An older build shows no picture for such a project.
