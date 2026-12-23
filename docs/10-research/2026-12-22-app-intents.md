# App Intents study, 2026-12-22

A study of Apple's App Intents framework, done at Julian's request, to see how Siri, Shortcuts and other system features could reach OpenBoard. It includes one build test. It changes no code.

**Status: research only. Nothing here is decided or planned.** Every idea below is a proposal. The [north star](../00-project/north-star.md) allows new features alongside the solid work since 2026-12-23. Julian says yes or no to each.

**How it was done.** Apple's documentation pages were read on 2026-12-22 and are linked where a fact comes from them. A throwaway app with one intent was built the way `./build.sh` builds OpenBoard, outside this repository, and Julian checked by hand whether macOS found its action. The real board was not read or changed.

**Result.** An app built the `./build.sh` way cannot offer an App Intent today. An app built with SwiftPM can offer and run one, with three added things ([second test](#the-second-test-2026-12-23)): Xcode's intent data tool, a signature with an Apple team ID, and a place where macOS indexes apps.

## What App Intents are

An app intent is one action an app offers to the system, written as a Swift type. The system can then show that action in Siri, the Shortcuts app, Spotlight, widgets, controls and Focus. The framework is on macOS 13.0 and later ([App Intents](https://developer.apple.com/documentation/appintents)).

| Building block | What it does | macOS | Source |
|---|---|---|---|
| `AppIntent` | One action, with parameters and a `perform()` function | 13.0 | [AppIntent](https://developer.apple.com/documentation/appintents/appintent) |
| `AppEntity` and `EntityQuery` | Make the app's own things, such as an item or a project, known to the system and searchable | 13.0 | [App Intents](https://developer.apple.com/documentation/appintents) |
| `AppShortcutsProvider` | Ready-made shortcuts with spoken phrases, available as soon as the app is installed | not stated on the page read | [App Shortcuts](https://developer.apple.com/documentation/appintents/app-shortcuts) |
| `OpenIntent` | Opens the app at one entity. An entity needs one to open from a search result | 13.0 | [OpenIntent](https://developer.apple.com/documentation/appintents/openintent) |
| `IndexedEntity` | Puts entities in the Spotlight index | 15.0 | [IndexedEntity](https://developer.apple.com/documentation/appintents/indexedentity) |
| `SetFocusFilterIntent` | Lets a Focus change what the app shows | 13.0 | [SetFocusFilterIntent](https://developer.apple.com/documentation/appintents/setfocusfilterintent) |
| `SnippetIntent` | Shows a small card with buttons. The system may call it many times, so it must change nothing | 26.0 | [SnippetIntent](https://developer.apple.com/documentation/appintents/snippetintent) |
| `ControlConfigurationIntent` | Configures a control, built with WidgetKit | 26.0 | [ControlConfigurationIntent](https://developer.apple.com/documentation/appintents/controlconfigurationintent) |
| `AppIntentsPackage` | Lets a framework or package carry intents. "By default, your app intents are part of your application bundle." | 14.0 | [AppIntentsPackage](https://developer.apple.com/documentation/appintents/appintentspackage) |

**Siri AI developer preview.** Apple's newest additions let Siri's model call an intent as a tool (`@AppIntent(.tool)`) and create an entity itself (`@AppEntity(.generable)`). Testing needs macOS 27.3 or later, a device that supports Apple Intelligence, and a region where it is offered. The page says the API may change, and that the system ignores it in external TestFlight and App Store builds ([Siri AI developer preview](https://developer.apple.com/documentation/appintents/siri-ai-developer-preview)).

**Privacy controls.** An intent or an entity property can require authentication ([IntentAuthenticationPolicy](https://developer.apple.com/documentation/appintents/intentauthenticationpolicy)), and a property's visibility to Siri and Shortcuts can be set one by one.

### Not found in the pages read

- Whether an app needs Xcode, a build step or the `Metadata.appintents` folder. No page read says so. The build test below answers it in practice.
- Where Siri and Apple Intelligence handle an app's entity data: on the Mac or on Apple's servers.
- Whether Spotlight on the Mac can run an app's action directly, and from which version.
- The minimum macOS version for widgets and controls on the Mac beyond the one row above.

## The build test

**Set-up.** Swift 6.4.4 from the Command Line Tools, macOS 27.3 SDK, no Xcode installed. The throwaway package had one executable target with the same settings as the `OpenBoard` target, and this code:

```swift
struct SayHelloIntent: AppIntent {
    static let title: LocalizedStringResource = "Say Hello From Intent Test"
    @Parameter(title: "Name") var name: String
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        .result(value: "Hello, \(name).")
    }
}

struct IntentTestShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SayHelloIntent(), phrases: ["Say hello with \(.applicationName)"],
                    shortTitle: "Say Hello", systemImageName: "hand.wave")
    }
}
```

It was built with `swift build -c release`, copied into an `.app` folder with an `Info.plist`, and signed ad hoc, the same steps as `./build.sh`.

| Check | Result |
|---|---|
| The code compiles and links | Yes |
| The compiler writes its facts file about the intent (`.swiftconstvalues`) | Yes |
| The build makes a `Metadata.appintents` folder | No |
| `xcrun --find appintentsmetadataprocessor` finds the tool that makes it | No. It is not in the Command Line Tools |
| The build plan runs a task for the intent data | No. It holds an empty `AppIntentsMetadataTaskProducer` step and no task |
| The Shortcuts app lists the action after the app is opened (checked by Julian) | No |

Other apps on the same Mac that offer actions carry `Contents/Resources/Metadata.appintents/`, holding `extract.actionsdata` (JSON that lists each action and its parameters) and `version.json`. The throwaway app had neither.

## The second test, 2026-12-23

The same throwaway app, with Xcode 27.3 installed and selected. Julian ran the checks on the Mac.

| Step | Result |
|---|---|
| `swift build -c release` alone | No `Metadata.appintents` folder |
| `xcrun appintentsmetadataprocessor`, run by hand on the `.swiftconstvalues` file, with the output in `Contents/Resources` | The folder is made and lists the action |
| Ad hoc signature, app in a temporary folder | Not listed. The log of `linkd` (the macOS service that indexes actions) says it could not create an application record (error -10814) |
| Same app copied to `~/Applications` | Listed, and found by Spotlight. Running it fails with `LinkDaemon.ProcessRegistry.Errors error 0`. The log says it cannot get a team ID |
| Signed with a free Apple Development certificate (Personal Team) | Spotlight runs the action and shows its answer |

So `./build.sh` would need two added steps: run the intent data tool before signing, and sign with the Apple Development certificate, not ad hoc. The script must find the certificate when it runs. Its name and team ID are personal and are never committed.

Not tested: the action in the Shortcuts editor, Siri by voice, and how long a free certificate lasts before the action stops.

## To be proven

| Question | The step that proves it |
|---|---|
| Does a hand-written `extract.actionsdata` work without Xcode? | Write one for the throwaway intent, copy it into the app, and repeat the Shortcuts check. The format is Apple's own and is not documented, so a macOS update could break it. |
| Does Siri send board text off the Mac when it runs an intent? | Find Apple's statement, or measure the network while Siri runs the throwaway intent. Never-line 4 (no network) binds the app and the server. Julian decides if it also rules out a system feature that sends board text. |
| Can Spotlight on the Mac run an action directly? | Yes, on macOS 27.3 ([second test](#the-second-test-2026-12-23)). |
| How would a widget or control extension read the board? | An extension is a separate, sandboxed program. Check that it can reach the library file through `Store`, with the same lock, before rating the idea. |

## Ideas, proposed and not decided

Each line is a proposal to Julian. None is in a plan.

**Stays on the Mac, in the app target only**

- Shortcuts actions that match the MCP tools: find the next item, list what is in progress, add an item, move an item to a lane, archive an item.
- Spoken phrases for the most used actions, through `AppShortcutsProvider`.
- Items and projects in Spotlight, through `IndexedEntity`, with an `OpenIntent` that opens the item. The app has no "open this item" entry point today, so that is new work.
- A Focus filter that shows one project while a Focus is on.
- A snippet card that shows what each agent is working on.

**Needs an app extension**

- Widgets and Control Center controls. These cost the most: see the last row of the table above.

**Wait**

- Siri AI tool intents and generable entities. The API is a preview and may change. It would also let a model change the board outside the MCP server, and the north star says agents work only through the MCP server.

## Rules any intent would have to meet

These come from the [north star](../00-project/north-star.md) and the [conventions](../00-project/conventions.md).

- A write goes through `Store.edit` and nothing else.
- No intent deletes. Archive is the most it offers.
- The history names who made the change (see the first choice below).
- It can be tested on sample data. An intent runs inside the installed app, which reads the real board, so a way to point it at `OPENBOARD_DATA` is needed first.
- The AppIntents code stays out of `BoardKit`, which is plain Swift.
- The conventions say Xcode is not used. A build that needs Xcode changes that line and `build.sh`.

## Choices for Julian, proposed and not decided

1. **Who the history names for a change made by Shortcuts or Siri.** Either a clear name such as "Shortcuts", through `Library.acting(as:)`, or the user. The lead recommends the clear name: the history stays true, and the archive guard applies.
2. **How the intent data folder gets made.** Either Xcode's tool, or a hand-written file. The lead recommends Xcode's tool, once the first row of "To be proven" shows it works.
