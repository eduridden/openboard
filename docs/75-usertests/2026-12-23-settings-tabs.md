# The Lanes, Labels and Modules tabs keep what an agent saved

These tabs write only what you changed, so an agent's change made meanwhile stays. A name you are still typing is saved when you click "Done" or quit. Text in a "New …" field is not added until you click "Add".

## Start

1. Branch: `main`, or `fix/obd-27-33` before the merge.
2. Quit your everyday OpenBoard.
3. Follow step 3 of [Project Settings and quitting](2026-12-23-settings-and-quit.md#start): build in a worktree (never the main checkout), start on sample data, and define `open_app` and `agent`.
4. Right-click "Home Renovation" in the sidebar, choose "Project Settings…", and on the Modules tab add a module called `Plumbing`. Click "Done". The project already has lanes and labels.

## Steps

Do steps 1 to 4 once on each of the three tabs: Lanes, Labels, Modules. On the Lanes tab, use the lane "Backlog" (steps 5 and 6 need the others unchanged).

1. **Done keeps a typed name.** Open Project Settings, click a name, add ` one`, do not press Return, click "Done". Open the sheet again.
   **Expect:** the name ends in ` one`.
2. **Quit keeps a typed name.** Add ` two` to the name, do not press Return, press ⌘Q at once. Run `open_app` and open the sheet.
   **Expect:** the app quit, and the name ends in ` one two`. If ⌘Q did not quit, record FAIL.
3. **Another tab keeps a typed name.** Add ` three`, do not press Return, click another tab, then come back.
   **Expect:** the name ends in ` three`.
4. **An empty name loses nothing else.** Delete a whole name and click "Done". If an alert shows, click "OK".
   **Expect:** the old name is back and the other names are unchanged.

### An agent's change stays

Changing a module or label as an agent is not possible with today's tools, so for those two the automated tests stand.

5. Open the Lanes tab. Click the name "Ordered", add ` items`, and do not press Return. In the terminal, run:

```sh
agent set_lanes '{"project":"HOME","lanes":[{"name":"Backlog","status":"backlog"},{"name":"To Do","status":"todo"},{"name":"Ordered","status":"todo"},{"name":"In Progress","status":"doing"},{"name":"Done","status":"done"}]}'
```

   Wait two seconds, then click "Done". Open the sheet again.
   **Expect:** the lane is called "Ordered items" and counts as "To Do".

### A removed lane is not re-made

6. On the Lanes tab, add a lane `Extra`. Click its name, add ` typed`, and do not press Return. In the terminal, run:

```sh
agent set_lanes '{"project":"HOME","lanes":[{"name":"Backlog","status":"backlog"},{"name":"To Do","status":"todo"},{"name":"Ordered items","status":"todo"},{"name":"In Progress","status":"doing"},{"name":"Done","status":"done"}]}'
```

   **Expect:** the row goes. After "Done" and opening the sheet again, neither `Extra` nor `Extra typed` is there. No crash and no alert.

### Delete while typing

7. On the Modules tab, add a module, type in its name, then click its delete button and confirm.
   **Expect:** it is deleted, stays deleted, and no alert shows.

## Clean up

Quit the app, then run `rm -rf "${data:?}"`.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| | | | |
