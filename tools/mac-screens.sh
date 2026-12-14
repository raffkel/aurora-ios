#!/bin/bash
# Запускает проверочную сборку для Mac и снимает экраны: снимком окна и снимком всего стола.
set -uo pipefail
app="$1/Contents/MacOS/Aurora"
mkdir -p mac-screens

shoot() { # имя, параметры запуска
  local name="$1"; shift
  "$app" -shot "$PWD/mac-screens/$name.png" "$@" > "mac-screens/$name.log" 2>&1 &
  local pid=$!
  sleep 16
  screencapture -x "mac-screens/$name-desk.png" || true
  if kill -0 "$pid" 2>/dev/null; then echo "$name: работает"; else echo "$name: ПРОГРАММА УПАЛА"; fi
  kill "$pid" 2>/dev/null
  wait "$pid" 2>/dev/null
}

wiki=https://ru.wikipedia.org/
space="aurora://search?q=%D0%BA%D0%BE%D1%81%D0%BC%D0%BE%D1%81"
for theme in dark light; do
  shoot "home-$theme" -clean YES -theme "$theme"
  shoot "page-$theme" -theme "$theme" -open "$wiki"
  shoot "search-$theme" -theme "$theme" -open "$space"
done
shoot type-dark -theme dark -screen type
shoot side-dark -theme dark -screen side
shoot tabs-dark -theme dark -screen tabs
shoot settings-dark -theme dark -screen settings
shoot library-dark -theme dark -screen library
cp "$HOME/Library/Logs/DiagnosticReports/"Aurora*.ips mac-screens/ 2>/dev/null
exit 0
