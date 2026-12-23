# iCloud sync, and an iPhone and iPad app: scope brief

2026-12-23 · Status: accepted 2026-12-23 (Julian: "Approve my picks") · Tier: **High** · OBD-36

Julian's answers: decisions 1 to 5 as recommended, and decision 6 (b), a second container for samples, which Julian makes. The other open questions take their defaults.

Read first: [north star](../00-project/north-star.md), [sync study](../10-research/2026-12-23-icloud-sync.md), [signing proof](../10-research/2026-12-23-icloud-signing-proof.md), [decision: iCloud sync and iOS](../50-decisions/2026-12-23-icloud-sync-and-ios.md). Parts of this brief: the [acceptance criteria](2026-12-23-icloud-sync-ios-criteria.md) (AC-1 to AC-42) and the [parity list](2026-12-23-icloud-sync-ios-parity.md). Another plan in progress shares files with this one: [App Intents](2026-12-23-app-intents-actions.md).

## Goal

Julian's one board is the same on his Mac, his iPad Pro 13" and his iPhone 18 Pro, through his own private iCloud. The iPad does what the Mac app does, by touch. The iPhone does the same in one column.

## Why

Julian asked for it (2026-12-23): "the app we are building is for my setup. This means we are building for iphone 18 Pro and ipad pro 13". Our app will support both. The ipad should work exactly as the desktop one does but optimised for touch". The north star allows it since the same day. It must not weaken priorities 1 to 3: no data lost, every change seen and reversible, a true record of who did what.

## Non-goals

- No sharing with another iCloud account, no public or shared database, no other cloud, no server of ours.
- No network call by `openboard-mcp`. No agents and no MCP server on the iPhone or iPad.
- No TestFlight, no App Store, no Developer ID or Distribution signing. Apple Development signing only (App Intents rule S4).
- No deploy of the CloudKit schema to production in this plan (decision 3).
- No sync while the Mac app is closed. Agents' changes go up when it next opens.
- No other device sizes checked, no Apple Watch, Vision or web app, no widgets, no Siri, no App Intents on iOS.
- No size limit or cap invented. Tombstones and history have none until Julian sets the numbers.
- Settings and your own icons folder are not synced.
- No push, no pull request, no install on a Mac or device without Julian's yes.

## Decisions needed (Julian)

| No. | Question | Options | Recommended, and what happens if not answered | Blocks |
|---|---|---|---|---|
| 1 | Where the touch screens live | (a) New files in `Sources/OpenBoardMobile`, on the same BoardKit rules. (b) Move the Mac screens into one library that all three devices use | (a), also the default. The Mac app is in daily use, has no screen tests, and App Intents is editing it now. (b) gives "the same" by construction but moves about 20 files of the Mac app. Kept as a proposal for later | Wave 2 |
| 2 | Team ID, bundle ids and the container name | (a) Only in a file Git ignores. (b) Commit the bundle id and container name | (a), also the default. The repository is public (never-line 8). The real apps reuse the App ID of the signing proof. The Mac app's bundle id then changes from `local.openboard.native`: its five settings go back to their defaults once, and saved shortcuts and the Spotlight listing from App Intents may need redoing (to be proven, AC-5) | Wave 1 |
| 3 | Which CloudKit environment holds the real board | (a) Development, for now. (b) Production | (a), also the default. A production schema can never shrink. Each device keeps the whole board, so a reset of the development data loses nothing: the devices send it again. Moving to production is a later decision of its own | Wave 5 |
| 4 | What wins when two devices change the same thing | See "Rules for a clash" below | As written there. It gives "the last save wins" a meaning across devices with no clock | Wave 2 |
| 5 | Board text in CloudKit's encrypted fields | (a) All of it. (b) None | (a), also the default. It cannot be changed later. If you reset iCloud Keychain, Apple drops the cloud copy and the devices send it again | Wave 3 |
| 6 | Where sample data goes in iCloud for hand checks | (a) A zone named `Sample` in the one container, kept apart by code. (b) A second container for samples, kept apart by Apple's entitlement | (b) is safer: a sample app then cannot reach the real board's container at all. But a container is permanent and only you can make one. If not answered: (a), with AC-24 and AC-27, and no real board in iCloud until you have chosen | Wave 3 |

