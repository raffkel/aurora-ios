#!/bin/bash
# Нажимает клавиши и мышь как человек и снимает, что получилось. Экран на GitHub — 1024×768.
set -uo pipefail
app="$1"
mkdir -p mac-screens

keys() { osascript -e "tell application \"System Events\" to $1" || echo "не нажалось: $1"; sleep "${2:-2}"; }
snap() { screencapture -x "mac-screens/touch-$1.png"; pgrep -x Aurora > /dev/null && echo "$1: работает" || echo "$1: НЕ РАБОТАЕТ"; }

open -n "$app" --args -clean YES -theme dark
sleep 6
keys 'keystroke "t" using command down'
keys 'keystroke "example.com"'
snap 1-typing
keys 'key code 36' 6
snap 2-opened
cliclick c:170,52; sleep 2
snap 3-first-tab
cliclick m:380,52; sleep 1
snap 4-hover
keys 'keystroke "w" using command down'
snap 5-closed-tab
cliclick c:134,14; sleep 1
snap 6-file-menu
keys 'key code 53' 1
cliclick dd:800,50 m:800,90 m:800,140 du:800,170; sleep 2
snap 7-moved
keys 'keystroke "," using command down' 3
snap 8-settings
keys 'key code 53'
keys 'keystroke "l" using command down'
snap 9-address
keys 'key code 53'
cliclick c:450,330; sleep 2
snap 9-address-click
keys 'keystroke "https://github.com/raffkel/aurora-ios/archive/refs/heads/mac.zip"'
keys 'key code 36' 3
snap 9-download
sleep 10
snap 9-downloaded
ls -la ~/Downloads
log show --last 1m --info --predicate 'subsystem == "app.aurora.browser"' | tail -5
keys 'keystroke "f" using command down'
snap 10-find
pkill -x Aurora; sleep 2

open -n "$app" --args -theme dark -screen default
sleep 11
snap 11-default
pkill -x Aurora
exit 0
