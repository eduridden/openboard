# iCloud sync study, 2026-12-23

A study of Apple's ways to keep OpenBoard's data the same on a person's devices through iCloud, done at Julian's request. It changes no code.

**Status: research only. Nothing here is decided or planned.** The [north star](../00-project/north-star.md) rules sync out today: never-line 4 says no network and no sync, measure 9 checks that no source file uses a network API, and "Out of scope" says sync needs never-line 4 changed first. It also leaves out other platforms. Only Julian changes that file.

**How it was done.** Apple's pages were read on 2026-12-23 and are linked where a fact comes from them. Nothing was built or run. The real board was not read or changed.

**Result.** Apple's fit for OpenBoard is `CKSyncEngine` (CloudKit). It needs a paid Apple developer membership, a change to how the app is signed, and, for iPhone or iPad, an iOS app that does not exist yet.

## Where OpenBoard is today

- macOS only (`Package.swift`). There is no iOS app. Sync between two Macs needs no new app; iPhone or iPad needs an iOS app first.
- One file, `Library.json`, saved only through `Store.edit`, which holds a lock on one Mac.
- Two programs write it: the app and the `openboard-mcp` server.
- `./build.sh` signs ad hoc, with no developer identity, and uses no Xcode.

## Apple's options

Apple lists them in [Deciding whether CloudKit is right for your app](https://developer.apple.com/documentation/cloudkit/deciding-whether-cloudkit-is-right-for-your-app).

| Option | What Apple says it is for | Fit for OpenBoard |
|---|---|---|
| [Key-value store](https://developer.apple.com/documentation/foundation/nsubiquitouskeyvaluestore) | Settings and small state. 1 MB in total, 1,024 keys, stored unencrypted on disk | **No.** Too small, and not for private data |
| iCloud Documents | Whole files, such as documents and images | **Poor.** Two devices saving at once makes [conflict versions](https://developer.apple.com/documentation/foundation/nsfileversion) of the whole board, which the app must then merge. The lock in `Store.edit` does not reach another device |
| [SwiftData](https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices) or `NSPersistentCloudKitContainer` | Model objects, synced with little code | **Poor.** It replaces the storage, so never-line 3 would change. Less control over merging |
| [CKSyncEngine](https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5) (macOS 14, iOS 17) | The app keeps its own data; the engine schedules the sync | **Best.** `Library.json` can stay |
| Plain CloudKit operations | Full control | **No.** You write all the scheduling, retry and change tracking yourself |

## Apple's practices for CKSyncEngine

- Create the engine early at app launch. Use the private database. ([CKSyncEngine](https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5))
- Save the engine's state to disk and load it again on the next launch.
- Do not expect sync at once. The system decides when, by battery, network and sign-in. Offer a manual "sync now" if it matters.
- The engine retries network, busy and throttle errors itself. Conflicts are the app's job.
- At most 250 records go in one request.
- On a [`serverRecordChanged`](https://developer.apple.com/documentation/cloudkit/ckerror/serverrecordchanged) error, merge into the **server's** copy and save that again. CloudKit hands over the local, server and original copies.
- Handle the account changing: sign in, sign out, another account.
- A record's data is at most 1 MB; files go in assets ([CKRecord](https://developer.apple.com/documentation/cloudkit/ckrecord)). Keep each record's system fields with the local data, for its change tag.
- Put private text in [encrypted fields](https://developer.apple.com/documentation/cloudkit/encrypting-user-data). They cannot be indexed, and an existing plain field cannot be converted later, so choose at the start. A person who resets iCloud Keychain loses the server copy; the app must upload again from the device.
- The production schema only grows: nothing can be deleted or changed once deployed ([designing the database](https://developer.apple.com/documentation/cloudkit/designing-and-creating-a-cloudkit-database)).
- Sync needs real devices to test: the Simulator cannot register for the push messages ([Apple's sample](https://github.com/apple/sample-cloudkit-sync-engine)).

## A shape that fits OpenBoard (proposed, not decided)

1. One record each for a project, lane, label, module, item, link, image and history entry. Images and long notes go in assets.
2. Only the app syncs. `openboard-mcp` stays as it is, with no network.
3. The app keeps a copy of what it last synced and compares `Library.json` with it, so agent changes made while the app was closed are sent too.
4. Changes from iCloud are written through `Store.edit`, so the lock and the backups still apply.

## Problems a design must solve

| Problem | Why it matters here |
|---|---|
| Item numbers | A new number is the highest plus one (`Library.swift`). Two devices offline can both make `WEB-12` |
| "Last save wins" | Across devices "last" depends on clocks that may differ. Merge by field, and set a rule for one field changed twice |
| History | Each entry must arrive once and keep its actor. A change from another device must not be recorded as the user's |
| Delete | The user's delete is final, so it must not come back from a device that was offline |
| File format | The north star lets the format change freely; the CloudKit schema cannot shrink. An older app must refuse newer records |
| First sync | Two devices that each have a board must merge or ask, never replace one |
| Public repository | Container and team identifiers must be weighed against never-line 8 |

## Signing and accounts

- CloudKit, iCloud Documents, key-value storage and push are available to a paid Apple Developer Program member and to Developer ID signing, per [Supported capabilities (macOS)](https://developer.apple.com/help/account/reference/supported-capabilities-macos). A free account has none of them. The key-value store page says App Store distribution only, which disagrees; it does not matter if that option is dropped.
- The app needs an App ID and an iCloud container ([Configuring iCloud services](https://developer.apple.com/documentation/xcode/configuring-icloud-services)).
- A Mac app with restricted entitlements needs a provisioning profile, embedded at `Contents/embedded.provisionprofile` ([TN3125](https://developer.apple.com/documentation/technotes/tn3125-inside-code-signing-provisioning-profiles)). Taking the iCloud entitlements to be restricted is our reading; the signing test below proves it.
- To be proven: that an iOS app cannot be built without Xcode. Apple's pages above assume Xcode.
- To be proven: that `./build.sh` can embed the profile and sign with the entitlements without Xcode. Prove it with a throwaway app that saves one record.

## Proposal

PROPOSAL: julian — decide whether sync becomes a goal after the solid-up phase. A yes means new wording for never-line 4, measure 9, the headline and "Out of scope", shown to Julian before any edit. The first step would be the throwaway signing test above.
