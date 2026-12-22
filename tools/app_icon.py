#!/usr/bin/env python3
"""Все размеры иконки приложения из одного исходника (квадрат, от 1024 px).

  python3 tools/app_icon.py --src icon.png [--preview preview.png]

Создаёт в art/app/:
  icon_1024.png       iOS и App Store: 1024×1024, RGB без прозрачности и без скругления (его делает iOS);
                      остальные размеры iOS Godot готовит из него сам при экспорте
  icon_256.png        config/icon проекта: окно на ПК, значок сайта
  icon_android_bg.png фон адаптивной иконки Android 432×432: рисунок целиком, поля продолжены
  icon_android_fg.png передний слой: пустой (рисунок цельный, делить его на слои нельзя)
  splash.png          заставка запуска: иконка со скруглёнными углами
"""
import argparse, os
from PIL import Image, ImageDraw, ImageFilter, ImageOps

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "art", "app")
EDGE = 8 / 4096        # у исходника по краю светлая кайма в несколько пикселей — срезаем
ANDROID_ART = 0.74     # доля холста под рисунок: маски телефонов показывают центральные 61–67 %


def rounded(im, size, r=0.2237):
    im = im.resize((size, size), Image.LANCZOS).convert("RGBA")
    m = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, size * 4 - 1, size * 4 - 1), int(size * 4 * r), fill=255)
    im.putalpha(m.resize((size, size), Image.LANCZOS))
    return im


def android_bg(im, size=432):
    a = round(size * ANDROID_ART)
    pad = (size - a) // 2 + 1
    art = im.resize((a, a), Image.LANCZOS)
    big = Image.new("RGB", (a * 3, a * 3))   # зеркальное продолжение краёв
    for i in range(3):
        for j in range(3):
            t = art
            if i != 1:
                t = ImageOps.mirror(t)
            if j != 1:
                t = ImageOps.flip(t)
            big.paste(t, (i * a, j * a))
    base = big.crop((a - pad, a - pad, a - pad + size, a - pad + size))
    soft = base.filter(ImageFilter.GaussianBlur(size / 40))
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).rectangle((pad + 6, pad + 6, pad + a - 7, pad + a - 7), fill=255)
    return Image.composite(base, soft, m.filter(ImageFilter.GaussianBlur(5)))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--src", required=True)
    p.add_argument("--preview")
    a = p.parse_args()
    im = Image.open(a.src).convert("RGB")
    w, h = im.size
    assert w == h and w >= 1024, f"нужен квадрат от 1024 px, а здесь {w}×{h}"
    e = round(w * EDGE)
    im = im.crop((e, e, w - e, h - e))
    save = lambda i, n: i.save(os.path.join(OUT, n), optimize=True)
    save(im.resize((1024, 1024), Image.LANCZOS), "icon_1024.png")
    save(im.resize((256, 256), Image.LANCZOS), "icon_256.png")
    bg = android_bg(im)
    save(bg, "icon_android_bg.png")
    save(Image.new("RGBA", (432, 432), (0, 0, 0, 0)), "icon_android_fg.png")
    save(rounded(im, 384), "splash.png")
    if a.preview:
        sheet = Image.new("RGB", (1100, 460), (235, 236, 240))
        x = 20
        for s in (180, 120, 87, 80, 60, 40, 29):
            t = rounded(im, s)
            sheet.paste(t, (x, 20), t)
            x += s + 20
        x = 20
        vis = bg.crop((72, 72, 360, 360)).resize((200, 200), Image.LANCZOS)
        for r in (0.5, 0.3, 0.12):
            t = rounded(vis, 200, r)
            sheet.paste(t, (x, 230), t)
            x += 220
        sheet.save(a.preview)


main()
