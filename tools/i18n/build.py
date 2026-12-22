#!/usr/bin/env python3
"""Сборка локализации Magnetix.

  python3 tools/i18n/build.py check              проверить CSV и юридические тексты
  python3 tools/i18n/build.py all                проверка + project.godot + тексты веб-страницы
  python3 tools/i18n/build.py fonts --src ПАПКА  собрать шрифты из полных исходников (см. README.md)

Одно место правды: locale/*.csv (игра), web/i18n/web.csv (страница загрузки), locale/languages.json.
"""
import argparse, collections, csv, glob, json, os, re, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
GAME_CSV = sorted(glob.glob(os.path.join(ROOT, "locale", "*.csv")))
WEB_CSV = os.path.join(ROOT, "web", "i18n", "web.csv")
TOKEN = re.compile(r"\{\w+\}|\\n|</?b>")


def languages():
    with open(os.path.join(ROOT, "locale", "languages.json"), encoding="utf-8") as f:
        return json.load(f)["languages"]


def read_csv(path):
    with open(path, encoding="utf-8", newline="") as f:
        rows = list(csv.reader(f))
    return rows[0], [r for r in rows[1:] if r]


def check():
    codes = [l["code"] for l in languages()]
    errors, where = [], {}
    for path in GAME_CSV + [WEB_CSV]:
        name = os.path.relpath(path, ROOT)
        head, rows = read_csv(path)
        if head != ["keys"] + codes:
            errors.append(f"{name}: столбцы {head[1:]} не совпадают с locale/languages.json {codes}")
            continue
        for r in rows:
            key = r[0]
            if key in where:
                errors.append(f"{name}: ключ {key} уже есть в {where[key]}")
            where[key] = name
            if len(r) != len(head):
                errors.append(f"{name}: {key}: {len(r)} столбцов вместо {len(head)}")
                continue
            want = collections.Counter(TOKEN.findall(r[1]))
            for code, text in zip(codes, r[1:]):
                if not text.strip():
                    errors.append(f"{name}: {key}: нет перевода «{code}»")
                elif collections.Counter(TOKEN.findall(text)) != want:
                    errors.append(f"{name}: {key}: в «{code}» другие подстановки, чем в английском")
    errors += check_code(where) + check_legal(codes)
    for e in errors:
        print("ОШИБКА", e)
    print(f"Проверено: {len(where)} ключей × {len(codes)} языков, ошибок {len(errors)}")
    return not errors


def check_code(keys):
    """Каждый ключ из Loc.t("…") есть в таблицах; для составных ("MECH_" + вид) — есть хотя бы один."""
    errors = []
    for path in glob.glob(os.path.join(ROOT, "scripts", "**", "*.gd"), recursive=True):
        with open(path, encoding="utf-8") as f:
            text = f.read()
        for key, tail in re.findall(r'Loc\.t\("([A-Za-z0-9_%]+)"(\s*[+%]?)', text):
            name = os.path.relpath(path, ROOT)
            if tail.strip():
                start = key.split("%")[0]
                if not any(k.startswith(start) for k in keys):
                    errors.append(f"{name}: нет ни одного ключа {start}…")
            elif key not in keys:
                errors.append(f"{name}: нет ключа {key}")
    return errors


def check_legal(codes):
    """Документы есть на всех языках, строение и поля {{…}} совпадают с английским."""
    errors = []
    folder = os.path.join(ROOT, "legal")
    with open(os.path.join(folder, "legal.json"), encoding="utf-8") as f:
        cfg = json.load(f)

    def shape(path):
        with open(path, encoding="utf-8") as f:
            lines = [x.strip() for x in f if x.strip()]
        return [(re.match(r"#+ |- |", x).group(), sorted(re.findall(r"\{\{\w+\}\}", x))) for x in lines]

    for d in cfg["documents"]:
        want = shape(os.path.join(folder, "en", d["id"] + ".md"))
        for _kind, fields in want:
            errors += [f"legal: неизвестное поле {x}" for x in fields if x.strip("{}") not in cfg["fields"]]
        for code in codes:
            path = os.path.join(folder, code, d["id"] + ".md")
            if not os.path.exists(path):
                errors.append(f"legal/{code}/{d['id']}.md: нет файла")
            elif shape(path) != want:
                errors.append(f"legal/{code}/{d['id']}.md: абзацы или поля не совпадают с английским")
    return errors


def write_project():
    """Список переводов в project.godot ([internationalization])."""
    path = os.path.join(ROOT, "project.godot")
    with open(path, encoding="utf-8") as f:
        text = f.read()
    files = [f'"res://locale/{os.path.basename(c)[:-4]}.{l["code"]}.translation"' for c in GAME_CSV for l in languages()]
    line = "locale/translations=PackedStringArray(" + ", ".join(files) + ")"
    # Из-за японского, корейского и китайского в списке Godot кладёт в сборку словари переносов ICU (4,8 МБ).
    # Веб обходится без них (Loc.breakable), поэтому там эти файлы подключает сам Loc.
    web = [f for f in files if not re.search(r"\.(ja|ko|zh_CN)\.", f)]
    line += "\nlocale/translations.web=PackedStringArray(" + ", ".join(web) + ")"
    text = re.sub(r"^locale/translations\.web=.*\n", "", text, flags=re.M)
    if "[internationalization]" not in text:
        text = text.replace("[physics]\n", '[internationalization]\n\nlocale/fallback="en"\n' + line + "\n\n[physics]\n")
    else:
        text = re.sub(r"^locale/translations=.*$", lambda _m: line, text, flags=re.M)
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    print("project.godot:", len(files), "файлов перевода")


