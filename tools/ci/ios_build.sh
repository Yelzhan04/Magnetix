#!/usr/bin/env bash
# Сборка iOS на macOS (GitHub Actions): Godot → проект Xcode → архив → .ipa → TestFlight.
# Вызывается из .github/workflows/ios.yml, все ключи приходят через переменные окружения:
#   GODOT_BIN               путь к Godot (ставит tools/ci/get_godot.sh ios)
#   APPLE_TEAM_ID           Team ID (10 символов, developer.apple.com → Membership)
#   IOS_P12_BASE64          сертификат Apple Distribution (.p12) в base64
#   IOS_P12_PASSWORD        пароль от .p12
#   IOS_PROFILE_BASE64      профиль App Store (.mobileprovision) в base64
#   ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8   ключ App Store Connect API (для загрузки)
#   BUILD_NUMBER            номер сборки (CFBundleVersion), должен расти
#   UPLOAD=1                загрузить в TestFlight (по умолчанию 1)
set -euo pipefail

: "${GODOT_BIN:?}" "${APPLE_TEAM_ID:?}" "${IOS_P12_BASE64:?}" "${IOS_P12_PASSWORD:?}" "${IOS_PROFILE_BASE64:?}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
UPLOAD="${UPLOAD:-1}"
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$ROOT/build/ios"
TMP="${RUNNER_TEMP:-/tmp}/magnetix-ios"
rm -rf "$TMP" "$OUT" && mkdir -p "$TMP" "$OUT"
cd "$ROOT"

BUNDLE_ID=$(sed -n 's/^application\/bundle_identifier="\(.*\)"/\1/p' export_presets.cfg)
SHORT_VERSION=$(sed -n 's/^application\/short_version="\(.*\)"/\1/p' export_presets.cfg)
echo ">> $BUNDLE_ID $SHORT_VERSION ($BUILD_NUMBER)"

# 1. Подпись: временная связка ключей с сертификатом + профиль
echo ">> Сертификат и профиль"
# Секреты, вставленные из Блокнота, бывают с пробелами / переводами строк по краям — убираем
IOS_P12_PASSWORD="$(printf '%s' "$IOS_P12_PASSWORD" | tr -d '\r\n' | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
case "$IOS_P12_PASSWORD" in *=*) IOS_P12_PASSWORD="${IOS_P12_PASSWORD##*= }";; esac
IOS_P12_BASE64="$(printf '%s' "$IOS_P12_BASE64" | tr -d ' \r\n')"
IOS_PROFILE_BASE64="$(printf '%s' "$IOS_PROFILE_BASE64" | tr -d ' \r\n')"
echo "   пароль .p12: ${#IOS_P12_PASSWORD} символов (в SECRETS.txt — 20)"
KEYCHAIN="$TMP/build.keychain-db"
KEYCHAIN_PASS="$(uuidgen)"
echo "$IOS_P12_BASE64" | base64 --decode > "$TMP/dist.p12"
security create-keychain -p "$KEYCHAIN_PASS" "$KEYCHAIN"
security set-keychain-settings -lut 21600 "$KEYCHAIN"
security unlock-keychain -p "$KEYCHAIN_PASS" "$KEYCHAIN"
if ! security import "$TMP/dist.p12" -P "$IOS_P12_PASSWORD" -A -t cert -f pkcs12 -k "$KEYCHAIN"; then
  echo "!! Неверный пароль IOS_DIST_CERT_PASSWORD (или IOS_DIST_CERT_P12_BASE64 скопирован не целиком: $(wc -c < "$TMP/dist.p12") байт, должно быть 3208)"
  exit 1
