#!/bin/bash
# Makes a renamed copy of a built iTerm2.app that can be installed next to a regular iTerm2.
#
# The copy gets its own name, bundle identifier and settings suite (Info.plist key
# iTermDefaultSuiteName, read by main.m), so its preferences, saved windows, Application
# Support folder, sockets and instance lock are all separate from iTerm2's. Automatic
# updates are turned off so it never replaces itself with an official iTerm2 build.
#
# Usage: tools/make_renamed_app.sh [-c configuration] [-n name] [-b bundle-id] [-i]
#   -c  Build configuration whose product to copy (default: Development). Build it first,
#       e.g. with tools/build.sh.
#   -n  App name (default: TomTerminal2). Also used as the settings suite name.
#   -b  Bundle identifier (default: com.tom.<lowercased name>).
#   -i  Also install the result into /Applications, replacing an earlier copy of it.

set -euo pipefail

CONFIG=Development
NAME=TomTerminal2
BUNDLE_ID=
INSTALL=0
while getopts "c:n:b:i" opt; do
    case "$opt" in
        c) CONFIG="$OPTARG" ;;
        n) NAME="$OPTARG" ;;
        b) BUNDLE_ID="$OPTARG" ;;
        i) INSTALL=1 ;;
        *) sed -n '2,16p' "$0"; exit 1 ;;
    esac
done
BUNDLE_ID="${BUNDLE_ID:-com.tom.$(echo "$NAME" | tr '[:upper:]' '[:lower:]')}"

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-$(cd "$PROJECT_DIR" && xcodebuild -scheme iTerm2 -showBuildSettings 2>/dev/null | awk -F ' = ' '/^ *SYMROOT/{print $2; exit}')}"
SRC="$BUILD_DIR/$CONFIG/iTerm2.app"
DEST="$BUILD_DIR/$CONFIG/$NAME.app"
if [ ! -d "$SRC" ]; then
    echo "No build at $SRC. Build the $CONFIG configuration first (tools/build.sh $CONFIG)." >&2
    exit 1
fi

rm -rf "$DEST"
ditto "$SRC" "$DEST"

PLIST="$DEST/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$BUNDLE_ID" "$PLIST"
plutil -replace CFBundleName -string "$NAME" "$PLIST"
plutil -replace CFBundleDisplayName -string "$NAME" "$PLIST"
plutil -replace iTermDefaultSuiteName -string "$NAME" "$PLIST"
plutil -replace SUEnableAutomaticChecks -bool NO "$PLIST"
for key in SUFeedURL SUFeedURLForTesting SUFeedURLForFinal; do
    plutil -remove "$key" "$PLIST" 2>/dev/null || true
done

# Localized InfoPlist.strings override CFBundleName in the menu bar and Dock.
find "$DEST/Contents/Resources" -name InfoPlist.strings -print0 | while IFS= read -r -d '' strings; do
    plutil -convert binary1 "$strings"
    plutil -replace CFBundleName -string "$NAME" "$strings"
    plutil -replace CFBundleDisplayName -string "$NAME" "$strings"
done

# Editing the bundle invalidated its signature. Sign it ad hoc, which is enough to run locally.
codesign --force --deep --sign - "$DEST"
echo "Made $DEST ($BUNDLE_ID, settings suite $NAME)"

if [ "$INSTALL" = 1 ]; then
    TARGET="/Applications/$NAME.app"
    if [ -d "$TARGET" ] && [ "$(defaults read "$TARGET/Contents/Info" CFBundleIdentifier 2>/dev/null)" != "$BUNDLE_ID" ]; then
        echo "$TARGET exists and is not a copy of $BUNDLE_ID. Not replacing it." >&2
        exit 1
    fi
    rm -rf "$TARGET"
    ditto "$DEST" "$TARGET"
    echo "Installed $TARGET"
fi
