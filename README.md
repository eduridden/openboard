# OpenBoard, native

This is my own version of [OpenBoard](https://github.com/igorsyrbu/openboard), based on the work of its original author,
[igorsyrbu](https://github.com/igorsyrbu), and the OpenBoard contributors. The idea, the way boards work and the file format
are theirs. This version is written again from the start as a personal project board for macOS 27, in Swift and SwiftUI only.

## Why I rewrote it

- To optimize it for the current version of macOS. It removes support for older systems.
- To build in an MCP server that works with our Antigravity development environment, and with Claude.
- To give my local Claude and Antigravity skills a board to work with through that server. The skills are kept separately,
  not in this repository.
- To make it a tool for agentic development with human oversight, for my TASC projects.

## What it does

- **Human control.** Agents can add, edit, move and archive items, and archive projects. They can never delete either: a
  delete becomes an archive. Cards show which agent is working on them, and the history shows who changed what.
- **Several agents at once.** They share the board without overwriting each other's changes.
- **Richer items.** Items hold links, images, and notes in Markdown with checkboxes you can click.
- **Local data.** The board is kept in files on your Mac, with a copy for each of the last 14 days it was changed.

This is a personal project. It is shared as it is, without support.

## Build

You need macOS 27 and its Command Line Tools. Xcode isn't needed.

    ./build.sh --open

The app lands in `dist/`; drag it to Applications to keep it.

- `Sources/BoardKit`: the data and its rules, plain Swift. Every edit is a method on `Library`, a value, so undo
  puts the previous value back.
- `Sources/OpenBoard`: the app.
- `Sources/openboard-mcp`: the server AI agents use, on stdin and stdout.
- `Tests`: `swift test`.

Data is one file, `~/Library/Application Support/OpenBoard Native/Library.json`, in OpenBoard's export format, with
daily copies beside it in `Backups`. Import an OpenBoard export with File > Import. Set `OPENBOARD_DATA` to a folder to
run against other data.

Images are files in `Images`, beside the library, which only lists them. A removed image's file is deleted at a later start,
once no item and no daily copy has it. Exports hold the images themselves, so one file moves everything. The library file is
format 16, so that older copies of the app or server refuse it instead of dropping images or the record of agents' board
changes; exports stay format 14, with links as OpenBoard's `evidence` links.

Notes are Markdown, shown formatted until you edit them. `Markdown` in BoardKit reads the blocks and `MarkdownView` draws
them.

## AI agents

`dist/OpenBoard.app/Contents/Helpers/openboard-mcp` is an MCP server. Agents can read the board, create, edit, move,
claim, archive and restore items, add links and images, edit a link, rename an image, set a project's lanes, create,
archive and restore projects, and create labels and modules. They can't delete items, projects, links or images:
`delete_item` and `delete_project` archive, and so does `Library.acting(as:)`, which every agent's change goes through,
with any item or project a change would have lost. Archived projects are in the app's Settings. It works whether or not
the app is open; when it is, changes show within a second, cards carry the name of the agent working on them, and the
history says who made each change. An agent's change clears the app's undo list, because undo would take it back too.

The app and the servers save the same file. `Store.edit` holds a lock while it reads the newest version, changes it, and
writes it back, so nobody overwrites anybody.

- Claude Code: `claude mcp add --transport stdio --scope user openboard -- "$PWD/dist/OpenBoard.app/Contents/Helpers/openboard-mcp"`
- Claude desktop app: Settings > Developer > Edit Config, then quit and reopen Claude.
- Antigravity (app, IDE and CLI): `~/.gemini/config/mcp_config.json`.

The last two files take the same entry, with the full path:

    { "mcpServers": { "openboard": { "command": "/full/path/to/openboard-mcp" } } }

## Design

Liquid Glass is kept to controls and navigation (sidebar, toolbar, sheets, Quick Open), as Apple's Human
Interface Guidelines ask. Lanes are standard materials and cards are translucent fills, over the project's colors and the
blurred desktop. Reduce Transparency and Increase Contrast are honored.

`@ViewState` stands in for `@State`: in this SDK `@State` is a macro whose plugin ships only with Xcode.

## Credits and license

OpenBoard was created by [igorsyrbu](https://github.com/igorsyrbu) and the OpenBoard contributors. The original project is at
[igorsyrbu/openboard](https://github.com/igorsyrbu/openboard), and its history is kept in this repository.

The people behind OpenBoard: [OpenBoard contributors](https://github.com/igorsyrbu/openboard/graphs/contributors).

This version is under the same MIT license as the original. See [LICENSE](LICENSE).
