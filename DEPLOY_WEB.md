# MAGNET RUSH: веб-версия на Netlify с автодеплоем из GitLab

Каждый `git push` в GitLab → Netlify сам собирает игру через Godot и выкладывает новую версию по ссылке вида `https://magnet-rush.netlify.app`.

## Что уже лежит в проекте

| Файл | Зачем |
|---|---|
| `export_presets.cfg` | пресет экспорта **Web** (Godot 4.7.2, без потоков, поэтому работает везде, включая iPhone) |
| `tools/build_web.sh` | скачивает Godot и web-шаблон, экспортирует игру в `build/web/` |
| `netlify.toml` | говорит Netlify, какую команду запускать и какую папку публиковать |
| `.gitignore` | `build/` и `.godot/` в git не попадают, `export_presets.cfg` теперь попадает |

Собранный билд в git класть не нужно: Netlify собирает сам.

## Шаг 1. Залить проект в GitLab

1. На gitlab.com: **New project → Create blank project**, имя `magnet-rush`, без README.
2. В папке `MAGNET_RUSH` на компьютере:
   ```bash
   git init -b main
   git add .
   git commit -m "Magnet Rush"
   git remote add origin https://gitlab.com/<твой-логин>/magnet-rush.git
   git push -u origin main
   ```
   Проверь, что в репозитории есть `netlify.toml`, `export_presets.cfg` и `tools/build_web.sh`.

## Шаг 2. Подключить Netlify

1. Зайди на app.netlify.com (можно войти прямо через GitLab).
2. **Add new site → Import an existing project → GitLab**, разреши доступ, выбери `magnet-rush`.
3. Настройки сборки подтянутся из `netlify.toml` сами (команда `bash tools/build_web.sh`, папка `build/web`). Ничего не меняй, жми **Deploy**.
4. Первая сборка идёт 2–4 минуты (Godot скачивается каждый раз). В логе в конце будет `>> Готово: build/web`.
5. **Site configuration → Change site name** → например `magnet-rush`. Ссылка станет `https://magnet-rush.netlify.app`.

## Шаг 3. Дальше всё автоматически

- Пуш в `main` → новая версия на сайте через пару минут.
- Merge request в GitLab → Netlify делает отдельную превью-ссылку (Deploy Preview), можно проверить до слияния.
- Если сборка упала, сайт остаётся на прошлой рабочей версии. Лог: **Deploys → нужный деплой**.

## Собрать веб-версию локально (по желанию)

Linux / macOS / WSL:
```bash
bash tools/build_web.sh
python3 -m http.server 8000 -d build/web
```
Открыть http://localhost:8000. Через `file://` игра не запустится, нужен сервер.

Из редактора Godot тоже можно: **Project → Export → Web → Export Project** в `build/web/index.html` (нужны шаблоны экспорта 4.7.2).

## Что важно знать

- Версия Godot задана в `tools/build_web.sh` (`GODOT_VERSION=4.7.2`). Если обновишь движок, поменяй и там (или переменную `GODOT_VERSION` в Netlify → Environment variables).
- Звук в браузере включается после первого тапа, это ограничение браузеров.
- Сохранения (монеты, звёзды, скины) хранятся в браузере игрока.
- Размер загрузки около 12 МБ в сжатом виде (движок ~10 МБ + игра ~2 МБ).
- Бесплатного тарифа Netlify хватает: одна сборка занимает 2–4 минуты.