def write_web():
    """web/i18n.js: тексты страницы загрузки. Языки и названия берутся из languages.json."""
    head, rows = read_csv(WEB_CSV)
    langs = languages()
    tables = {code: {r[0]: r[i + 1] for r in rows} for i, code in enumerate(head[1:])}
    out = ("// Создано tools/i18n/build.py из web/i18n/web.csv. Руками не править.\n"
           "window.MX_I18N = " + json.dumps({"rtl": [l["code"] for l in langs if l.get("rtl")], "text": tables},
                                              ensure_ascii=False, separators=(",", ":")) + ";\n")
    with open(os.path.join(ROOT, "web", "i18n.js"), "w", encoding="utf-8", newline="\n") as f:
        f.write(out)
    print("web/i18n.js:", len(rows), "строк")


def used_chars(code):
    """Все символы языка: строки игры, названия языков и юридические тексты."""
    chars = set("".join(l["name"] for l in languages()))
    for path in GAME_CSV:
        head, rows = read_csv(path)
        i = head.index(code)
        for r in rows:
            chars |= set(r[i])
    for path in glob.glob(os.path.join(ROOT, "legal", code, "*.md")):
        with open(path, encoding="utf-8") as f:
            chars |= set(f.read())
    return {ord(c) for c in chars if ord(c) >= 32}


LATIN_CYR = (set(range(0x20, 0x7F)) | set(range(0xA0, 0x180)) | set(range(0x218, 0x21C)) | {0x1E9E}
             | set(range(0x400, 0x530)) | set(range(0x2010, 0x2028)) | set(range(0x2030, 0x203B))
             | {0x20AC, 0x20B8, 0x20BD, 0x2264, 0x2265, 0x2116, 0x2122, 0x2190, 0x2191, 0x2192, 0x2193, 0x2212, 0x221E, 0x2248, 0x00D7})
WORLD_FONTS = {"Exo2.ttf": "Exo2.ttf", "Rubik.ttf": "Rubik.ttf", "Pangolin.ttf": "Pangolin-Regular.ttf",
               "RussoOne.ttf": "RussoOne-Regular.ttf"}
SCRIPT_FONTS = {"ja": "NotoSansJP.ttf", "ko": "NotoSansKR.ttf", "zh_CN": "NotoSansSC.ttf", "ar": "Cairo.ttf"}
SCRIPT_WEIGHT = 650


def build_fonts(src):
    from fontTools import subset
    from fontTools.ttLib import TTFont
    from fontTools.ttLib.removeOverlaps import removeOverlaps
    from fontTools.varLib.instancer import instantiateVariableFont
    dst = os.path.join(ROOT, "assets", "fonts")

    def cut(font, chars, feats):
        o = subset.Options()
        o.layout_features = feats
        o.name_IDs = ["*"]
        o.notdef_outline = True
        o.hinting = False
        s = subset.Subsetter(o)
        s.populate(unicodes=chars)
        s.subset(font)

    for a, b in WORLD_FONTS.items():
        f = TTFont(os.path.join(src, a))
        cut(f, LATIN_CYR, ["kern", "mark", "mkmk", "ccmp", "liga", "tnum", "locl"])
        if b.startswith("RussoOne"):  # OFL: «Russo» — защищённое имя, изменённый файл не может его носить
            for rec in list(f["name"].names):
                if rec.nameID in (1, 3, 4, 6, 16):
                    f["name"].setName("MagnetixDisplay" if rec.nameID == 6 else "Magnetix Display", rec.nameID,
                                      rec.platformID, rec.platEncID, rec.langID)
        f.save(os.path.join(dst, b))
        print(b, os.path.getsize(os.path.join(dst, b)) // 1024, "КБ")
    for code, name in SCRIPT_FONTS.items():
        f = TTFont(os.path.join(src, name))
        chars = used_chars(code) | set(range(0x20, 0x7F))
        if code == "ar":  # арабский: весь основной блок, чтобы новые тексты не требовали пересборки
            chars |= set(range(0x600, 0x700)) | set(range(0x200C, 0x2010))
        else:
            chars |= set(range(0x3000, 0x3100)) | set(range(0xFF01, 0xFF60))
        feats = ["*"] if code == "ar" else ["kern", "ccmp", "locl", "mark", "mkmk"]
        cut(f, chars, feats)
        # одна насыщенность: файл вдвое меньше, а в мелком игровом тексте разница не видна
        f = instantiateVariableFont(f, {"wght": SCRIPT_WEIGHT, **({"slnt": 0} if any(x.axisTag == "slnt" for x in f["fvar"].axes) else {})})
        removeOverlaps(f)  # объёмные надписи на трассе (TextMesh) не терпят пересечений контура
        f.save(os.path.join(dst, name))
        print(name, len(f.getBestCmap()), "символов", os.path.getsize(os.path.join(dst, name)) // 1024, "КБ")


def main():
    p = argparse.ArgumentParser()
    p.add_argument("cmd", choices=["check", "all", "fonts"])
    p.add_argument("--src", help="папка с полными шрифтами (Exo2.ttf, Rubik.ttf, NotoSansJP.ttf …)")
    a = p.parse_args()
    if a.cmd == "fonts":
        if not a.src:
            sys.exit("нужен --src")
        build_fonts(a.src)
        return
    ok = check()
    if a.cmd == "all" and ok:
        write_project()
        write_web()
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
