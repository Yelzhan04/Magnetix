# Облегчённый веб-шаблон движка Magnetix

`magnetix_web_nothreads_release.zip` — шаблон экспорта Web для Godot 4.7.2 (без потоков, release),
собранный из исходников с отключёнными лишними модулями. Его использует пресет «Web»
(`custom_template/release`) и `tools/build_web.sh`.

Размер движка `index.wasm`: 22.2 МБ вместо 39.5 МБ у официального шаблона, в gzip 5.4 МБ вместо 10.1 МБ.

## Что выключено

* модули: всё, кроме `gdscript`, `godot_physics_2d`, `freetype`, `text_server_adv` (нужен арабскому письму), `ogg`, `vorbis`,
  `interactive_music` (полный список — в `custom.py`);
* 3D-физика, 2D/3D-навигация, XR, «продвинутые» GUI-классы (RichTextLabel, TextEdit, Tree, OptionButton,
  SubViewportContainer и др.), minizip, brotli.

3D-графика остаётся: игра рисует трассу в 3D.

**Если в игру добавить узел из выключенного списка, в вебе он не загрузится.**

Картинки: модули WebP и JPG выключены, поэтому в `project.godot` включено
`rendering/textures/lossless_compression/force_png=true` — текстуры «Lossless» хранятся в PNG.
Режим импорта **Lossy** (он хранит WebP) в вебе не загрузится: берите Lossless или VRAM Compressed. Тогда либо обойтись без него,
либо пересобрать шаблон с нужным модулем.

## Как пересобрать (Linux, ~11 минут на 4 ядрах)

```bash
git clone --depth 1 --branch 4.7.2-stable https://github.com/godotengine/godot.git
git clone --depth 1 https://github.com/emscripten-core/emsdk.git
cd emsdk && ./emsdk install 4.0.11 && ./emsdk activate 4.0.11 && source ./emsdk_env.sh && cd ..
pip install scons==4.8.1
cp <репозиторий>/tools/web_template/custom.py godot/
cd godot && scons -j4 platform=web target=template_release lto=full production=yes profile=custom.py
cp bin/godot.web.template_release.wasm32.nothreads.zip <репозиторий>/tools/web_template/magnetix_web_nothreads_release.zip
```

Без этого файла `tools/build_web.sh` сам скачает официальный шаблон (загрузка игры будет дольше).
