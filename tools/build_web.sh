#!/usr/bin/env bash
# Сборка веб-версии Magnetix (используется Netlify, можно запускать и локально).
# Скачивает Godot (только при первом запуске) и экспортирует пресет "Web" в build/web/.
# Шаблон движка — облегчённый, из репозитория: tools/web_template/ (как он собран —
# в tools/web_template/README.md). Если его нет, качается официальный шаблон.
# После экспорта index.wasm и index.pck дополнительно сжимаются в *.gz.bin:
# страница (web/shell.html) качает сжатые файлы и распаковывает их сама.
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

CUSTOM_TPL="$ROOT/tools/web_template/magnetix_web_nothreads_release.zip"
if [ -f "$CUSTOM_TPL" ]; then
  echo ">> Облегчённый шаблон движка: $(du -h "$CUSTOM_TPL" | cut -f1)"
elif [ ! -f "$TPL_DIR/web_nothreads_release.zip" ]; then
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
if [ -f "$CUSTOM_TPL" ]; then
  "$GODOT" --headless --path . --export-release "Web" build/web/index.html
else
  # Без своего шаблона — официальный (пресет на время экспорта смотрит на него)
  cp export_presets.cfg build/export_presets.cfg.bak
  sed -i 's|^custom_template/release=.*|custom_template/release=""|' export_presets.cfg
  "$GODOT" --headless --path . --export-release "Web" build/web/index.html || { cp build/export_presets.cfg.bak export_presets.cfg; exit 1; }
  cp build/export_presets.cfg.bak export_presets.cfg
fi

for f in index.html index.js index.wasm index.pck; do
  [ -s "build/web/$f" ] || { echo "!! Нет build/web/$f, экспорт не удался"; exit 1; }
done
echo ">> Сжатие gzip для быстрой загрузки"
cp web/qrcode.js web/i18n.js build/web/
# Страницы документов (ссылки для App Store Connect) — только когда документы действуют
python3 tools/legal_pages.py build/web || echo "!! Страницы документов не собраны (нужен python3)"
for f in index.wasm index.pck; do
  gzip -9 -n -c "build/web/$f" > "build/web/$f.gz.bin"
  echo "   $f: $(du -h "build/web/$f" | cut -f1) -> $(du -h "build/web/$f.gz.bin" | cut -f1)"
done
echo ">> Готово: build/web ($(du -sh build/web | cut -f1))"
