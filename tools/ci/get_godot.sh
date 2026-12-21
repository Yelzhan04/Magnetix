#!/usr/bin/env bash
# Скачивает Godot (редактор для командной строки) и нужные шаблоны экспорта.
# Используется сборками GitHub Actions (.github/workflows/android.yml и ios.yml).
#
#   bash tools/ci/get_godot.sh android   # Linux: редактор + шаблоны Android
#   bash tools/ci/get_godot.sh ios       # macOS: редактор + шаблон iOS
#
# Всё складывается в $GODOT_CACHE_DIR (его сохраняет кэш GitHub Actions),
# путь к редактору пишется в $GITHUB_ENV как GODOT_BIN.
set -euo pipefail

TARGET="${1:?android или ios}"
GODOT_VERSION="${GODOT_VERSION:-4.7.2}"
REL="${GODOT_VERSION}-stable"
BASE="https://github.com/godotengine/godot/releases/download/${REL}"
CACHE="${GODOT_CACHE_DIR:-$HOME/.cache/godot-${REL}}"
mkdir -p "$CACHE"

case "$TARGET" in
  android)
    EDITOR_ZIP="Godot_v${REL}_linux.x86_64.zip"
    GODOT_BIN="$CACHE/Godot_v${REL}_linux.x86_64"
    TPL_DIR="$HOME/.local/share/godot/export_templates/${GODOT_VERSION}.stable"
    TPL_FILES=(android_release.apk android_debug.apk android_source.zip version.txt)
    ;;
  ios)
    EDITOR_ZIP="Godot_v${REL}_macos.universal.zip"
    GODOT_BIN="$CACHE/Godot.app/Contents/MacOS/Godot"
    TPL_DIR="$HOME/Library/Application Support/Godot/export_templates/${GODOT_VERSION}.stable"
    TPL_FILES=(ios.zip version.txt)
    ;;
  *) echo "Неизвестная цель: $TARGET"; exit 1 ;;
esac

if [ ! -x "$GODOT_BIN" ]; then
  echo ">> Скачиваю редактор Godot ${REL}"
  curl -fsSL --retry 3 -o "$CACHE/editor.zip" "$BASE/$EDITOR_ZIP"
  unzip -oq "$CACHE/editor.zip" -d "$CACHE" && rm "$CACHE/editor.zip"
  chmod +x "$GODOT_BIN"
fi

# Шаблоны: из кэша, иначе из большого архива (~1.2 ГБ), из которого берём только нужное
mkdir -p "$CACHE/templates"
need=0
for f in "${TPL_FILES[@]}"; do [ -f "$CACHE/templates/$f" ] || need=1; done
if [ "$need" = 1 ]; then
  echo ">> Скачиваю шаблоны экспорта (большой архив, берём только ${TPL_FILES[*]})"
  curl -fsSL --retry 3 -o "$CACHE/tpl.tpz" "$BASE/Godot_v${REL}_export_templates.tpz"
  args=()
  for f in "${TPL_FILES[@]}"; do args+=("templates/$f"); done
  unzip -joq "$CACHE/tpl.tpz" "${args[@]}" -d "$CACHE/templates"
  rm "$CACHE/tpl.tpz"
fi
mkdir -p "$TPL_DIR"
for f in "${TPL_FILES[@]}"; do cp "$CACHE/templates/$f" "$TPL_DIR/"; done

"$GODOT_BIN" --version
if [ -n "${GITHUB_ENV:-}" ]; then echo "GODOT_BIN=$GODOT_BIN" >> "$GITHUB_ENV"; fi
echo ">> Godot готов: $GODOT_BIN"
