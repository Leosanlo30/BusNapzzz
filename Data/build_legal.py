#!/usr/bin/env python3
"""Hace las páginas web de privacidad, términos y soporte a partir de los textos de la app.

    python3 Data/build_legal.py

Lee BusNap/Resources/Legal/*.md y escribe docs/*.html (GitHub Pages).
"""
import html
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "BusNap/Resources/Legal"
OUT = ROOT / "docs"

STYLE = """
:root { color-scheme: light dark; --bg:#fdfbf4; --ink:#14104a; --soft:#4b4a72; --link:#2c46d8; }
@media (prefers-color-scheme: dark) { :root { --bg:#0b1530; --ink:#fdf6e0; --soft:#b9c0e0; --link:#a9b9ff; } }
body { margin:0; background:var(--bg); color:var(--ink); font:1.0625rem/1.6 -apple-system, system-ui, sans-serif; }
main { max-width:40rem; margin:0 auto; padding:3rem 1.25rem 5rem; }
nav { display:flex; flex-wrap:wrap; gap:.25rem 1.25rem; margin-bottom:2.5rem; }
nav a { padding:.5rem 0; }
h1 { font-size:2.1rem; line-height:1.15; margin:0 0 .5rem; }
h2 { font-size:1.25rem; line-height:1.3; margin:2.5rem 0 .5rem; }
h1 + p { color:var(--soft); }
a { color:var(--link); text-underline-offset:.15em; }
li { margin:.35rem 0; }
:focus-visible { outline:3px solid var(--link); outline-offset:3px; }
"""


def inline(text):
    text = html.escape(text, quote=False)
    text = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", text)
    return re.sub(r"\[([^\]]+)\]\(([^)]+)\)", r'<a href="\2">\1</a>', text)


def body(markdown):
    out, in_list = [], False
    for line in filter(None, map(str.strip, markdown.splitlines())):
        if in_list and not line.startswith("- "):
            out.append("</ul>")
            in_list = False
        if line.startswith("## "):
            out.append(f"<h2>{inline(line[3:])}</h2>")
        elif line.startswith("# "):
            out.append(f"<h1>{inline(line[2:])}</h1>")
        elif line.startswith("- "):
            if not in_list:
                out.append("<ul>")
                in_list = True
            out.append(f"<li>{inline(line[2:])}</li>")
        else:
            out.append(f"<p>{inline(line)}</p>")
    return "\n".join(out + (["</ul>"] if in_list else []))


def page(markdown):
    title = markdown.splitlines()[0].lstrip("# ")
    return f"""<!DOCTYPE html>
<html lang="es-MX">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title} · BusNap</title>
<style>{STYLE}</style>
</head>
<body>
<main>
<nav aria-label="BusNap"><a href="index.html">Soporte</a><a href="privacidad.html">Privacidad</a><a href="terminos.html">Términos</a></nav>
{body(markdown)}
</main>
</body>
</html>
"""


OUT.mkdir(exist_ok=True)
for name, target in (("soporte", "index"), ("privacidad", "privacidad"), ("terminos", "terminos")):
    source = (ROOT / "docs" if name == "soporte" else SOURCE) / f"{name}.md"
    (OUT / f"{target}.html").write_text(page(source.read_text()))
(OUT / ".nojekyll").touch()
