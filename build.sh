#!/bin/zsh
# Builds dist/OpenBoard.app. Needs macOS 27 and its Command Line Tools; Xcode isn't needed.
#   ./build.sh          build
#   ./build.sh --open   build, then open it
set -euo pipefail
cd "${0:A:h}"

swift build -c release --product OpenBoard
swift build -c release --product openboard-mcp
app=dist/OpenBoard.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources"
bin=$(swift build -c release --show-bin-path)
cp "$bin/OpenBoard" "$app/Contents/MacOS/"
cp "$bin/openboard-mcp" "$app/Contents/Helpers/"
cp Resources/Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
codesign --force --sign - "$app/Contents/Helpers/openboard-mcp"
codesign --force --sign - "$app"
echo "Built $PWD/$app"
[[ "${1:-}" == --open ]] && open "$app" || true
