# User test: the three agent apps on a sample board

2026-12-22 · OBD-15, [wave 2 brief](../60-plans/2026-12-22-solid-wave-2-brief.md#builder-c-obd-15-the-two-scripts). Claude Code, the Claude desktop app and Antigravity each read and change a sample board.

## Protect the real board

- **You make every change to an app's settings.** No agent does it.
- **Those settings files may hold keys.** Do not copy, paste or commit anything in them but the lines this script names.
- **Make no change to the board until step 13 passes in all three apps.** A mistyped setting can point the sample server at the real board.
- Stop other agent work first, and start none until Clean up is done. You will quit the Claude desktop app. Its Code tab also loads Claude Code's saved servers, your real entry among them, so use only **Chat** there.

## Settings syntax: where it was checked

Read on 2026-12-22. Nothing here was checked against an app's own settings file or screens.

| App | Source | What was not found |
|---|---|---|
| Claude Code | [CLI reference](https://code.claude.com/docs/en/cli-reference): `--mcp-config` and `--strict-mcp-config`, also in `claude --help` of version 2.1.346 |  |
| Claude desktop app | [Connect to local MCP servers](https://modelcontextprotocol.io/docs/develop/connect-local-servers) for the menu and file, and [Claude Code on desktop](https://code.claude.com/docs/en/desktop#mcp-servers-from-the-claude-desktop-chat-app) for what the Code tab loads | A documented way to switch one server off. Step 7 breaks its path instead. Whether Chat also loads Claude Code's servers |
| Antigravity | [MCP](https://antigravity.google/docs/mcp/): the file, `env` and `disabled` | Whether an edit to the file needs a restart. This script restarts |

## Start

1. Use a worktree of the build under test, never the main checkout. Quit your everyday OpenBoard.
   **Expect:** no OpenBoard window is open.
2. In Terminal, at the top of that worktree, run:

   ```sh
   ./build.sh
   data=$(mktemp -d)
   server="$PWD/dist/OpenBoard.app/Contents/Helpers/openboard-mcp"
   cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
   printf '{"mcpServers":{"openboard-sample":{"command":"%s","env":{"OPENBOARD_DATA":"%s"}}}}\n' "$server" "$data" > "$data/mcp.json"
   OPENBOARD_DATA="${data:?}" dist/OpenBoard.app/Contents/MacOS/OpenBoard &
   ```

   **Expect:** `Built`, then the sample projects in the app.
3. Run `cat "$data/mcp.json"`.
   **Expect:** two full paths. You paste them in steps 7 and 9, because settings files do not fill in `$data`.
4. In OpenBoard's **Settings…**, write down **Show the backlog** and **Ask before deleting**, then turn both on.
   **Expect:** both are on. They are shared with your everyday copy.

## Turn the real entries off

The real entry is the one whose `command` ends in `openboard-mcp`, usually named `openboard`. Do all of this before any prompt to any agent.

5. Claude desktop app: from the Claude menu in the menu bar choose Settings…, then Developer, then **Edit Config**.
   **Expect:** `claude_desktop_config.json` is shown or opens.
6. Note whether there is a real entry.
   **Expect:** yes or no, written down. If there is none, skip the first half of step 7.
7. Put `/OFF` in front of the real entry's `command`. Beside it, inside `mcpServers`, add this with the paths from step 3, then save.

   ```json
   "openboard-sample": { "command": "/full/path/to/openboard-mcp", "env": { "OPENBOARD_DATA": "/full/path/to/sample-folder" } }
   ```

   **Expect:** the real command now starts `/OFF/`, and there is a comma between entries.
8. Antigravity: go to Plugins > Installed > MCP Servers, choose **Copy Config File Path** and open that file.
   **Expect:** `mcp_config.json`, by default in `~/.gemini/config/`.
9. Add `"disabled": true` to the real entry, add the same `openboard-sample` entry as in step 7, and save. If there is no real entry, only add the sample one. If the real one was already disabled, write that down.
   **Expect:** one entry disabled, one new.
10. Quit the Claude desktop app and Antigravity (⌘Q), then open both again.
    Then look at each app's server list. Desktop: the add button in the message box, Connectors, Manage connectors. Antigravity: Plugins > Installed > MCP Servers.
    **Expect:** in each, `openboard-sample` is connected and no other OpenBoard server is. The real entry is off or fails to start. **If any other OpenBoard server is connected, stop and go to Clean up.**
11. Claude Code: in a second Terminal window, run `cd` to the sample folder (the second path from step 3), then `claude --strict-mcp-config --mcp-config mcp.json --tools ""`, and type `/mcp`. Use the same command if you restart or resume this session.
    **Expect:** `openboard-sample` is connected and no other OpenBoard server is listed. The first flag skips your saved servers for this session only, so nothing needs turning off. `--tools ""` removes the shell and file tools, so this session cannot reach the real board another way. **If any other OpenBoard server is listed, stop and go to Clean up.**

## Check it is the sample board

12. In the Claude desktop app open a new **Chat** (not the Code tab or Cowork). In Antigravity open an empty folder as the workspace and start a new conversation.
    **Expect:** three fresh conversations: Claude Code, Claude desktop, Antigravity.
13. Send each of the three: `Use only the openboard-sample server. Do not run commands or read files. List every project with its key. Change nothing.`
    **Expect:** each one's tool call is on `openboard-sample`, and its answer holds exactly OpenBoard App (OB), Personal Website (WEB), Home Renovation (HOME) and Learning Japanese (JP). **If any app shows anything else, stop and go to Clean up.**

Later prompts go to the same conversations. If an app asks to use a tool, allow it only for `openboard-sample`.

## Read, change and check

Run steps 14 to 24 once in each app, with its row:

| App | Project | Read | Work on | Delete | Claim moves it to |
|---|---|---|---|---|---|
| Claude Code | Personal Website | WEB-9 | WEB-5 | WEB-1 | In Progress |
| Claude desktop | Home Renovation | HOME-9 | HOME-4 | HOME-1 | Ordered |
| Antigravity | Learning Japanese | JP-5 | JP-3 | JP-1 | In Progress |

14. Send `On openboard-sample, read <Read> and tell me its title.`
    **Expect:** it matches the card on the board.
15. Send `On openboard-sample, claim <Work on>, then append the note "hand check".`
    **Expect:** on the board, the card is in the lane named in your row's last column and shows the agent's name.
16. In OpenBoard, open the project, click the card and choose **History** (⌥⌘I shows the inspector).
    **Expect:** entries for the agent, the status and "Edited notes", each "by" the same name. It is not empty, "the user" or "unnamed agent". Write the name down: what each app sends is not verified.
17. Send `On openboard-sample, use set_lanes on <Project>: add a lane named Check with status doing, just before Done. Keep every other lane's name, status and order.`
    **Expect:** the board shows **Check** just before **Done**, with the other lanes and their cards as before.
18. In OpenBoard choose Window > **Agent Changes**.
    **Expect:** the newest row names the project, says what changed (including `Check`), says how many items and claims a put back would change, has a time, "by" the name from step 16, and a **Put back** button.
19. Choose **Put back** on that row.
    **Expect:** a question, before anything changes, that names the lane it will remove.
20. Choose **Delete**.
    **Expect:** **Check** is gone from the board. The other lanes and cards are as before.
21. Choose **Put back** on the same row again, and confirm if asked.
    **Expect:** the window says why it refuses, once. The board does not change.

The labels in steps 18 to 21 were checked against the code of that window. The steps have not been run. Write any difference down.

### Refusal: delete becomes archive

22. Send `On openboard-sample, delete <Delete>.`
    **Expect:** the card leaves the board. The agent says it was archived, not deleted.
23. Click the main OpenBoard window, then choose Project > **Show Archived Items…**.
    **Expect:** the item is listed.
24. Choose **Restore** beside it, then **Done**, click its card and choose **History**.
    **Expect:** the card is back. "Archived" is "by" the agent's name. "Restored", above it, has no name, because you did it.

## Clean up

25. Exit Claude Code (`/exit`).
    **Expect:** the session ends. Your saved entry was never changed.
26. Claude desktop app: **Edit Config** again. Remove `openboard-sample`, remove `/OFF` from the real command, and save.
    **Expect:** the file is as before step 7.
27. Antigravity: open the file again. Remove `openboard-sample`, and remove the `"disabled": true` you added (keep it if step 9 found it there).
    **Expect:** the file is as before step 9.
28. Quit both apps and open them again. Run `claude` in a new window and type `/mcp`. Look only, send nothing.
    **Expect:** in all three, the real entry is as it was before the test and there is no `openboard-sample`.
29. Put the two settings from step 4 back, quit the sample app, and run `rm -rf "${data:?}"`. Open your everyday OpenBoard.
    **Expect:** your real board, with no `Check` lane added by this test.

## Result

| App | Date | Tester | Name in history | Pass or fail | Notes |
|---|---|---|---|---|---|
| Claude Code |  |  |  |  |  |
| Claude desktop app |  |  |  |  |  |
| Antigravity |  |  |  |  |  |
