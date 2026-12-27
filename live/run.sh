#!/usr/bin/env bash
set -euo pipefail

if [ "${GITHUB_ACTIONS:-}" != true ]; then
  echo "live tests change the display and take over the screen, so they only run on a worker of GitHub" >&2
  exit 2
fi

image=$1
out=$2
mkdir -p "$out"
sw_vers

mount=$(mktemp -d)
hdiutil attach -quiet -nobrowse -mountpoint "$mount" "$image"
cp -R "$mount/glowknob.app" /Applications/
hdiutil detach -quiet "$mount"
codesign --verify --strict /Applications/glowknob.app
lipo -archs /Applications/glowknob.app/Contents/MacOS/glowknob
du -sh /Applications/glowknob.app
swiftc -swift-version 5 -suppress-warnings live/main.swift live/shared.swift -o "$RUNNER_TEMP/driver"
swiftc live/mode/main.swift live/shared.swift -o "$out/mode"

# The first picture can make the system ask whether pictures are allowed, over everything else. A person clicks Allow.
screencapture -x "$out/first.png"
sleep 3
osascript -e 'tell application "System Events" to tell process "UserNotificationCenter" to click button "Allow" of window 1' || true
sleep 1

status=0
for look in light dark; do
  if [ "$look" = dark ]; then
    osascript -e 'tell application "System Events" to tell appearance preferences to set dark mode to true'
    sleep 2
  fi
  mkdir -p "$out/$look"
  open /Applications/glowknob.app
  "$RUNNER_TEMP/driver" "$out/$look" | tee "$out/$look/result.txt" || status=1
done

open /Applications/glowknob.app
sleep 5
process=$(pgrep -x glowknob | head -1)
before=$(ps -o time= -p "$process")
sleep 60
echo "processor time before and after 60 idle seconds: $before $(ps -o time= -p "$process")"
echo "memory: $(footprint "$process" 2> /dev/null | grep -m 1 Footprint || ps -o rss= -p "$process")"
if lsof -nP -a -i -p "$process"; then
  echo "it opened a network connection" >&2
  status=1
fi
exit "$status"