fi
security set-key-partition-list -S apple-tool:,apple: -s -k "$KEYCHAIN_PASS" "$KEYCHAIN" >/dev/null
security list-keychains -d user -s "$KEYCHAIN" $(security list-keychains -d user | tr -d '"')
SIGN_ID=$(security find-identity -v -p codesigning "$KEYCHAIN" | sed -n 's/.*"\(Apple Distribution[^"]*\)".*/\1/p' | head -1)
SIGN_ID="${SIGN_ID:-$(security find-identity -v -p codesigning "$KEYCHAIN" | sed -n 's/.*"\(iPhone Distribution[^"]*\)".*/\1/p' | head -1)}"
[ -n "$SIGN_ID" ] || { echo "!! В .p12 нет сертификата Apple Distribution"; security find-identity -v "$KEYCHAIN"; exit 1; }
echo "   сертификат: $SIGN_ID"

echo "$IOS_PROFILE_BASE64" | base64 --decode > "$TMP/profile.mobileprovision"
security cms -D -i "$TMP/profile.mobileprovision" > "$TMP/profile.plist"
PROFILE_UUID=$(/usr/libexec/PlistBuddy -c "Print UUID" "$TMP/profile.plist")
PROFILE_NAME=$(/usr/libexec/PlistBuddy -c "Print Name" "$TMP/profile.plist")
PROFILE_APPID=$(/usr/libexec/PlistBuddy -c "Print Entitlements:application-identifier" "$TMP/profile.plist")
echo "   профиль: $PROFILE_NAME ($PROFILE_UUID) для $PROFILE_APPID"
if [ "$PROFILE_APPID" != "$APPLE_TEAM_ID.$BUNDLE_ID" ]; then
  echo "!! Профиль выпущен для $PROFILE_APPID, а нужен $APPLE_TEAM_ID.$BUNDLE_ID"; exit 1
fi
for d in "$HOME/Library/MobileDevice/Provisioning Profiles" "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"; do
  mkdir -p "$d" && cp "$TMP/profile.mobileprovision" "$d/$PROFILE_UUID.mobileprovision"
done

# 2. Godot → проект Xcode (только проект, .ipa собираем сами)
echo ">> Экспорт из Godot"
cp export_presets.cfg "$TMP/export_presets.cfg.bak"
trap 'cp "$TMP/export_presets.cfg.bak" "$ROOT/export_presets.cfg" 2>/dev/null || true' EXIT
sed -i '' \
  -e "s|^application/app_store_team_id=.*|application/app_store_team_id=\"$APPLE_TEAM_ID\"|" \
  -e "s|^application/version=.*|application/version=\"$BUILD_NUMBER\"|" \
  -e "s|^application/export_project_only=.*|application/export_project_only=true|" \
  -e "s|^application/code_sign_identity_release=.*|application/code_sign_identity_release=\"$SIGN_ID\"|" \
  -e "s|^application/provisioning_profile_uuid_release=.*|application/provisioning_profile_uuid_release=\"$PROFILE_UUID\"|" \
  -e "s|^application/provisioning_profile_specifier_release=.*|application/provisioning_profile_specifier_release=\"$PROFILE_NAME\"|" \
  export_presets.cfg
mkdir -p build && touch build/.gdignore
"$GODOT_BIN" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT_BIN" --headless --path . --export-release "iOS" "$OUT/Magnetix.ipa"
[ -d "$OUT/Magnetix.xcodeproj" ] || { echo "!! Godot не создал проект Xcode"; exit 1; }
# Камеру, микрофон и фото игра не использует: пустые пояснения Godot из Info.plist убираем
PLIST="$OUT/Magnetix/Magnetix-Info.plist"
for k in NSCameraUsageDescription NSMicrophoneUsageDescription NSPhotoLibraryUsageDescription; do
  if [ -z "$(/usr/libexec/PlistBuddy -c "Print :$k" "$PLIST" 2>/dev/null)" ]; then
    /usr/libexec/PlistBuddy -c "Delete :$k" "$PLIST" 2>/dev/null || true
  fi
done
# Упрощённый китайский у Apple называется zh-Hans (Godot пишет zh_CN)
if [ -d "$OUT/Magnetix/zh_CN.lproj" ]; then
  mv "$OUT/Magnetix/zh_CN.lproj" "$OUT/Magnetix/zh-Hans.lproj"
  sed -i '' -e 's|name = zh_CN;|name = "zh-Hans";|; s|path = zh_CN.lproj/|path = "zh-Hans.lproj/|; s|\("zh-Hans.lproj/InfoPlist.strings\);|\1";|' "$OUT/Magnetix.xcodeproj/project.pbxproj"
fi

# 3. Архив с ручной подписью (сертификат + профиль из секретов)
echo ">> xcodebuild archive"
xcodebuild -version
xcodebuild archive \
  -project "$OUT/Magnetix.xcodeproj" \
  -scheme Magnetix \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$OUT/Magnetix.xcarchive" \
  OTHER_CODE_SIGN_FLAGS="--keychain $KEYCHAIN" \
  CODE_SIGN_STYLE=Manual \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
  CODE_SIGN_IDENTITY="$SIGN_ID" \
  PROVISIONING_PROFILE_SPECIFIER="$PROFILE_NAME" \
  PROVISIONING_PROFILE="$PROFILE_UUID" \
  CURRENT_PROJECT_VERSION="$BUILD_NUMBER" \
  MARKETING_VERSION="$SHORT_VERSION" \
  | tee "$OUT/xcodebuild-archive.log" | grep -E "error:|warning: .*sign|\*\* ARCHIVE" || true
[ -d "$OUT/Magnetix.xcarchive" ] || { echo "!! Архив не собран, хвост лога:"; tail -60 "$OUT/xcodebuild-archive.log"; exit 1; }

# 4. Архив → .ipa для App Store Connect
echo ">> xcodebuild -exportArchive"
cat > "$TMP/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>export</string>
  <key>teamID</key><string>$APPLE_TEAM_ID</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>$SIGN_ID</string>
  <key>provisioningProfiles</key>
  <dict><key>$BUNDLE_ID</key><string>$PROFILE_NAME</string></dict>
  <key>uploadSymbols</key><true/>
  <key>manageAppVersionAndBuildNumber</key><false/>
</dict>
</plist>
EOF
xcodebuild -exportArchive \
  -archivePath "$OUT/Magnetix.xcarchive" \
  -exportOptionsPlist "$TMP/ExportOptions.plist" \
  -exportPath "$OUT/ipa" \
  | tee "$OUT/xcodebuild-export.log" | grep -E "error|EXPORT" || true
IPA=$(ls "$OUT"/ipa/*.ipa 2>/dev/null | head -1 || true)
[ -n "$IPA" ] || { echo "!! .ipa не создан, хвост лога:"; tail -60 "$OUT/xcodebuild-export.log"; exit 1; }
echo "   $IPA ($(du -h "$IPA" | cut -f1))"

# 5. Загрузка в App Store Connect → TestFlight
if [ "$UPLOAD" = "1" ]; then
  : "${ASC_KEY_ID:?}" "${ASC_ISSUER_ID:?}" "${ASC_KEY_P8:?}"
  echo ">> Загрузка в TestFlight"
  mkdir -p "$HOME/.appstoreconnect/private_keys"
  printf '%s\n' "$ASC_KEY_P8" > "$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8"
  xcrun altool --upload-app -f "$IPA" -t ios --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" --output-format normal
  echo ">> Загружено. Сборка появится в App Store Connect → TestFlight через 5–30 минут (обработка Apple)."
else
  echo ">> Загрузка пропущена (UPLOAD=0)"
fi
