#!/bin/zsh
# Builds dist/OpenBoard.app. Needs macOS 27 and its Command Line Tools; Xcode is needed only for the intent data step.
# The tests run first. If they or any later step fail, the app already in dist/ is left as it was.
#   ./build.sh              build, without actions in Spotlight and Shortcuts (until their hand checks pass)
#   ./build.sh --open       build, then open it
#   ./build.sh --actions    build with actions: the intent data step, signed with an Apple Development identity (proofs only)
#   ./build.sh --no-actions build without actions on purpose (ad hoc signature)
#   ./build.sh --sample     build dist/"OpenBoard Sample.app": another bundle id, its own seeded data folder, no helper, with actions
# Without Xcode's intent data tool, or without an Apple Development certificate, the app is built without actions and the
# last line says why. No certificate name or team ID is ever printed, logged or written. `set -x` is never on.
set -euo pipefail
cd "${0:A:h}"

# Hooks for the signing step. The iCloud sync work fills them later: an entitlements file and an embedded provisioning
# profile. Both are empty here, so nothing is added.
entitlements=
profile=

open_after=0 want_actions=0 no_actions=0 sample=0
for arg in "$@"; do
  case $arg in
    --open) open_after=1 ;;
    --actions) want_actions=1 ;;
    --no-actions) no_actions=1 ;;
    --sample) sample=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done
if (( want_actions && no_actions )); then echo "--actions and --no-actions can't be used together." >&2; exit 2; fi
if (( sample && no_actions )); then echo "--sample needs actions: it can't be used with --no-actions." >&2; exit 2; fi
if (( sample )); then want_actions=1; fi

if (( sample )); then
  app="dist/OpenBoard Sample.app"
  sample_id=local.openboard.native.sample
else
  app=dist/OpenBoard.app
fi
data=
stage=

