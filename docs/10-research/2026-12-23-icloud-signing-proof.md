# iCloud signing proof, 2026-12-23

Results of the [signing test plan](../60-plans/2026-12-23-icloud-signing-test.md) (OBD-36). A throwaway app, outside this repository, saved one dummy record to CloudKit's private database, development environment. No board data was used.

## Results

| Check | Result |
|---|---|
| A Mac app built by Xcode saves the record | Pass, after a wait |
| A Mac app built by a script, with no `xcodebuild`, holds the profile, saves the record and reads it back | Pass |
| An iPhone app built by Xcode reads the record the Mac saved | Pass (reported by Julian) |

## What we learned

- **A script can sign the Mac app.** It compiled with `swiftc`, copied in the profile (`Contents/embedded.provisionprofile`), and ran `codesign` with an Apple Development identity and the entitlements.
- **The script cannot make the profile.** It took the profile, `Info.plist` and entitlements from Xcode's own build. Xcode made them after the iCloud capability and container were added by hand.
- **The development profile lasts one year.** It has to be made again before it expires.
- **A new container is not usable at once.** The first save, about 3 minutes after the profile was made, failed with "Couldn't get container configuration from the server". A later try passed.
- **The iPhone app used an Xcode project.** Building it without Xcode was not tried.

## Still to be proven

- That `./build.sh`, which builds with `swift build`, can do what the test script did with `swiftc`.
- A TestFlight build, and the production environment. Nothing was deployed there.
- `CKSyncEngine` itself. The test used plain save and fetch calls.
