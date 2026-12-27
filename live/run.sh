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
swiftc -swift-version 5 -suppress-warnings live/main.swift -o "$RUNNER_TEMP/driver"
swiftc -suppress-warnings live/mode/main.swift -o "$out/mode"
clang -fobjc-arc -framework Cocoa live/second.m -o "$out/second"

# Nobody can click Allow for listening to the keyboard. Without these rights that one check fails and says so.
permissions="/Library/Application Support/com.apple.TCC/TCC.db"
requirement=$(codesign -d -r- /Applications/glowknob.app 2> /dev/null | sed -n 's/^.*designated => //p')
csreq -r="$requirement" -b "$RUNNER_TEMP/requirement"
sudo sqlite3 "$permissions" "insert or replace into access (service, client, client_type, auth_value, auth_reason, auth_version, csreq, indirect_object_identifier, flags) values ('kTCCServiceListenEvent', 'io.github.umpty.glowknob', 0, 2, 4, 1, X'$(xxd -p "$RUNNER_TEMP/requirement" | tr -d '\n')', 'UNUSED', 0)"
sudo killall tccd || true
sleep 1

# The first picture can make the system ask whether pictures are allowed, over everything else. A person clicks Allow.
screencapture -x "$out/first.png"
sleep 3
osascript -e 'tell application "System Events" to tell process "UserNotificationCenter" to click button "Allow" of window 1' || true
sleep 1

status=0
if [ -n "${SOAK:-}" ]; then
  mkdir -p "$out/soak"
  open /Applications/glowknob.app
  sleep 5
  "$RUNNER_TEMP/driver" "$out/soak" "$SOAK" | tee "$out/soak/result.txt"
  exit "${PIPESTATUS[0]}"
fi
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
