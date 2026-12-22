#!/bin/zsh
# Builds dist/OpenBoard.app. Needs macOS 27 and its Command Line Tools; Xcode isn't needed.
# The tests run first. If they or any later step fail, the app already in dist/ is left as it was.
#   ./build.sh          build
#   ./build.sh --open   build, then open it
set -euo pipefail
cd "${0:A:h}"

app=dist/OpenBoard.app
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

# The tests get an empty data folder of their own, never the real board.
data=$(mktemp -d)
OPENBOARD_DATA="$data" swift test

swift build -c release --product OpenBoard
swift build -c release --product openboard-mcp
bin=$(swift build -c release --show-bin-path)

# The new app is put together and signed to one side, so a failure here can't harm the one in use.
mkdir -p dist
stage=$(mktemp -d dist/.staging.XXXXXX)
new="$stage/OpenBoard.app"
mkdir -p "$new/Contents/MacOS" "$new/Contents/Helpers" "$new/Contents/Resources"
cp "$bin/OpenBoard" "$new/Contents/MacOS/"
cp "$bin/openboard-mcp" "$new/Contents/Helpers/"
cp Resources/Info.plist "$new/Contents/"
cp Resources/AppIcon.icns "$new/Contents/Resources/"
codesign --force --sign - "$new/Contents/Helpers/openboard-mcp"
codesign --force --sign - "$new"

# Swap by rename. The old app moves out first, because mv onto a folder would put the new one inside it.
if [[ -e $app ]]; then
  mv "$app" "$stage/old.app"
fi
mv "$new" "$app"
echo "Built $PWD/$app"
[[ "${1:-}" == --open ]] && open "$app" || true