## Approach

### Proven, and not

- **Proven:** a script-signed Mac app and an Xcode-built iPhone app share one record in the container ([signing proof](../10-research/2026-12-23-icloud-signing-proof.md)). BoardKit compiles for the iOS Simulator unchanged, once `Package.swift` lists iOS (a copy outside the repository, 2026-12-23; its tests were not run there).
- **Read from the Xcode 27.3 SDK on this Mac:** `CKSyncEngine` reports an account sign-in, sign-out and switch, and a zone that was deleted, purged or reset with its encryption. Its fetch covers every zone unless told otherwise.
- **To be proven in wave 0:** everything in AC-1 to AC-5. The CloudKit account was not inspected: no tool here can, and no agent signs in to it.

### The parts

| Part | Where | Rule |
|---|---|---|
| Sync rules: what changed, how two copies merge, how a change is applied | `Sources/BoardKit/Sync/`, plain Swift | No network. Tested by `swift test` with a pretend iCloud |
| CloudKit | `Sources/BoardSync/`, a new target | The only place that may `import CloudKit`. Private database only. `openboard-mcp` cannot link it |
| Mac app | `Sources/OpenBoard/` | Starts sync, shows its state in Settings. Nothing else changes |
| iPhone and iPad app | `Sources/OpenBoardMobile/`, built by `OpenBoard.xcodeproj` | One app for both. The layout follows the window's width |
| IDs | `Config/Local.xcconfig`, ignored by Git | The project, the entitlements and the built `Info.plist` read the team, bundle ids and container name from it. Source code holds none |

The project is made once, in wave 1, with every target and scheme, and its groups follow their folders. A later task adds files to a folder and never edits the project (AC-4, AC-11).

### How sync works

1. Sync is **off** until Julian turns it on in Settings, on each device. Off means no CloudKit object is made.
2. Sync is one more writer, like an agent's server. It reads the board file, compares it with a copy of what it last synced (`Sync/Base.json` in the data folder), and sends the differences. So agents' changes made while the app was closed go up too.
3. What arrives is written through `Store.edit` (never-line 3): the lock, the daily backup and the format check all apply. The app shows it within a second, as it shows an agent's save. No network call runs while the lock is held.
4. What arrives is **not** run through `Library.acting(as:)`. That call puts back anything missing, and the user's delete on another device must stay deleted. Sync is the user's own data moving, not an agent.
5. One record each for a project, lane, label, module, item (with its links and image names), pin, history entry, board-history record, tombstone and kept JSON. One asset for each image file.
6. Records from iCloud are checked like an import file: link schemes, image ids and bytes, times, numbers, then `repair()`. A record in a newer format stops sync on that device and changes nothing.
7. Image files are fetched to a temporary place, then moved into `Images` inside the locked edit that writes the board, and removed if it fails, as `Store.importing` does. `Store` takes images with no board file for a lost board, so a new device must never be left that way (AC-22).
8. Each engine fetches and sends its own zone only, and ignores anything about another (AC-24, AC-27).

### Changes to the data file (format 17)

