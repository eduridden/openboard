# OpenBoard overview

Start here. What is known about OpenBoard, what Julian still has to set, and where to read next.

## What we know

- **What it is:** a personal project board for macOS, written in Swift and SwiftUI, with a local MCP server so that AI agents can read and update the same board.
- **Where it came from:** a rewrite of [igorsyrbu/openboard](https://github.com/igorsyrbu/openboard) (MIT). It shares no code with the original. It keeps the original's file format and uses its sample data in tests.
- **Who uses it:** one person, on one Mac, and the AI agents that person connects to it.
- **Where it runs:** on the Mac only. There is no server, no cloud project and no production URL. The board is kept in files on the Mac.
- **Where the code lives:** a public GitHub repository, a fork of the original, on branch `main`.
- **Status:** in daily use. App version 1.3, MCP server version 1.3.0.

## To be set by Julian

- The north star — a hook blocks code edits until [north-star.md](north-star.md) exists.
- Whether the two cybersecurity docs are needed in full for a personal tool with one user — they stay as part-filled skeletons until then.

## Who looks after it

- Owner and decision-maker: Julian.

## Read next

- [north-star.md](north-star.md) — the goal, priorities, measures and never-lines
- [documentation.md](documentation.md) — how this project is documented
- [conventions.md](conventions.md) — the working rules, and the build and test commands
- [The repository README](../../README.md) — what the app does, how it is laid out and how agents connect