# Runs on every exit. If the swap stopped half way, the old app goes back first. If it can't, the staging folder is kept,
# because the only copy of the old app is in it.
cleanup() {
  if [[ -n $stage ]]; then
    if [[ -d $stage/old.app && ! -e $app ]] && ! mv "$stage/old.app" "$app"; then
      echo "Couldn't put the old app back. It is at $PWD/$stage/old.app: move it to $PWD/$app." >&2
    else
      rm -rf "$stage"
    fi
  fi
  if [[ -n $data ]]; then
    rm -rf "$data"
  fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# The sample build never touches the real board. Paths are compared once resolved, in lower case (the disk ignores case),
# and a folder that is the same, a parent or a child of the real one is refused. This runs before anything is built or written.
sample_folder=
if (( sample )); then
  sample_folder="$PWD/dist/sample-data"
  marker=.openboard-sample-data
  if [[ -L dist || -L $sample_folder ]]; then
    echo "Refusing: dist or dist/sample-data is a symbolic link." >&2; exit 1
  fi
  mkdir -p dist
  resolved=${(L)${sample_folder:A}}
  real_folders=("${HOME}/Library/Application Support/OpenBoard Native")
  if [[ -n ${OPENBOARD_DATA:-} ]]; then real_folders+=("$OPENBOARD_DATA"); fi
  for real in $real_folders; do
    r=${(L)${real:A}}
    if [[ $resolved == $r || $resolved == $r/* || $r == $resolved/* ]] || [[ $sample_folder -ef $real ]]; then
      echo "Refusing: the sample data folder is, or holds, or is inside the real data folder." >&2; exit 1
    fi
  done
  # An existing folder is used only if it is empty or holds this script's own marker. Looked at again before the
  # seeding, because the build in between takes minutes.
  check_sample_folder() {
    if [[ -L dist || -L $sample_folder ]]; then
      echo "Refusing: dist or dist/sample-data is a symbolic link." >&2; exit 1
    fi
    if [[ -e $sample_folder ]]; then
      if [[ ! -d $sample_folder ]]; then echo "Refusing: dist/sample-data is not a folder." >&2; exit 1; fi
      if [[ ! -e $sample_folder/$marker && -n $(ls -A "$sample_folder") ]]; then
        echo "Refusing: dist/sample-data has files in it and no sample marker. Move it away first." >&2; exit 1
      fi
      if [[ -n $(find "$sample_folder" -type l) ]]; then
        echo "Refusing: dist/sample-data holds a symbolic link. Move it away first." >&2; exit 1
      fi
    fi
  }
  check_sample_folder
fi

# What the actions need. Which of the three is missing goes in the closing line.
actions=0
why=
if (( no_actions )); then
  why="turned off with --no-actions"
elif (( ! want_actions )); then
  why="not asked for, use --actions"
else
  missing=()
  processor=$(xcrun -f appintentsmetadataprocessor 2>/dev/null) || processor=
  [[ -n $processor ]] || missing+=("Xcode's intent data tool")
  xcode_build=$(xcodebuild -version 2>/dev/null | awk '/Build version/ {print $3}') || xcode_build=
  [[ -n $xcode_build ]] || missing+=("Xcode")
  # Only an Apple Development identity is ever used, never Developer ID or Distribution. The hash is kept in a variable.
  hashes=("${(@f)$(security find-identity -v -p codesigning 2>/dev/null | grep '"Apple Development:' | awk '{print $2}' || true)}")
  hashes=(${hashes:#})
  identity=${hashes[1]:-}
  [[ -n $identity ]] || missing+=("an Apple Development certificate")
  # The tool writes nothing when the app has no intent at all, so that case is told apart from a failed step.
  grep -rqE ':[[:space:]]*(AppIntent|[A-Za-z]*Intent)\b' Sources/OpenBoard 2>/dev/null || missing+=("an action in the source")
  if (( ${#missing} )); then
    why="missing ${(j:, :)missing}"
  else
    actions=1
    if (( ${#hashes} > 1 )); then echo "Several certificates, used the first."; fi
  fi
fi
(( actions )) || identity=-

# Signs one thing. The tool's own text is held back and a fixed message is printed, so no name can leak.
sign() {
  local target=$1 entitle=${2:-} out
  if [[ -n $entitle ]]; then
    out=$(codesign --force --sign "$identity" --entitlements "$entitle" "$target" 2>&1) || { echo "Signing failed." >&2; exit 1; }
  else
    out=$(codesign --force --sign "$identity" "$target" 2>&1) || { echo "Signing failed." >&2; exit 1; }
  fi
}

# The tests get an empty data folder of their own, never the real board.
data=$(mktemp -d)
OPENBOARD_DATA="$data" swift test

swift build -c release --product OpenBoard
if (( ! sample )); then swift build -c release --product openboard-mcp; fi
bin=$(swift build -c release --show-bin-path)

# The new app is put together and signed to one side, so a failure here can't harm the one in use.
mkdir -p dist
stage=$(mktemp -d dist/.staging.XXXXXX)
new="$stage/${app:t}"
mkdir -p "$new/Contents/MacOS" "$new/Contents/Resources"
cp "$bin/OpenBoard" "$new/Contents/MacOS/"
cp Resources/Info.plist "$new/Contents/"
cp Resources/AppIcon.icns "$new/Contents/Resources/"
if (( ! sample )); then
  mkdir -p "$new/Contents/Helpers"
  cp "$bin/openboard-mcp" "$new/Contents/Helpers/"
fi

if (( sample )); then
  # Only the copy in the built app is changed. Resources/Info.plist is not edited.
  plist="$new/Contents/Info.plist"
  plutil -replace CFBundleIdentifier -string "$sample_id" "$plist"
  plutil -replace CFBundleName -string "OpenBoard Sample" "$plist"
  plutil -replace CFBundleDisplayName -string "OpenBoard Sample" "$plist"
  plutil -insert LSEnvironment -dictionary "$plist"
  plutil -insert LSEnvironment.OPENBOARD_DATA -string "$sample_folder" "$plist"
  [[ $(plutil -extract LSEnvironment.OPENBOARD_DATA raw "$plist") == "$sample_folder" ]] \
    || { echo "The sample app's data folder was not set." >&2; exit 1; }
  [[ $(plutil -extract CFBundleIdentifier raw "$plist") == "$sample_id" && $sample_id != "$(plutil -extract CFBundleIdentifier raw Resources/Info.plist)" ]] \
    || { echo "The sample app's bundle id was not set." >&2; exit 1; }
  if [[ -e $new/Contents/Helpers ]]; then echo "The sample app must not hold the helper." >&2; exit 1; fi
fi

if (( actions )); then
  # The intent data tool runs on the app module's constant values; the result goes in Contents/Resources (its parent
  # folder: the tool makes Metadata.appintents inside). The file is found, not hard-coded, because Apple can move it.
  consts=(.build/**/Release/**/OpenBoard-primary.swiftconstvalues(N.om[1]))
  [[ -n ${consts[1]:-} ]] || { echo "The intent data step found no constant values file." >&2; exit 1; }
  find "$PWD/Sources/OpenBoard" -name '*.swift' | sort > "$stage/sources.list"
  print -r -- "$PWD/${consts[1]}" > "$stage/constvalues.list"
  toolchain=${${$(xcrun -f swiftc):h}:h:h}
  if ! xcrun appintentsmetadataprocessor \
      --output "$new/Contents/Resources" \
      --toolchain-dir "$toolchain" \
      --module-name OpenBoard \
      --sdk-root "$(xcrun --show-sdk-path)" \
      --xcode-version "$xcode_build" \
      --platform-family macOS \
      --deployment-target 27.0 \
      --target-triple arm64-apple-macosx27.0 \
      --source-file-list "$stage/sources.list" \
      --swift-const-vals-list "$stage/constvalues.list"; then
    echo "The intent data step failed. The app in dist/ is as it was." >&2; exit 1
  fi
  if [[ ! -d $new/Contents/Resources/Metadata.appintents || -e $new/Contents/Resources/Metadata.appintents/Metadata.appintents ]]; then
    echo "The intent data step did not make Metadata.appintents. The app in dist/ is as it was." >&2; exit 1
  fi
fi

# Signed after the intent data step, so the signature covers Metadata.appintents. The helper goes first.
if [[ -e $new/Contents/Helpers/openboard-mcp ]]; then sign "$new/Contents/Helpers/openboard-mcp"; fi
if [[ -n $profile ]]; then cp "$profile" "$new/Contents/embedded.provisionprofile"; fi
sign "$new" "$entitlements"
if ! out=$(codesign --verify --deep --strict "$new" 2>&1); then echo "The signature check failed." >&2; exit 1; fi

if (( sample )); then
  # Seeded only now, in a folder that is empty or holds this script's marker, with a copy made beside the file and
  # renamed. The folder itself is never deleted.
  check_sample_folder
  mkdir -p "$sample_folder"
  touch "$sample_folder/$marker"
  cp Tests/BoardKitTests/Fixtures/sample-data.json "$sample_folder/.Library.json.new"
  mv -f "$sample_folder/.Library.json.new" "$sample_folder/Library.json"
fi

# Swap by rename. The old app moves out first, because mv onto a folder would put the new one inside it.
if [[ -e $app ]]; then
  mv "$app" "$stage/old.app"
fi
mv "$new" "$app"
echo "Built $PWD/$app"
if (( ! actions )); then echo "Built without actions: $why."; fi
if (( open_after )); then open "$app"; fi
