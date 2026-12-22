# Сборка Magnetix для Android и iOS (TestFlight)

Сборки делает **GitHub Actions**: свой Mac не нужен, Xcode есть на машинах GitHub.

| Что | Когда запускается | Что получается |
|---|---|---|
| `.github/workflows/android.yml` | каждый пуш в `main` + вручную | `Magnetix.apk` (ставится на телефон) и `Magnetix.aab` (для Google Play) |
| `.github/workflows/ios.yml` | вручную + пуш тега `v*` | `.ipa`, сразу загружается в TestFlight |
| `.gitlab-ci.yml` (как раньше) | пуш в `main` на GitLab | веб-версия на GitLab Pages |

Идентификатор приложения: **`com.dezn.magnetix`**, название **Magnetix**, версия **1.0.0**
(меняется в Godot: Проект → Экспорт → пресеты Android / iOS). Номер сборки растёт сам.
Иконка: `art/app/icon_1024.png` (+ слои для Android `icon_android_fg.png` / `icon_android_bg.png`).

---

## 1. Репозиторий на GitHub (GitLab и сайт остаются)

1. На github.com → **New repository** → имя `magnet-rush`, **Private**, без README/.gitignore.
2. В папке проекта (Git Bash или терминал):

```bash
git remote add github https://github.com/Yelzhan04/magnet-rush.git
git push github main
```

3. Чтобы один `git push` отправлял сразу и в GitLab (сайт), и в GitHub (сборки):

```bash
git remote set-url --add --push origin https://gitlab.com/aytikkenmbar/magnet-rush.git
git remote set-url --add --push origin https://github.com/Yelzhan04/magnet-rush.git
git remote -v    # у origin должно быть два адреса (push)
```

Минуты: в приватном репозитории бесплатно 2000 мин/мес, но минута на Mac считается за 10,
то есть ≈200 мин Mac. Сборка Android ≈ 8–12 мин, iOS ≈ 15 мин. Поэтому iOS запускается вручную.

Секреты добавляются тут: репозиторий → **Settings → Secrets and variables → Actions → New repository secret**.

---

## 2. Android

### Ключ подписи (один раз и навсегда)
`bash tools/ci/signing.sh android` создаёт `signing/android/` (в git не попадает):
`magnetix-release.keystore`, `ANDROID_KEYSTORE_BASE64.txt`, `SECRETS.txt` с паролем.
**Сохраните keystore и пароль в надёжном месте** — без них обновить игру в Google Play нельзя.

Секреты GitHub:

| Секрет | Значение |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | всё содержимое `ANDROID_KEYSTORE_BASE64.txt` |
| `ANDROID_KEY_ALIAS` | `magnetix` |
| `ANDROID_KEYSTORE_PASSWORD` | пароль из `SECRETS.txt` |

### Где взять файлы
Actions → **Android** → нужный запуск → внизу **Artifacts** → `magnetix-android-N` (zip с APK и AAB).
APK можно отправить на телефон и установить (разрешить «установку из неизвестных источников»).

### Google Play (по желанию)
1. play.google.com/console → создать приложение. **Первый** AAB загрузить руками
   (Тестирование → Внутреннее тестирование → Создать выпуск).
2. Google Cloud → сервисный аккаунт → ключ JSON; в Play Console → Пользователи и разрешения →
   пригласить e-mail сервисного аккаунта с правами на выпуски.
3. Секрет `PLAY_SERVICE_ACCOUNT_JSON` = всё содержимое JSON. Дальше каждый пуш сам выкладывает
   AAB во внутреннее тестирование. Если приложение ещё черновик, добавьте переменную
   (Settings → Variables) `PLAY_RELEASE_STATUS` = `draft`.

---

## 3. iOS → TestFlight

Нужен платный Apple Developer Program. Всё делается в браузере.

1. **Team ID** — developer.apple.com/account → Membership details (10 символов) → секрет `APPLE_TEAM_ID`.
2. **App ID** — developer.apple.com → Certificates, IDs & Profiles → **Identifiers** → `+` →
   App IDs → App → Description `Magnetix`, Bundle ID **Explicit** `com.dezn.magnetix` → Register.
