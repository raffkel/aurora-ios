#!/bin/bash
# Запускает сборку для тестов в симуляторе и снимает каждый экран в обеих темах.
set -euo pipefail
phone="$1"
app=app.aurora.browser
mkdir -p screens

fresh() { # чистая установка: без вкладок и истории прошлой темы
  xcrun simctl uninstall "$phone" "$app" || true
  xcrun simctl install "$phone" build/Build/Products/Debug-iphonesimulator/Aurora.app >> screens/fail.log 2>&1 || echo "== установка не удалась" >> screens/fail.log
}

shoot() { # имя, пауза, параметры запуска
  local name="$1" pause="$2"
  shift 2
  xcrun simctl terminate "$phone" "$app" 2>/dev/null || true
  # Сбой одного снимка не обрывает остальные: причина остаётся в screens/fail.log.
  if ! xcrun simctl launch "$phone" "$app" "$@" > screens/launch.log 2>&1; then
    { echo "== $name: не запустилась"; cat screens/launch.log; } >> screens/fail.log
    return 0
  fi
  sleep "$pause"
  xcrun simctl io "$phone" screenshot "screens/$name.png" >> screens/fail.log 2>&1 || echo "== $name: нет снимка" >> screens/fail.log
}

for theme in dark light; do
  fresh
  shoot "home-$theme" 8 -theme "$theme"
  shoot "edit-$theme" 5 -theme "$theme" -screen edit
  shoot "library-$theme" 5 -theme "$theme" -screen library
  shoot "settings-$theme" 5 -theme "$theme" -screen settings
  shoot "page-$theme" 20 -theme "$theme" -open https://ru.wikipedia.org/
  shoot "search-$theme" 12 -theme "$theme" -open "aurora://search?q=%D0%BA%D0%BE%D1%81%D0%BC%D0%BE%D1%81"
  shoot "videos-$theme" 12 -theme "$theme" -open "aurora://search?q=%D0%BA%D0%BE%D1%81%D0%BC%D0%BE%D1%81&t=videos"
  shoot "news-$theme" 12 -theme "$theme" -open "aurora://search?q=%D0%BA%D0%BE%D1%81%D0%BC%D0%BE%D1%81&t=news"
  shoot "side-$theme" 12 -theme "$theme" -screen side
  shoot "tabs-$theme" 15 -theme "$theme" -screen tabs
  shoot "welcome-$theme" 6 -theme "$theme" -screen welcome
done
shoot splash-dark 1 -theme dark -screen splash
# Просмотр картинки из выдачи.
shoot gallery-dark 16 -theme dark -screen gallery -open "aurora://search?q=%D0%BA%D0%BE%D1%81%D0%BC%D0%BE%D1%81&t=images"
# Загрузка: карточка с ходом, затем просмотр файла.
fresh
shoot download-going 4 -theme dark -open https://github.com/raffkel/aurora-ios/archive/refs/heads/mac.zip
sleep 8
xcrun simctl io "$phone" screenshot screens/download-done.png
shoot opening-dark 2 -theme dark -open https://10.255.255.1/
shoot problem-dark 10 -theme dark -open https://no-such-site.invalid/

# Ролик с анимациями: новая вкладка, полёт в карточку и обратно, листание вкладок, адресная строка.
fresh
xcrun simctl io "$phone" recordVideo --codec h264 --force screens/tour.mp4 &
film=$!
sleep 2
xcrun simctl launch "$phone" "$app" -theme dark
sleep 4
xcrun simctl terminate "$phone" "$app"
xcrun simctl launch "$phone" "$app" -theme dark -screen tour -open https://ru.wikipedia.org/
sleep 21
kill -INT "$film"
wait "$film" || true
