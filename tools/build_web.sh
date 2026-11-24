#!/usr/bin/env bash
# Сборка веб-версии MAGNET RUSH (используется Netlify, можно запускать и локально).
# Скачивает Godot + шаблон экспорта Web (только при первом запуске) и
# экспортирует пресет "Web" в build/web/.
set -euo pipefail

GODOT_VERSION="${GODOT_VERSION:-4.7.2}"
REL="${GODOT_VERSION}-stable"
BASE="https://github.com/godotengine/godot/releases/download/${REL}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CACHE="${GODOT_CACHE_DIR:-$HOME/.cache/godot-${REL}}"
GODOT="$CACHE/Godot_v${REL}_linux.x86_64"
TPL_DIR="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"

mkdir -p "$CACHE" "$TPL_DIR"

if [ ! -x "$GODOT" ]; then
  echo ">> Скачиваю Godot ${REL}"
  curl -fsSL -o "$CACHE/godot.zip" "$BASE/Godot_v${REL}_linux.x86_64.zip"
  unzip -oq "$CACHE/godot.zip" -d "$CACHE" && rm "$CACHE/godot.zip"
  chmod +x "$GODOT"
fi

if [ ! -f "$TPL_DIR/web_nothreads_release.zip" ]; then
  echo ">> Скачиваю шаблоны экспорта (большой файл, ~1.2 ГБ, только web-часть сохраняется)"
  curl -fsSL -o "$CACHE/tpl.tpz" "$BASE/Godot_v${REL}_export_templates.tpz"
  unzip -joq "$CACHE/tpl.tpz" 'templates/web_nothreads_release.zip' 'templates/version.txt' -d "$TPL_DIR"
  rm "$CACHE/tpl.tpz"
fi

cd "$ROOT"
rm -rf build/web && mkdir -p build/web
echo ">> Импорт ресурсов"
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
echo ">> Экспорт Web"
"$GODOT" --headless --path . --export-release "Web" build/web/index.html

for f in index.html index.js index.wasm index.pck; do
  [ -s "build/web/$f" ] || { echo "!! Нет build/web/$f, экспорт не удался"; exit 1; }
done
echo ">> Готово: build/web ($(du -sh build/web | cut -f1))"
