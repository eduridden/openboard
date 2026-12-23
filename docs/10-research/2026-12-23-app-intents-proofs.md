# App Intents proofs: the recipe and the hand checks

2026-12-23 · Status: **built, not yet run by hand**. The build recipe below was run and works. The three hand checks (AC-1, AC-2, AC-3) wait for Julian's results. Plan: [OpenBoard actions in Spotlight and Shortcuts](../60-plans/2026-12-23-app-intents-actions.md). Study: [App Intents](2026-12-22-app-intents.md), "The second test".

## What was built

Two throwaway apps, outside the repository, in a scratch folder. They differ only in the action's title and the first word of its answer (`v1`, `v2`). The second one is for the "does the list refresh" question (AC-4).

- One read-only action, "Probe Environment Report". It changes nothing and reads no board file.
- **No `AppShortcutsProvider`**, no entity, no phrase.
- A bundle id and a name that do not say OpenBoard.
- No import of `BoardKit`. The app has no dependency.
- Its answer is one line: the value of `OPENBOARD_DATA` as the app process sees it (or `unset`), and the app's own path. This is the proof for AC-3.
- Its Info.plist has `LSEnvironment` with `OPENBOARD_DATA` set to a harmless empty folder in the scratch area.
- Built with `swift build -c release`, the same package settings as the `OpenBoard` target. Then the intent data tool, then signed with the Apple Development identity (found with `security find-identity`, held in a variable, never printed; the signing error text is held back and a fixed message printed).

Checked here, without installing anything: `codesign --verify --deep --strict` passes; `Contents/Resources/Metadata.appintents` holds `extract.actionsdata` and `version.json`; the action is named in `extract.actionsdata`; no shortcut provider type is in the app.

## The recipe (AC-4)

**1. Build.** `swift build -c release` in the package folder. On this Mac (Swift 6.4.4, Xcode 27.3) it writes the Swift compiler's constant-values file by itself. No extra compiler flag was needed.

**2. Where the `.swiftconstvalues` files are.** One per Swift module, under the build folder:

```
<package>/.build/out/Intermediates.noindex/<Module>.build/Release/<Module>-p.build/Objects-normal/arm64/<Module>-primary.swiftconstvalues
```

