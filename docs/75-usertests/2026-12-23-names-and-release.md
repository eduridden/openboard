# Agent names and releasing a claim

2026-12-23 · OBD-26, OBD-27, OBD-32, [wave 3 brief](../60-plans/2026-12-23-solid-wave-3-brief.md). Checks, through the server, that an agent can't pass for you and can't end another's claim by accident.

## Start

In a terminal, at the top of a worktree of the build under test, never the main checkout:

```sh
swift build
data=$(mktemp -d)
cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
send() {  # send NAME TOOL ARGUMENTS: one new server process, as one new agent conversation
  printf '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"%s"}}}\n{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"%s","arguments":%s}}\n' "$1" "$2" "$3" |
    OPENBOARD_DATA="${data:?}" .build/debug/openboard-mcp | tail -n 1
  echo
}
```

This needs no app and uses only the sample board. Keep the terminal open.

## Steps

### Names

1. Run `send 'user' claim_item '{"id":"OB-1"}'`.
   **Expect:** `claimed_by` is `unnamed agent`.
2. Run `send 'The.User' claim_item '{"id":"OB-2"}'`.
   **Expect:** `unnamed agent`.
3. Run `send 'уоu' claim_item '{"id":"OB-3"}'` (the first two letters are Cyrillic).
   **Expect:** `unnamed agent`.
4. Run `send 'superuser' claim_item '{"id":"OB-4"}'`.
   **Expect:** `claimed_by` is `superuser`.

### Releasing

5. Run `send 'antigravity' release_item '{"id":"OB-4","lane":"todo"}'`.
   **Expect:** refused: `superuser has claimed OB-4`, and it says to use force.
6. Run `send 'superuser' release_item '{"id":"OB-4"}'`.
   **Expect:** refused: `Another superuser conversation, or an earlier one, has claimed OB-4`.
7. Run `send 'superuser' get_item '{"id":"OB-4"}'`.
   **Expect:** still claimed by `superuser`, and not in To Do.
8. Run `send 'antigravity' release_item '{"id":"OB-4","force":true}'`, then `send 'antigravity' get_item '{"id":"OB-4","history":true}'`.
   **Expect:** no claim. The newest `agent` entry goes from `superuser` to nothing, by `antigravity`.

## Clean up

Run `rm -rf "${data:?}"` and `unset -f send`.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| | | | |