- An item-history entry gets an id. Today it has none, and typing rewrites the last entry, so two devices could not tell entries apart.
- A **save count**, raised by `Store.edit` at each save. A file with a lower count than the one last synced went backwards: a backup was put back.
- A **tombstone** (id, kind, time) for each removed item, project, lane, label or module. Put back removes it. `Library.acting(as:)` removes those for the items and projects it puts back, so an agent's delete is an archive on every device.
- Things that belong to another have no tombstone: history entries, pins, board-history records and kept JSON go with their item or project, or are replaced with it (an import replaces an item's history).
- An older app or server refuses format 17, as with 16. The install needs the app and the three agent apps quit and reopened (Julian).

### Rules for a clash (decision 4)

- **Same thing, different fields:** both changes are kept.
- **Same field:** the save that reaches iCloud last wins, on every device. No clock is read.
- **Delete:** the user's delete is final. Only a tombstone or CloudKit's own delete message removes a thing. A thing missing with no tombstone, or a file that went backwards, is never sent: sync pauses and says why.
- **Two items with one number** (both devices made `WEB-12` offline): the one created first keeps it, then the smaller id. The other gets the next number, and its history says so under the name "iCloud sync", which no agent may take.
- **History:** each entry arrives once, with the name it was made under. Sync never records a change as the user's or as an agent's.
- **First sync** when both sides hold a board: a copy "Before first sync" is kept first, then everything is added together. Where one id differs on both sides, the app asks, and the default writes nothing.
- **Sign-out, another account, a lost zone:** the board on the device is never removed. With another account, nothing is sent or fetched until Julian turns sync on again.

### A route for hand checks that never touches the real board

Sync can only be checked on real devices with Julian's real iCloud. So:

- **Sample apps.** `./build.sh --sample --sync` and the project's Sample scheme make apps with the sample bundle id. They use the sample place of decision 6; the real apps use the real one. A pure function in BoardKit decides, and fails closed: a sample app can never open the real data folder or the real place, and a real app never the sample one. It builds on App Intents rule S1.
- **The real apps get sync last** (wave 5), after the sample checks pass and with Julian's yes. Until then a plain `./build.sh` makes the app without the iCloud entitlement, and that app says "iCloud sync is not in this build" and never touches CloudKit.
- The Simulator is never signed in to iCloud. Agents use it for screens only, with sample data.

### Build and signing

- `build.sh` gets `--sync` and `--no-sync`. It fills the entitlement and profile hooks that App Intents task T3 adds, with the profile and entitlements Xcode made. It prints no ID. With no profile it builds as today and says so in one line.
- The Mac app stays outside the App Sandbox, so it and `openboard-mcp` keep one data folder (AC-3).
- The iPhone and iPad app is built by Xcode. `scripts/build-ios.sh` runs `swift test` and the Simulator tests first and builds nothing if one fails (measure 10). Julian installs on his devices.
- The development profile lasts a year. What an ended profile does to the Mac app is in AC-5. A runbook covers renewal, and `--no-sync` always makes an app that opens.

Decision records needed: conflict rules; format 17, the save count and tombstones; where IDs live and the bundle ids; the environment; encrypted fields; the sample place; the screens' home.

## Data and security impact

- **Data:** the whole board (titles, notes, links, images, agent names, history) leaves the Mac for the first time. It goes only to CloudKit's private database of the signed-in account. No secrets are on the board by rule; text is still private.
- **Network boundary:** the first network code in the product. Held to one target and checked by a guard test (AC-9). The MCP server stays offline.
- **Identity:** no sign-in of ours. The iCloud account on the device is the identity. A changed account stops sync.
- **Roles and tenants:** one user, no tenants. Agents stay on the Mac and still cannot delete. A user's delete now reaches every device.
- **Uploads:** image files go up as assets and come down as untrusted bytes, checked as an import checks them.
- **Deletion:** tombstones only. A daily backup is kept on each device. "Before first sync" is kept for good.
- **Signing:** changes from ad hoc to an Apple Development signature with a profile. No certificate name, team ID, device ID, profile or container name is printed, logged or committed.
- **A lost or shared device:** whoever unlocks the iPhone or iPad can read and change the board. The same holds for the Mac.
- **No AI calls, no keys, no Firebase.** The Firebase and Google tools have no subject here.

## Added from the threat model

Security assessor, 2026-12-23. A design review: nothing was built or run. These bind the builders. Where one differs from the text above, this section wins.

**Before wave 2 or 3, rule changes**

- **C6** A real app syncs only the standard data folder. The switch is stored with the folder, account and zone it was turned on for; any mismatch means off.
- **C7** Only a tombstone removes a thing. A bare CloudKit record delete removes nothing (this replaces "CloudKit's own delete message" above). By hand, Julian blocks CloudKit Console and the developer account pages for agent browsers, and confirms that no `cktool` token or CloudKit API key exists.
- **C8** Applying does not depend on order: a child with no parent yet is held, not dropped, and what `repair()` invents is never sent.
- **C9** `repair()`'s duplicate-number rule and the sync clash rule are one function.
- **C10** A board that went backwards is found by a mark sync writes, not by the save count alone.
- **C13** An item over CloudKit's 1 MB, or a full quota, never wedges sync or loses local data. Settings names the item. Rows W1 and W10 of `cybersecurity.md` are rewritten and Julian accepts W1 again.

**Other checks, by the wave that must close them**

- **Wave 1:** C1, the ID check also reads the project file, entitlements and profiles, and runs in the fast check; no screenshot of signing or account pages is kept. C2, the Xcode project has no package, binary framework or unlisted script phase. C3, the network guard names its forbidden APIs, and no `Info.plist` has a transport exception. C4, typing never rewrites a history entry that was synced or came from another device. C5, one tombstone for each removal.
- **Wave 3:** C14, fuzz the records and images. C15, incoming actor names are checked and "iCloud sync" is reserved. C16, Put back works across devices. C17, every record field is encrypted and record names are opaque. C18, another account asks first and resets sync state. C19, zone isolation. C20, no network call under the lock. C21, no board text in logs.
- **Wave 4:** C22, only `http`, `https` and `mailto` links open on iOS. C23, history and names are plain text. C24, a sync write clears undo. C25, the built iOS app asks for no more access than sync needs. C26, no board text in Spotlight, Handoff or notifications. C27, the iOS build prints no ID. C28, every way to add an image goes through `Store.save`.
- **Wave 5 and release:** C11, a restored backup wins over the cloud, deleted things included. C12, a burst of deletes: Julian sets the number that pauses sync, or accepts the risk in writing. C29, the security docs are updated and Julian says yes. C30, the last full check on the final commit.

**Residual risks:** Julian's developer session can reset the cloud copy; the system reads untrusted images on three devices; a lost unlocked device can delete; Apple sees record counts, sizes and times; photo locations go to iCloud.

## Test plan

- **Unit:** BoardKitTests for format 17, tombstones and every sync rule; a new `BoardSyncTests` for records.
- **Integration:** the pretend iCloud with three devices, seeded; stops and restarts; two writers at once; hostile records.
- **End to end:** Playwright has no subject (no web screen). Simulator UI tests stand in for it (AC-36). There is no `npm audit` subject: no lockfile; the reviewer checks `Package.swift`.
- **Hand scripts** in `docs/75-usertests/`: sample sync; iPad parity; iPhone; offline and account cases; the real-board step. Each starts with "use the Sample app" and the real file's date.
- **Docs to update:** `conventions.md` (platforms, Xcode, commands, the parity rule), `overview.md`, `cybersecurity.md` and `cybersecurity-controls.md`, component docs for sync and the iOS app, runbooks (renew signing; turn sync off and recover; remove the sample data), a user guide, decision records, the indexes. The README says macOS: Julian approves any new wording.

## Files

New: `Sources/BoardKit/Sync/`, `Sources/BoardSync/`, `Sources/OpenBoardMobile/`, `OpenBoard.xcodeproj/`, `Config/`, `UITests/`, `scripts/build-ios.sh`, `scripts/check-apple-ids.mjs`, tests, docs.
Changed: `Package.swift`, `.gitignore`, `build.sh`, `Models.swift`, `BoardFile.swift`, `Library.swift`, `Agents.swift`, `BoardHistory.swift`, `Store.swift` (the save count only), `SettingsView.swift`, `OpenBoardApp.swift`, `RootView.swift`.
Not changed: `Store.swift`'s lock and one save path, `Sources/openboard-mcp/`, `Resources/Info.plist`, `dist/`'s place, App Intents files.

## Waves

No two tasks in a wave share a file. Each wave ends with something to use and test. Waves 3 to 5 get a short wave brief of their own once the proofs are in.

| Wave | Ends with | Task | Agent | Files | Goal |
|---|---|---|---|---|---|
| 0 | Proofs note | T1 | node-firebase-builder | throwaway apps outside the repo; `docs/10-research/2026-12-23-icloud-sync-proofs.md` | AC-1 to AC-5. Xcode account steps and devices are Julian's |
| 1 | The app opens the sample board on both Simulators | T2 | node-firebase-builder | `Package.swift`, `.gitignore`, `OpenBoard.xcodeproj/` (every target and scheme), `Config/`, `Sources/BoardSync/` (empty target), `Sources/OpenBoardMobile/OpenBoardMobileApp.swift`, `UITests/` (one placeholder test), `scripts/build-ios.sh`, `scripts/check-apple-ids.mjs` | AC-6, AC-10, AC-11 |
| 1 | | T3 | node-firebase-builder | `Models.swift`, `BoardFile.swift`, `Library.swift`, `Agents.swift`, `BoardHistory.swift`, `Store.swift`, `Tombstones.swift` (new), new tests, the format number in `AttachmentTests.swift` | AC-7, AC-8, the name in AC-16 |
| 1 | | T4 | test-engineer | `Tests/BoardKitTests/SyncSourceGuardTests.swift` (new) | AC-9 |
| 2 | Three pretend devices agree; the iPad and iPhone browse and move cards | T5 | node-firebase-builder | `Sources/BoardKit/Sync/` (new), `Tests/BoardKitTests/Sync/` (new) | AC-12 to AC-24 |
| 2 | | T6 | ux-frontend | `Sources/OpenBoardMobile/`: `MobileModel.swift` (the whole edit API), shell, sidebar, home, board, list, overview | Parity rows 1 to 6, 8, 9, 14 |
| 3 | The sample board syncs between the Mac, iPad and iPhone | T7 | node-firebase-builder | `Sources/BoardSync/`, `Tests/BoardSyncTests/` (new), `Package.swift` | AC-25, AC-26, AC-27, AC-33 |
| 3 | | T8 | node-firebase-builder | `build.sh` | AC-28. After App Intents T3 |
| 3 | | T9 | ux-frontend | `Sources/OpenBoard/SyncController.swift` (new), `SettingsView.swift`, `OpenBoardApp.swift` | Mac switch and state. After App Intents T10 |
| 3 | | T10 | ux-frontend | `Sources/OpenBoardMobile/Item/` (new) | Rows 7, 10, 16, 17, 26; AC-38 |
| 3 | | T11 | ux-frontend | `Sources/OpenBoardMobile/Project/`, `Settings/` (new), `OpenBoardMobileApp.swift`, `MobileModel.swift` | Rows 11, 12, 20, 30; sync start |
| 3 | | T12 | docs-engineer | `docs/75-usertests/2026-12-23-icloud-sync-sample.md` | Script for AC-28, AC-29 |
| 4 | Every row and every failure case, on the sample route | T13 | node-firebase-builder | `Sources/BoardSync/`, its tests | AC-31, AC-32; AC-21 and AC-22 on CloudKit |
| 4 | | T14 | ux-frontend | `Sources/OpenBoardMobile/More/` (new), `OpenBoardMobileApp.swift` | Rows 15, 19, 21 to 25; sync dialogs |
| 4 | | T15 | ux-frontend | `Sources/OpenBoard/SyncDialogs.swift` (new), `RootView.swift` | Mac dialogs: first sync, account, pause |
| 4 | | T16 | test-engineer | `UITests/` | AC-36, AC-37 |
| 4 | | T17 | docs-engineer | hand scripts, `docs/30-components/`, `docs/40-runbooks/`, `docs/70-guides/` | AC-30, AC-34, AC-35, AC-42 |
| 5 | The real board on all three | T18 | node-firebase-builder | `build.sh` | Sync in the plain build, after Julian's yes |
| 5 | | T19 | docs-engineer | `docs/75-usertests/2026-12-23-icloud-real-board.md` | Script for AC-40 |

**Gates.** Wave 1 starts after Julian has read the proofs note and answered decisions 1 and 2. Wave 3 starts after the threat model, decision 6, and App Intents T3 and T10 on `main`. Wave 5 starts after AC-29, AC-30, AC-34 and AC-35 pass, with Julian's yes.

**Lead writes at each wave's end:** the indexes (`docs/README.md`, and the READMEs of `60-plans`, `75-usertests`, `50-decisions`), the decision records, `conventions.md`, `overview.md`, both cybersecurity docs, this plan's status and task table, and OBD-36. After the last wave: the independent reviewer, the security assessor, the test engineer, the docs engineer, `code-simplifier`, then AC-41 on the final commit.

## Tasks

| id | task | wave | files | deps | status | commit |
|---|---|---|---|---|---|---|
| T1 | Proof apps and note | 0 | see Waves | Julian's hand runs | to do | |
| T2 | Package, project, IDs out of Git, app shell | 1 | see Waves | T1, decisions 1 and 2 | to do | |
| T3 | Format 17: history ids, save count, tombstones | 1 | see Waves | none | to do | |
| T4 | Network guard test | 1 | see Waves | none | to do | |
| T5 | Sync rules and the pretend iCloud | 2 | see Waves | T3, decision 4 | to do | |
| T6 | Touch app: model and main screens | 2 | see Waves | T2 | to do | |
| T7 | CloudKit target | 3 | see Waves | T1, T5, decisions 5 and 6, threat model | to do | |
| T8 | `build.sh`: profile and entitlements | 3 | `build.sh` | T1, App Intents T3 | to do | |
| T9 | Mac: switch and state | 3 | see Waves | T7 started, App Intents T10 | to do | |
| T10 | Touch app: the item | 3 | see Waves | T6 | to do | |
| T11 | Touch app: projects, settings, sync start | 3 | see Waves | T6 | to do | |
| T12 | Sample sync hand script | 3 | see Waves | T8 | to do | |
| T13 | Account, lost zone, first sync | 4 | see Waves | T7 | to do | |
| T14 | Touch app: the rest | 4 | see Waves | T10, T11 | to do | |
| T15 | Mac dialogs | 4 | see Waves | T9 | to do | |
| T16 | Simulator tests | 4 | see Waves | T14 started | to do | |
| T17 | Hand scripts, component docs, runbooks, guide | 4 | see Waves | T13, T14 | to do | |
| T18 | Sync in the plain build | 5 | `build.sh` | the wave 5 gate | to do | |
| T19 | Real-board script | 5 | see Waves | T18 | to do | |

## Open questions for Julian (each has a default)

1. Decisions 1 to 6 above.
2. Minimum system: iOS and iPadOS 27 only (default), as the Mac is 27 only.
3. Checked on iPhone 18 Pro and iPad Pro 13" only (default). Other sizes may work and are not checked.
4. The iPhone has every feature, in one column (default). Or a smaller set?
5. Settings stay on each device (default).
6. Your own icons are not synced; such a project shows the standard icon on the iPhone and iPad (default). Or sync the folder later?
7. The board on the iPhone and iPad is left out of the device backup (default: never-line 4 read strictly, and iCloud sync already holds it). Or leave the system's default?
8. A backup put back while sync is on: sync pauses and asks which board to keep (default).
9. Sync waves 3 and later wait for App Intents T3 and T10 (default). OK?
10. `scripts/build-ios.sh` runs the tests before it builds, since `./build.sh` cannot build the iOS app. Does measure 10 need to name it?
11. "Last save wins" across devices means "the last save to reach iCloud" (decision 4). Does the north star's Ownership line need to say so?
12. Sync writes what arrives without `Library.acting(as:)`, so your delete reaches every device. Never-line 1 speaks of agents, and sync is not one. Is that reading right?

PROPOSAL (julian): after sync is in use, move the Mac screens into one library shared by all three devices (decision 1, option b), so a new feature is built once.
PROPOSAL (julian): a second sync writer for a Mac that is closed (a small helper that syncs agents' changes without the app). Not in this plan: it widens the network boundary.