3. **Сертификат Apple Distribution**:
   - `bash tools/ci/signing.sh ios-csr` → файл `signing/ios/magnetix_dist.csr`;
   - **Certificates** → `+` → **Apple Distribution** → загрузить этот `.csr` → Download →
     положить `distribution.cer` в `signing/ios/`.
4. **Профиль** — **Profiles** → `+` → **App Store Connect** → App ID `com.dezn.magnetix` →
   сертификат из п.3 → имя `Magnetix AppStore` → Generate → Download → положить `.mobileprovision`
   в `signing/ios/`.
5. `bash tools/ci/signing.sh ios-p12` → `signing/ios/SECRETS.txt` и файлы с base64:

| Секрет | Значение |
|---|---|
| `IOS_DIST_CERT_P12_BASE64` | содержимое `IOS_DIST_CERT_P12_BASE64.txt` |
| `IOS_DIST_CERT_PASSWORD` | пароль из `SECRETS.txt` |
| `IOS_PROFILE_BASE64` | содержимое `IOS_PROFILE_BASE64.txt` |

6. **Приложение в App Store Connect** — appstoreconnect.apple.com → Apps → `+` → New App →
   iOS, имя (должно быть свободно в App Store, например `Magnetix` или `Magnetix: Magnet Rush`),
   язык, Bundle ID `com.dezn.magnetix`, SKU `magnetix`.
7. **Ключ API для загрузки** — App Store Connect → Users and Access → **Integrations** →
   App Store Connect API → Team Keys → `+` → имя `GitHub CI`, доступ **App Manager** → Generate →
   **Download API Key** (файл `AuthKey_XXXXXXXXXX.p8` скачивается только один раз!).

| Секрет | Значение |
|---|---|
| `ASC_KEY_ID` | Key ID (10 символов, в таблице ключей) |
| `ASC_ISSUER_ID` | Issuer ID (над таблицей ключей) |
| `ASC_KEY_P8` | всё содержимое файла `.p8` (открыть Блокнотом, скопировать вместе со строками BEGIN/END) |

### Запуск
Actions → **iOS → TestFlight** → **Run workflow**. Через ~15 минут сборка загружена,
ещё 5–30 минут Apple её обрабатывает. Потом App Store Connect → приложение → **TestFlight** →
Internal Testing → добавить себя тестировщиком → на iPhone установить приложение **TestFlight** →
там появится Magnetix. Вопрос про шифрование не появится: в сборке стоит
`ITSAppUsesNonExemptEncryption = NO` (игра не использует шифрование).

Сертификат действует 1 год, профиль — тоже: через год повторить пункты 3–5.

### Новая сборка после изменений
1. Закоммитьте изменения и отправьте их в GitHub: `git push github main`.
2. Actions → **iOS → TestFlight** → **Run workflow**. Номер сборки растёт сам (номер запуска).
3. Для новой версии в App Store сначала увеличьте `application/short_version` в `export_presets.cfg`
   (пресет iOS), например `1.0.1`. Для обычных проверок в TestFlight это не нужно.
4. В TestFlight проверьте: иконку на домашнем экране, заставку, первый запуск на языке телефона,
   Настройки → язык и «Документы».

### Иконка
Все размеры делает скрипт: `python3 tools/app_icon.py --src icon.png` (квадрат от 1024 px, нужен Pillow).

---

## Частые ошибки

- **«Нет секрета ...»** — секрет не добавлен или опечатка в имени.
- **«Профиль выпущен для ..., а нужен ...»** — профиль сделан для другого Bundle ID или команды.
- **altool: «bundle version must be higher»** — номер сборки уже был. Добавьте переменную
  `BUILD_NUMBER_OFFSET` (Settings → Variables), например `100`.
- **Машина macos-26 не найдена / старый Xcode** — переменная `IOS_RUNNER` (например `macos-latest`
  или `xcode-27`) меняет машину без правки файлов.
- Логи iOS-сборки (`xcodebuild-*.log`) сохраняются в Artifacts даже при ошибке.
