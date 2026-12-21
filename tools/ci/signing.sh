#!/usr/bin/env bash
# Подготовка ключей подписи. Всё пишется в папку signing/ (она в .gitignore и в git НЕ попадает).
# Нужны openssl и keytool (Java). На Windows подойдёт Git Bash + установленная Java,
# или попросите Claude выполнить это за вас.
#
#   bash tools/ci/signing.sh android   # ключ Android (один раз и навсегда!)
#   bash tools/ci/signing.sh ios-csr   # закрытый ключ + запрос сертификата (CSR) для Apple
#   bash tools/ci/signing.sh ios-p12   # после скачивания .cer и .mobileprovision в signing/ios/
#
# В конце каждой команды печатается, какие значения вставить в секреты GitHub
# (они же сохраняются в signing/*/SECRETS.txt).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
S="$ROOT/signing"
b64() { base64 < "$1" | tr -d '\n\r'; }
rand() { openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 20; }

case "${1:-}" in
  android)
    D="$S/android"; mkdir -p "$D"
    KS="$D/magnetix-release.keystore"
    if [ -f "$KS" ]; then echo "!! $KS уже есть. Не создаю новый: Google Play принимает только обновления с тем же ключом."; exit 1; fi
    PASS="$(rand)"
    keytool -genkeypair -v -keystore "$KS" -storetype PKCS12 -alias magnetix \
      -keyalg RSA -keysize 4096 -validity 10000 \
      -storepass "$PASS" -keypass "$PASS" -dname "CN=Magnetix" >/dev/null 2>&1
    b64 "$KS" > "$D/ANDROID_KEYSTORE_BASE64.txt"
    cat > "$D/SECRETS.txt" <<EOF
Секреты GitHub для Android (Settings → Secrets and variables → Actions → New repository secret):
ANDROID_KEYSTORE_BASE64   = содержимое файла ANDROID_KEYSTORE_BASE64.txt
ANDROID_KEY_ALIAS         = magnetix
ANDROID_KEYSTORE_PASSWORD = $PASS

ВАЖНО: сохраните magnetix-release.keystore и этот пароль в надёжном месте (облако, флешка).
Если их потерять, обновить игру в Google Play будет нельзя.
EOF
    cat "$D/SECRETS.txt"
    ;;
  ios-csr)
    D="$S/ios"; mkdir -p "$D"
    [ -f "$D/magnetix_dist.key" ] || openssl genrsa -out "$D/magnetix_dist.key" 2048 2>/dev/null
    openssl req -new -key "$D/magnetix_dist.key" -out "$D/magnetix_dist.csr" -subj "/CN=Magnetix Distribution/C=KZ"
    echo ">> Готово: $D/magnetix_dist.csr — загрузите его на developer.apple.com (Certificates → + → Apple Distribution)"
    ;;
  ios-p12)
    D="$S/ios"
    CER=$(ls "$D"/*.cer 2>/dev/null | head -1 || true)
    PROF=$(ls "$D"/*.mobileprovision 2>/dev/null | head -1 || true)
    [ -n "$CER" ] || { echo "!! Положите скачанный сертификат (.cer) в $D"; exit 1; }
    [ -f "$D/magnetix_dist.key" ] || { echo "!! Нет magnetix_dist.key — сертификат должен быть выпущен по CSR из ios-csr"; exit 1; }
    openssl x509 -inform DER -in "$CER" -out "$D/dist.pem" 2>/dev/null || openssl x509 -in "$CER" -out "$D/dist.pem"
    # ключ и сертификат должны быть парой
    if [ "$(openssl x509 -noout -modulus -in "$D/dist.pem" | openssl md5)" != "$(openssl rsa -noout -modulus -in "$D/magnetix_dist.key" 2>/dev/null | openssl md5)" ]; then
      echo "!! Сертификат $CER выпущен не по нашему CSR (ключ не подходит)"; exit 1
    fi
    PASS="$(rand)"
    LEGACY=""; openssl pkcs12 -help 2>&1 | grep -q -- -legacy && LEGACY="-legacy"
    openssl pkcs12 -export $LEGACY -inkey "$D/magnetix_dist.key" -in "$D/dist.pem" \
      -name "Magnetix Distribution" -out "$D/magnetix_dist.p12" -passout "pass:$PASS"
    b64 "$D/magnetix_dist.p12" > "$D/IOS_DIST_CERT_P12_BASE64.txt"
    SUBJ=$(openssl x509 -noout -subject -in "$D/dist.pem")
    {
      echo "Сертификат: $SUBJ"
      echo "Действует до: $(openssl x509 -noout -enddate -in "$D/dist.pem" | cut -d= -f2)"
      echo
      echo "Секреты GitHub для iOS:"
      echo "IOS_DIST_CERT_P12_BASE64 = содержимое файла IOS_DIST_CERT_P12_BASE64.txt"
      echo "IOS_DIST_CERT_PASSWORD   = $PASS"
      if [ -n "$PROF" ]; then
        b64 "$PROF" > "$D/IOS_PROFILE_BASE64.txt"
        echo "IOS_PROFILE_BASE64       = содержимое файла IOS_PROFILE_BASE64.txt  ($(basename "$PROF"))"
      else
        echo "IOS_PROFILE_BASE64       = (положите .mobileprovision в $D и запустите ios-p12 ещё раз)"
      fi
    } | tee "$D/SECRETS.txt"
    ;;
  *)
    sed -n '2,12p' "$0"; exit 1 ;;
esac
