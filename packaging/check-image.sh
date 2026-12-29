#!/usr/bin/env bash
set -euo pipefail

image=$1
version=$2
test -f "$image" || { echo "there is no disk image $image" >&2; exit 1; }
mount=$(mktemp -d)
hdiutil attach -quiet -nobrowse -readonly -mountpoint "$mount" "$image"
trap 'hdiutil detach -quiet "$mount"' EXIT
app="$mount/glowknob.app"
test -x "$app/Contents/MacOS/glowknob" || { echo "the disk image has no application" >&2; exit 1; }
codesign --verify --strict "$app"
found=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
test "$found" = "$version" || { echo "the application is version $found, not $version" >&2; exit 1; }
