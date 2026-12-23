# Archived items, quoted names and blank names

2026-12-23 · OBD-21, OBD-35, [wave 4 brief](../60-plans/2026-12-23-solid-wave-4-brief.md). Checks, through the server, that an agent can't change an archived item, that names in a refusal are quoted, and that a name can't be padded with blanks.

## Start

In a terminal, at the top of a worktree of the build under test, never the main checkout:

```sh
swift build
data=$(mktemp -d)
cp Tests/BoardKitTests/Fixtures/sample-data.json "$data/Library.json"
echo iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg== | base64 -d > "$data/shot.png"
send() {  # send NAME TOOL ARGUMENTS: one new server process, as one new agent conversation
  printf '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"%s"}}}\n{"jsonrpc":"2.0","id":2,"method":"tools/call","params":{"name":"%s","arguments":%s}}\n' "$1" "$2" "$3" |
    OPENBOARD_DATA="${data:?}" .build/debug/openboard-mcp | tail -n 1
  echo
}
```

This needs no app and uses only the sample board. Keep the terminal open.

## Steps

### An archived item

1. Run `send 'tester' update_item '{"id":"OB-1","add_links":[{"url":"example.com"}]}'`, then `send 'tester' attach_image "{\"id\":\"OB-1\",\"path\":\"$data/shot.png\"}"`, then `send 'tester' archive_item '{"id":"OB-1"}'`.
   **Expect:** each goes through.
2. Run `ls "$data/Images" | wc -l` and note the number.
3. Run `send 'tester' edit_link '{"id":"OB-1","link":"example.com","title":"New"}'`.
   **Expect:** refused: `“OB-1” is archived. Bring it back with restore_item first.`
4. Run `send 'tester' rename_image '{"id":"OB-1","image":"1","name":"New"}'`.
   **Expect:** the same refusal.
5. Run `send 'tester' attach_image "{\"id\":\"OB-1\",\"path\":\"$data/shot.png\"}"`, then `ls "$data/Images" | wc -l`.
   **Expect:** the same refusal, and the number from step 2.

### Quoted names

6. Run `send 'tester' update_item '{"id":"OB-2","lane":"Nowhere"}'`.
   **Expect:** refused, with the project's name and each lane's name in `“ ”`, and `Nowhere` without them.

### Blank names

7. Run `send 'user\u2800\u2800\u2800x' claim_item '{"id":"OB-3"}'`.
   **Expect:** `claimed_by` is `user x`.
8. Run `send '\u2800\ufffc\ue000' claim_item '{"id":"OB-4"}'`.
   **Expect:** `unnamed agent`.
9. Run `send 'u\u2800ser' claim_item '{"id":"OB-5"}'`.
   **Expect:** `unnamed agent`.

## Clean up

Run `rm -rf "${data:?}"` and `unset -f send`.

## Result

| Date | Tester | Pass or fail | Notes |
|---|---|---|---|
| | | | |
