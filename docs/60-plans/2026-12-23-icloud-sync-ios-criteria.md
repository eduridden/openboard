# iCloud sync, and an iPhone and iPad app: acceptance criteria

2026-12-23 · Status: proposed · Part of the [scope brief](2026-12-23-icloud-sync-ios-brief.md) (OBD-36)

## Goal

Each line below is something a test, a command or a hand step can show. The brief's waves name the lines each task must meet.

## Why

The brief passed 250 lines, so its criteria live here ([documentation.md](../00-project/documentation.md), rule 4).

## How to read it

`swift test` on sample data unless marked. **(hand)** = Julian, on the sample apps, never the real board. "Pretend iCloud" is a stand-in written for the tests: no network.

## Proofs (wave 0), written up in `docs/10-research/2026-12-23-icloud-sync-proofs.md`

- **AC-1 (hand)** A throwaway Mac app and iPhone app use `CKSyncEngine`, development environment, a throwaway zone, dummy records. A change on each shows on the other. The note gives the time taken, whether a push arrived, and the entitlements used.
- **AC-2 (hand)** An encrypted field and a 5 MB dummy asset arrive whole. After a relaunch the saved engine state sends nothing twice.
- **AC-3 (hand)** An app made by `swift build`, with Xcode's profile and entitlements, opens and syncs. Its entitlements hold no App Sandbox, and it reads the same data folder as `openboard-mcp`. The same app without the iCloud entitlement: the note says what happens when CloudKit is touched, and names the check that avoids it.
- **AC-4 (hand)** A project whose IDs are only in an ignored file builds for both Simulators and a device. After Julian opens and builds it in Xcode, and after a new source file is put in one of its folders, `git status` shows no tracked change.
- **AC-5** The note answers each of these, or says "not proven": must the Mac bundle id change; can the Mac and iOS apps share one App ID; do saved shortcuts and the Spotlight listing survive a new bundle id; which environment a development build uses; does deleting a zone remove its records; do two engines on different zones each get only their own records; what Apple's pages say an ended profile does to an app that carries the entitlement; the profile's end date. It holds no ID and no home path.

## Foundations (wave 1)

- **AC-6** `Package.swift` lists iOS 27 and still has no outside dependency. `swift test` passes on the Mac, and the BoardKit tests pass on the iPhone 18 Pro Simulator.
- **AC-7** Format 17: every history entry has an id, unique and the same after load and save. The file holds a save count that goes up by one with each save through `Store.edit`, whoever saves. A format-16 file loads, gets ids, and "Before format 17.json" is kept. A format-18 file is refused and untouched. An export is still format 14.
- **AC-8** Each removal of an item, project, lane, label or module leaves one tombstone; put back removes it. After `Library.acting(as:)` no tombstone names an item or a project. Every existing test that agents cannot delete passes unedited.
- **AC-9** A guard test fails if: a file outside `Sources/BoardSync` imports CloudKit; any source uses another network API; `BoardSync` names the public or shared database or `CKShare`; `openboard-mcp` or `BoardKit` depends on `BoardSync`; `Package.swift` has a `.package(`.
- **AC-10** `node scripts/check-apple-ids.mjs` fails on a tracked file with a team ID, an `iCloud.` container name, a device ID or a profile, and passes on the repository. `Config/Local.xcconfig` is ignored.
- **AC-11** On both Simulators the app opens the sample board and lists its projects and items, and makes no CloudKit call. The project already holds every target and scheme the later waves need (the app, the sample app, the Simulator tests, the Mac signing target).

## Sync rules (wave 2), with a pretend iCloud and three pretend devices