`build.sh` should find it with `find "<package>/.build" -name "<Module>-primary.swiftconstvalues"` and not hard-code the path, because Apple can move it. Two text files feed the tool, each with one absolute path per line: `sources.list` (the module's `.swift` files) and `constvalues.list` (its `.swiftconstvalues` file).

**3. The tool command.** Placeholders in angle brackets:

```
xcrun appintentsmetadataprocessor \
  --output "<App>.app/Contents/Resources" \
  --toolchain-dir "<toolchain>" \
  --module-name "<Module>" \
  --sdk-root "<sdk>" \
  --xcode-version "<xcode build version>" \
  --platform-family macOS \
  --deployment-target 27.0 \
  --target-triple arm64-apple-macosx27.0 \
  --source-file-list "<sources.list>" \
  --swift-const-vals-list "<constvalues.list>"
```

- `<toolchain>` is two folders up from `xcrun -f swiftc` (the `XcodeDefault.xctoolchain` folder).
- `<sdk>` is `xcrun --show-sdk-path`.
- `<xcode build version>` is the build number from `xcodebuild -version` (the line "Build version"), for example the one that starts `27`. The tool writes it into `version.json`.
- **`--output` is the parent folder.** The tool makes the `Metadata.appintents` folder inside it. Passing a path that ends in `Metadata.appintents` gives a nested folder that the system will not read. The study's earlier wording ("output in `Contents/Resources`") was right; the first attempt here got this wrong and the result was caught by listing the files.
- The tool prints progress lines to its error stream. They hold no secret.

**4. Sign after the tool runs**, so the signature covers `Metadata.appintents`. The identity name is read at run time and not printed. A signing step that fails prints a fixed message only.

**5. Does the Info.plist need Xcode's build keys?** The tool ran, and the app signed and verified, with a plist that has none of the `DT...` Xcode keys. Whether the system's indexer (`linkd`) needs them is **not yet answered**: it shows only if the hand checks below list the action. If they fail and the log names the plist, `build.sh` reads the numbers at run time with `xcodebuild -version` and writes them into the built plist only.

**6. Certificate end date.** The Apple Development certificate found on this Mac ends on **2027-12-23** (one year). No name or team ID is recorded here.

**7. Does a rebuilt app with a changed action refresh the list?** Not answered until Julian runs step 6 of the hand steps.

## Still unanswered

| Question | Where it is answered |
|---|---|
| AC-1: Spotlight lists and runs the action with no provider; the Shortcuts editor lists and runs it | Hand steps 2 and 3 |
| AC-2: which of dist, a symlink in `~/Applications`, or a copy in `~/Applications` is indexed | Hand steps 1 to 5 |
| AC-3: `LSEnvironment` reaches an action started by the system | The answer line in each run |
| AC-4: whether the plist needs Xcode's build keys | Only if AC-1 fails (see recipe, point 5) |
| AC-4: whether a changed action refreshes the system's list | Hand step 6 |
| Whether intents in a second module (a library such as `BoardKit`) are found when only the app module's file is passed | Not tested. OpenBoard's intents will live in the app target, so the plan does not need it |
| Whether the Spotlight run really leaves the Mac (Siri's "Excluded Apps" setting) | Plan decision (c); not part of these checks |

## Hand steps for Julian

Plain words. Run them in order and stop at the first one that works for AC-2. The copy commands use placeholders; the real commands are in the hand-back message.

**Before you start.** Quit any running "ActionsProbe". Do not start it from Terminal or by double-click, because that would hide the AC-3 answer. In Finder, select the real board's `Library.json`, press Command-I, and write down "Modified". Do not open the file.

1. **In `dist/` (AC-2, first try).** Copy `ActionsProbe.app` (version 1) into the repository's `dist/` folder under its own name. Never touch `dist/OpenBoard.app`. Wait about a minute.
2. **Spotlight (AC-1).** Press Command-Space and type "Probe Environment Report". Does the action appear? If so, run it and write down the answer line.
3. **Shortcuts (AC-1).** Open the Shortcuts app, make a new shortcut, search for "Probe Environment Report". Is it listed? Add it and run it. Write down the answer line.
4. **Not listed in step 2 and 3? Symlink (AC-2, second try).** Keep the copy in `dist/`. Make a symbolic link to it in `~/Applications`, named `ActionsProbe.app`. Repeat steps 2 and 3.
5. **Still not listed? Copy (AC-2, third try).** Delete the link and put a real copy of the app in `~/Applications` instead. Repeat steps 2 and 3. If only this works, it is a decision for Julian (plan, open question 1).
6. **Refresh (AC-4).** Quit the probe. Replace the working copy with version 2, at the same place. Wait a minute. Does Spotlight now show "Probe Environment Report Two" and not the old title? Run it: the answer line starts `v2`.
7. **After.** In Finder, look at the real board's `Library.json` "Modified" again. It must match what you wrote down. Then remove every copy and link you made, and the probe from Shortcuts.

If an action is listed but fails to run, write down the message. The study's earlier failures were "cannot create an application record" (ad hoc signature) and "cannot get a team ID" (not signed with a team), both in the log of `linkd`.

### Result table

Write yes or no. Do not paste the answer line here: it holds a home-folder path, and this repository is public.

| Check | Location tried | Spotlight lists it | Spotlight runs it | Shortcuts lists it | Shortcuts runs it | Answer line shows the folder under the scratch area |
|---|---|---|---|---|---|---|
| AC-2 first try (copied, not opened) | `dist/ActionsProbe.app` | no | no | | | |
| AC-2 second try (not opened) | link in `~/Applications` | no | no | | | |
| AC-2 third try (copied and opened once) | copy in `~/Applications` | yes | yes | | | yes |
| AC-2 again (opened once) | `dist/ActionsProbe.app`, no copy elsewhere | yes | yes | | | yes |
| AC-4 refresh | version 2, same place | new title shown: only after the app was opened again (before that, the action was not offered) | yes | yes | yes | starts `v2`: yes |

| Real board file | "Modified" before | "Modified" after | Same? |
|---|---|---|---|
| `Library.json` (Finder, not opened) | | | |

**Result for AC-2 (2026-12-23):** an app in `dist/` is indexed once it has been opened there. No copy in `~/Applications` is needed, so `dist/` stays the only place and open question 1 of the plan falls away.

**All proofs passed (2026-12-23, run by Julian).** Spotlight and the Shortcuts editor list and run the action (AC-1). `LSEnvironment` reaches an action started by either (AC-3). A rebuilt app's actions show again once it is opened (AC-4). The real board's "Modified" date was not compared: the probe app holds no code that reads or writes a board. Blank cells in the first rows were not tried.

How each acceptance item is read from the table: **AC-1** is yes if Spotlight and the Shortcuts editor each list and run it in at least one location. **AC-2** is the first location that works. **AC-3** is yes if the answer line shows the folder from the app's plist when run from Spotlight and from Shortcuts, and the real file's date did not change.
