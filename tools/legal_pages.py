#!/usr/bin/env python3
"""Страницы документов для сайта: legal/<язык>/<id>.md → <папка>/legal/<язык>/<id>.html.

  python3 tools/legal_pages.py build/web            только действующие документы (status final)
  python3 tools/legal_pages.py build/web --draft    и черновики, с пометкой DRAFT (посмотреть у себя)

Ссылка на английскую политику — это Privacy Policy URL для App Store Connect.
"""
import csv, html, json, os, re, sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")


def load(*p):
    with open(os.path.join(ROOT, *p), encoding="utf-8") as f:
        return f.read()


def main():
    out, draft = sys.argv[1], "--draft" in sys.argv
    cfg = json.loads(load("legal", "legal.json"))
    fields = {k: v.strip() for k, v in cfg["fields"].items()}
    final = cfg["status"] == "final" and all(fields.values()) and cfg["effective_date"].strip()
    if not final and not draft:
        print(">> Документы — черновик, на сайт не публикуются (legal/legal.json)")
        return
    langs = json.loads(load("locale", "languages.json"))["languages"]
    ui = {r["keys"]: r for r in csv.DictReader(load("locale", "ui.csv").splitlines())}
    for l in langs:
        code = l["code"]
        t = lambda k: ui[k][code]
        for d in cfg["documents"]:
            text = load("legal", code, d["id"] + ".md")
            for k, v in fields.items():
                text = text.replace("{{%s}}" % k, v or t("LEGAL_BLANK").format(field=t("LEGAL_FIELD_" + k)))
            body, in_list, title = [], False, d["id"]
            for line in text.split("\n"):
                s = html.escape(line.strip(), quote=False)
                if in_list and not s.startswith("- "):
                    body.append("</ul>")
                    in_list = False
                if s.startswith("## "):
                    body.append(f"<h2>{s[3:]}</h2>")
                elif s.startswith("# "):
                    title = s[2:]
                    body.append(f"<h1>{title}</h1>")
                    note = t("LEGAL_VERSION").format(v=d["version"])
                    if final:
                        note += " · " + t("LEGAL_EFFECTIVE").format(date=cfg["effective_date"])
                        if code != cfg["source_language"] and code not in cfg["reviewed_languages"]:
                            note += "<br>" + html.escape(t("LEGAL_DRAFT_TRANSLATION"))
                    else:
                        note += "<br><b>DRAFT</b> · " + html.escape(t("LEGAL_DRAFT"))
                    body.append(f'<p class="note">{note}</p>')
                elif s.startswith("- "):
                    if not in_list:
                        body.append("<ul>")
                        in_list = True
                    body.append(f"<li>{s[2:]}</li>")
                elif s:
                    body.append(f"<p>{s}</p>")
            if in_list:
                body.append("</ul>")
            links = " · ".join(f'<a href="../{x["code"]}/{d["id"]}.html" lang="{x["code"].replace("_", "-")}">{x["name"]}</a>' for x in langs)
            page = f"""<!DOCTYPE html>
<html lang="{code.replace('_', '-')}" dir="{'rtl' if l.get('rtl') else 'ltr'}">
<head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} — Magnetix</title>
<style>body{{max-width:44rem;margin:0 auto;padding:2rem 1.25rem 4rem;font:1rem/1.6 system-ui,sans-serif;color:#1b2030;background:#fff}}
h1{{line-height:1.2}}h2{{margin-top:2rem;font-size:1.2rem}}.note{{color:#5a6275}}nav{{margin-top:3rem;font-size:.9rem}}a{{color:#2452c7}}</style></head>
<body>
{chr(10).join(body)}
<nav>{links}</nav>
</body></html>
"""
            folder = os.path.join(out, "legal", code)
            os.makedirs(folder, exist_ok=True)
            with open(os.path.join(folder, d["id"] + ".html"), "w", encoding="utf-8", newline="\n") as f:
                f.write(page)
    print(">> Страницы документов:", len(langs) * len(cfg["documents"]))


main()