- **AC-12** After any seeded mix of edits and syncs, all three boards are equal and every change to a different field is kept. A stop between any two steps, then a restart, gives the same result.
- **AC-13** The same field changed on two devices: the later save to arrive wins everywhere, also with one device's clock a day wrong.
- **AC-14** Each history entry is on every device once, with its name unchanged. No agent's entry reads as the user's.
- **AC-15** An item or project deleted on one device stays deleted after an offline device that edited it syncs, and after a device fetches everything again.
- **AC-16** Two items made offline with one number both survive with different numbers, every device agrees which kept it, and the other's history has one entry by "iCloud sync". An agent that gives that name is recorded as `unnamed agent`.
- **AC-17** A board file with a lower save count than the one last synced (a backup put back), or an item, project, lane, label or module missing with no tombstone, sends nothing. Sync pauses, and its state says why.
- **AC-18** Things that belong to another go with it, with no pause: an import that replaces items and their history, and a project delete with its lanes, labels, modules, items and records, each end equal on all three devices.
- **AC-19** An agent's change made while the app was closed is sent on the next open. An agent's delete request arrives on the other devices as an archive. The test that every tool goes through `Library.acting(as:)` passes unedited.
- **AC-20** A record with a bad link scheme, an image id that is not a UUID, wrong or oversized image bytes, an extreme time or an unknown status is dropped or clamped as import does, and never crashes. A record in a newer format stops sync and changes nothing.
- **AC-21** First sync with a board on both sides: nothing is deleted, a differing id asks first, and "Before first sync" exists before any write. A failed backup stops it.
- **AC-22** A device with an empty folder: image files are written only inside the locked edit that writes the board. If that edit fails, `Images` holds no file from it, and the next start opens an empty board, not the missing-file refusal.
- **AC-23** A guard test fails if sync code writes `Library.json` except through `Store.edit`. The lock is free during every call to the pretend iCloud. A sync write and an agent's write at once lose nothing.
- **AC-24** The place rule: a sample bundle id gets only the sample place (decision 6) and never the real folder; a real one never the sample place; anything else gets no sync. Records, deletes and messages about any other zone are ignored: never applied, never deleted.

## CloudKit and the build (waves 3 and 4)

- **AC-25** The sample board turned into records and back is equal. No title, note, name, address or history text is in a plain field.
- **AC-26** With sync off, no CloudKit object is made. An app without the entitlement says so and never touches CloudKit.
- **AC-27** The engine asks for, and sends to, its own zone only. A test reads the options it gives CloudKit.
- **AC-28 (hand)** `./build.sh --sample --sync` makes a signed sample app that holds the profile. `--no-sync`, or no profile, makes today's app and one line. The tests run first; a failed step leaves the app in `dist/` as it was. The build output holds no certificate name and no team ID.
- **AC-29 (hand)** Sample apps on the Mac, iPad and iPhone: an added item, a moved card, edited notes and an image each show on the other two. The real `Library.json` "Modified" date is unchanged (Julian).
- **AC-30 (hand)** In aeroplane mode: edits on two devices, a delete against an edit, and a number clash. After reconnecting they end as the rules say.
- **AC-31** Sign-out stops sync and keeps the board. Another account sends and fetches nothing until sync is turned on again.
- **AC-32** A zone that is deleted, purged or reset removes nothing on the device.
- **AC-33** Settings shows on or off, the last sync, what is waiting, and the last error in plain words with no ID. "Sync Now" works.

## The apps (waves 2 to 4)

- **AC-34 (hand)** Each Same or Touch row of the [parity list](2026-12-23-icloud-sync-ios-parity.md) passes on the iPad Pro 13".
- **AC-35 (hand)** Each row passes on the iPhone 18 Pro.
- **AC-36** Simulator tests on both devices, sample board, sync off: make an item, move it, edit notes, archive and restore, delete with the question, filter, add a lane.
- **AC-37** No action needs a hover, a right-click or a key. A test checks the main controls are at least 44 points each way. Glass is on controls and navigation only.
- **AC-38** On iOS, notes that fail to save are kept, and notes are saved when the app goes to the background.
- **AC-39** With sync off the Mac app behaves as before: existing tests pass with only the format number changed.

## The real board (wave 5), and all

- **AC-40 (hand)** Julian copies the real board's folder, turns sync on in the real Mac app, and sees the same projects and item counts on both devices. No agent reads the real board.
- **AC-41** On the final commit: `swift test`, `./build.sh`, `scripts/build-ios.sh`, the link check, the secret scan and the ID check pass.
- **AC-42** Docs change in the same commits (the brief's test plan lists them).

## Done means

Every line above passes, or Julian has accepted a written, dated exception for it.
