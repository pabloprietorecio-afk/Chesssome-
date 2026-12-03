"""Páginas de temas tácticos del portal: una por tema (es: /tactica/<tema>/, en: /en/tactics/<theme>/), su índice
(/tactica/ y /en/tactics/), la página 404, robots.txt y el mapa del sitio. Y las «lecciones» (lecciones.py): las
páginas de reglas (/reglas/, /en/rules/) y los tres mates famosos, que van dentro de los temas tácticos pero se
escriben como una lección, con tableros de ejemplo intercalados (datos/lecciones.json, tools/verificar_lecciones.py).

Desde el 2 dic 2026 las portadas (10 idiomas) se retocan directamente sobre la web publicada (repositorio
achessway-web; ver tools/web_i18n en main), así que este módulo también sabe publicar SOLO lo suyo encima de una
copia de esa web, sin tocar las portadas, el vídeo ni la demo:

    python3 portal/build.py --temas /ruta/a/achessway-web

Los textos están en temas.py (los seis primeros temas) y temas_extra.py (el resto, las preguntas frecuentes y el
índice). Los problemas, en datos/problemas.json (tools/verificar_problemas.py)."""
import datetime, html, json, os, re, subprocess

import chess

from contenido import T, PUZZLES
from temas import THEMES as _BASE, PUZZLES_NEW
from temas_extra import NEW_THEMES, ORDER_ALL, GROUPS, SHORT, UI, FAQ, PUZZLES_EXTRA, PUBLISHED, NEW_DATE
from video_tutor import VIDEO, VIDEO_CSS, VIDEO_DATE
from lecciones import PAGES, BOARDS, RULES, MATES, SECTION, UI_EXTRA, SHORT as LESSON_SHORT, LESSON_DATE

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = "https://achessway.com/"
PRIVACY = "https://pabloprietorecio-afk.github.io/AChessWay-Privacy/"
OG_IMAGE = SITE + "assets/img/pc-inicio.jpg"
LOGO = SITE + "assets/img/icono.png"
ANALYTICS = ('<!-- Cloudflare Web Analytics --><script defer src="https://static.cloudflareinsights.com/beacon.min.js" '
             "data-cf-beacon='{\"token\": \"bb1ed8dfe3004b1e8cc539154b15f79d\"}'></script><!-- End Cloudflare Web Analytics -->")
HOME_LANGS = ["es", "en", "fr", "it", "pt", "de", "ru", "ja", "hi", "id"]  # portadas publicadas (tools/web_i18n)
LANGS = ("es", "en")
THEME_DIR = {"es": "tactica", "en": "tactics"}
LOCALE = {"es": "es_ES", "en": "en_US"}
MONTHS = {"es": ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"],
          "en": ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]}
CSS_MARK = "/* ---- temas tácticos: migas, preguntas frecuentes e índice (temas_build.py) ---- */"
CSS = CSS_MARK + """
.top .hub-link { margin-left: auto; font-size: 0.95rem; color: var(--ink-soft); text-decoration: none; white-space: nowrap; }
.top .hub-link:hover, .top .hub-link[aria-current] { color: var(--ink); }
.top .hub-link + .lang { margin-left: 0; }
.crumbs { margin: 0 0 18px; font-size: 0.9rem; color: var(--ink-soft); }
.crumbs a { color: inherit; }
.crumbs .sep { margin: 0 8px; opacity: 0.6; }
main.tema section.band { padding: 56px 0; }
main.tema section.band:first-child { padding-top: 40px; }
main.tema h1 { font-size: clamp(2rem, 4.6vw, 3rem); max-width: 22ch; }
main.tema h2 { font-size: clamp(1.45rem, 2.6vw, 1.9rem); max-width: none; margin-top: 34px; }
main.tema .lead { margin-top: 16px; font-size: 1.2rem; color: var(--ink-soft); max-width: 62ch; }
main.tema .meta { margin-top: 12px; font-size: 0.88rem; color: var(--ink-soft); }
main.tema .prose { max-width: 70ch; }
main.tema .prose p { margin-top: 14px; }
main.tema .prose ul { margin: 12px 0 0; padding-left: 22px; }
main.tema .prose li { margin-top: 6px; }
main.tema .prose .src { font-size: 0.88rem; color: var(--ink-soft); }
main.tema .practice h2 { margin-top: 0; }
main.tema .practice > p { margin: 10px 0 28px; color: var(--ink-soft); max-width: 62ch; }
main.tema .puzzle h3 { font: 700 1.75rem/1.1 "Caveat", cursive; color: var(--orange-deep); letter-spacing: 0; }
.faq h3 { margin-top: 24px; font-size: 1.12rem; line-height: 1.3; }
.faq p { margin-top: 6px; max-width: 70ch; }
main.tema .demo-box { margin-top: 40px; }
main.tema .more { margin-top: 40px; }
main.tema .more h2 { margin-top: 0; }
.theme-links { display: flex; flex-wrap: wrap; gap: 10px; }
main.tema .theme-links { margin-top: 16px; }
.hub-group h2 { margin-top: 44px; }
.hub-list { list-style: none; margin: 16px 0 0; padding: 0; display: grid; gap: 14px; grid-template-columns: repeat(auto-fill, minmax(270px, 1fr)); }
.hub-list a { display: block; height: 100%; padding: 16px 18px; background: #fff; border: 2px solid var(--sky-deep); border-radius: var(--radius-s); text-decoration: none; color: var(--ink); }
.hub-list a:hover, .hub-list a:focus-visible { border-color: var(--ink); color: var(--ink); outline: none; }
.hub-list b { display: block; font-size: 1.1rem; }
.hub-list span { display: block; margin-top: 4px; font-size: 0.95rem; color: var(--ink-soft); }
.notfound { min-height: 60vh; display: grid; align-content: center; gap: 18px; }
main.tema .lesson-boards { margin: 30px 0 38px; }
main.tema .lesson-boards.n1 { grid-template-columns: minmax(0, 520px); }
main.tema .lesson-boards .puzzle .src { text-transform: uppercase; letter-spacing: 0.06em; font-size: 0.74rem; }
main.tema .prose + .prose { margin-top: 0; }
main.tema .cross { margin-top: 16px; }
main.tema .cross a + a { margin-left: 18px; }
.notfound .ctas { display: flex; gap: 14px; flex-wrap: wrap; }
@media (max-width: 520px) { .top .wrap { gap: 14px; } .top .hub-link { font-size: 0.88rem; } main.tema .lead { font-size: 1.1rem; } }
"""+VIDEO_CSS+""""""

e = html.escape
THEMES = {**_BASE, **NEW_THEMES}
# Los mates famosos son lecciones, pero viven entre los temas tácticos (enlaces, índice y mapa del sitio).
for _k in MATES:
    THEMES[_k] = {"lesson": True, "slug": PAGES[_k]["slug"], "es": PAGES[_k]["es"], "en": PAGES[_k]["en"]}
    SHORT[_k] = LESSON_SHORT[_k]
    FAQ[_k] = {l: PAGES[_k][l]["faq"] for l in ("es", "en")}
PUZZLES.update(PUZZLES_NEW)
PUZZLES.update(PUZZLES_EXTRA)
ORDER = ORDER_ALL
assert set(ORDER) == set(THEMES) == set(SHORT) == set(FAQ), "falta un tema en alguna tabla"
assert sorted(k for _, ks in GROUPS for k in ks) == sorted(ORDER), "el índice no reparte bien los temas"


def theme_puzzles(key):
    th = THEMES[key]
    if th.get("lesson"):   # los mates famosos llevan tableros de ejemplo (lecciones.py), no problemas de Lichess
        return []
    return th.get("puzzles") or [th["puzzle"]]


def theme_url(lang, key):
    return ("" if lang == "es" else "en/") + THEME_DIR[lang] + "/" + THEMES[key]["slug"][lang] + "/"


def hub_url(lang):
    return ("" if lang == "es" else "en/") + THEME_DIR[lang] + "/"


def home_url(lang):
    return "" if lang == "es" else "en/"


def published(key):
    return LESSON_DATE if key in PAGES else PUBLISHED.get(key, NEW_DATE)


def video_url(lang):
    return ("" if lang == "es" else "en/") + "tutor/"


def rules_hub_url(lang):
    return ("" if lang == "es" else "en/") + SECTION[lang]["dir"] + "/"


def page_url(lang, key):
    """Dirección de cualquier página con clave: una regla, un mate famoso o un tema táctico."""
    if key in RULES:
        return rules_hub_url(lang) + PAGES[key]["slug"][lang] + "/"
    return theme_url(lang, key)


def long_date(lang, iso):
    y, m, d = (int(x) for x in iso.split("-"))
    return f"{d} de {MONTHS['es'][m - 1]} de {y}" if lang == "es" else f"{MONTHS['en'][m - 1]} {d}, {y}"


def puzzles_data(lang, only=None):
    raw = {p["id"]: p for p in json.load(open(os.path.join(HERE, "datos", "problemas.json"), encoding="utf-8"))}
    out = []
    for pid in (only if only is not None else list(raw)):
        p = raw[pid]
        steps = []
        for s in p["steps"]:
            b = chess.Board(s["fen"])
            b.push_uci(s["uci"])
            steps.append({**s, "also": s["also"] or {}, "after": b.fen()})
        tx = PUZZLES[pid][lang]
        assert len(tx["steps"]) == len(steps), (pid, lang, "un texto por paso")
        out.append({**p, "steps": steps, "text": tx})
    return out


def ui_strings(lang):
    """Lo que necesita app.js en estas páginas: los textos del portal más los propios de los temas."""
    t = {k: v for k, v in T[lang].items() if isinstance(v, str)}
    t["pz_also"] = UI[lang]["pz_also"]
    t.update({k: v for k, v in UI_EXTRA[lang].items() if not k.startswith("k_")})
    return t


def jd(x):
    return json.dumps(x, ensure_ascii=False).replace("</", "<\\/")


def head(lang, title, desc, url, alt, og_type, jsonld, root, robots=None):
    alts = "".join(f'<link rel="alternate" hreflang="{l}" href="{u}">\n' for l, u in alt.items())
    if alt:
        alts += f'<link rel="alternate" hreflang="x-default" href="{alt["es"]}">\n'
    return f"""<!DOCTYPE html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{e(title)}</title>
<meta name="description" content="{e(desc)}">
{f'<meta name="robots" content="{robots}">' + chr(10) if robots else ''}{f'<link rel="canonical" href="{url}">' + chr(10) if url else ''}{alts}<meta property="og:type" content="{og_type}">
<meta property="og:site_name" content="A Chess Way">
{f'<meta property="og:url" content="{url}">' + chr(10) if url else ''}<meta property="og:locale" content="{LOCALE[lang]}">
<meta property="og:title" content="{e(title)}">
<meta property="og:description" content="{e(desc)}">
<meta property="og:image" content="{OG_IMAGE}">
<meta property="og:image:width" content="1600">
<meta property="og:image:height" content="900">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{e(title)}">
<meta name="twitter:description" content="{e(desc)}">
<meta name="twitter:image" content="{OG_IMAGE}">
{f'<script type="application/ld+json">{jd(jsonld)}</script>' + chr(10) if jsonld else ''}<link rel="icon" href="{root}assets/img/icono.png">
<link rel="stylesheet" href="{root}style.css">
</head>
"""


def top(lang, root, other_href, hub_current=False, rules=False):
    u = UI[lang]
    other = "en" if lang == "es" else "es"
    cur = ' aria-current="page"' if hub_current else ""
    hub, name = (rules_hub_url(lang), SECTION[lang]["name"]) if rules else (hub_url(lang), u["hub_name"])
    return f"""<header class="top"><div class="wrap">
  <a class="brand" href="{root}{home_url(lang)}"><img src="{root}assets/img/icono.png" alt="" width="38" height="38"><span>A Chess Way</span></a>
  <a class="hub-link" href="{root}{hub}"{cur}>{e(name)}</a>
  <a class="lang" href="{other_href}" hreflang="{other}" lang="{other}">{e(T[lang]["other_label"])}</a>
</div></header>
"""


def foot(lang):
    t = T[lang]
    return f'<footer><div class="wrap"><p>{e(t["foot"])}</p><a href="{PRIVACY}" rel="noopener">{e(t["privacy"])}</a></div></footer>\n'


def theme_links(lang, root, current=None):
    return " ".join(f'<a class="btn quiet" href="{root}{theme_url(lang, k)}"' + (' aria-current="page"' if k == current else "") + f'>{e(THEMES[k][lang]["name"])}</a>' for k in ORDER)


def crumbs(lang, root, last=None, rules=False):
    u = UI[lang]
    hub, name = (rules_hub_url(lang), SECTION[lang]["name"]) if rules else (hub_url(lang), u["hub_name"])
    sep = '<span class="sep" aria-hidden="true">›</span>'
    parts = [f'<a href="{root}{home_url(lang)}">A Chess Way</a>']
    if last is None:
        parts.append(f'<span aria-current="page">{e(name)}</span>')
    else:
        parts.append(f'<a href="{root}{hub}">{e(name)}</a>')
        parts.append(f'<span aria-current="page">{e(last)}</span>')
    return f'<nav class="crumbs" aria-label="{e(u["crumbs"])}">{sep.join(parts)}</nav>'


def crumbs_ld(lang, last=None, url=None, rules=False):
    u = UI[lang]
    hub, name = (rules_hub_url(lang), SECTION[lang]["name"]) if rules else (hub_url(lang), u["hub_name"])
    items = [{"@type": "ListItem", "position": 1, "name": "A Chess Way", "item": SITE + home_url(lang)},
             {"@type": "ListItem", "position": 2, "name": name, "item": SITE + hub}]
    if last is not None:
        items.append({"@type": "ListItem", "position": 3, "name": last, "item": url})
    return {"@type": "BreadcrumbList", "itemListElement": items}


def publisher():
    return {"@type": "Organization", "name": "A Chess Way", "url": SITE, "logo": {"@type": "ImageObject", "url": LOGO}}


def theme_page(lang, key, today):
    t, u, th = T[lang], UI[lang], THEMES[key]
    x = th[lang]
    root = "../" * (2 if lang == "es" else 3)
    other = "en" if lang == "es" else "es"
    url = SITE + theme_url(lang, key)
    alt = {l: SITE + theme_url(l, key) for l in LANGS}
    pz_list = puzzles_data(lang, theme_puzzles(key))
    data = {"t": ui_strings(lang), "games": [], "assets": root + "assets/", "puzzles": pz_list}
    arts = "\n".join(
        f'<article class="puzzle" data-id="{e(p["id"])}"><header><h3 class="theme">'
        + e(u["pz_n"].replace("{n}", str(i + 1)) if len(pz_list) > 1 else p["text"]["theme"]) + "</h3>"
        f'<a class="src" href="{e(p["game"])}" rel="noopener" target="_blank">{e(t["pz_from"])} · {e(t["pz_game"])}</a></header>'
        f'<div class="acw-board-host"></div><p class="note" aria-live="polite"></p><div class="actions"></div></article>'
        for i, p in enumerate(pz_list))
    ps = lambda xs: "".join(f"<p>{e(v)}</p>" for v in xs)
    lis = "".join(f"<li>{e(v)}</li>" for v in x["spot"])
    src = ""
    if th.get("sources"):
        src = f'<p class="src">{e(u["sources"])}: ' + " ".join(
            f'<a href="{e(s)}" rel="noopener" target="_blank">{e(s.split("/")[2].replace("www.", ""))}</a>' for s in th["sources"]) + "</p>"
    faq = "".join(f"<h3>{e(q)}</h3><p>{e(a)}</p>" for q, a in FAQ[key][lang])
    jsonld = {"@context": "https://schema.org", "@graph": [
        {"@type": "Article", "headline": x["h1"], "description": x["desc"], "inLanguage": lang, "mainEntityOfPage": url,
         "image": OG_IMAGE, "datePublished": published(key), "dateModified": today,
         "author": {"@type": "Person", "name": "Pablo Prieto Recio", "url": SITE}, "publisher": publisher()},
        crumbs_ld(lang, x["name"], url)]}
    updated = ("Actualizado el " if lang == "es" else "Updated ") + long_date(lang, today)
    return head(lang, x["title"], x["desc"], url, alt, "article", jsonld, root) + f"""<body>
{top(lang, root, root + theme_url(other, key))}<main class="tema">
<section class="band"><div class="wrap">
  {crumbs(lang, root, x["name"])}
  <h1>{e(x["h1"])}</h1>
  <p class="lead">{e(x["lead"])}</p>
  <p class="meta">{e(updated)}</p>
  <div class="prose">
  {ps(x["how"])}
  {src}
  <h2>{e(x["spot_h"])}</h2>
  <ul>{lis}</ul>
  <h2>{e(x["mistake_h"])}</h2>
  {ps([x["mistake"]])}
  </div>
</div></section>
<section class="band paper"><div class="wrap practice">
  <h2>{e(u["practice_h"][len(pz_list)])}</h2>
  <p>{e(u["practice_p"])}</p>
  <div class="puzzles">{arts}</div>
</div></section>
<section class="band"><div class="wrap">
  <div class="faq prose">
  <h2 style="margin-top:0">{e(u["faq_h"])}</h2>
  {faq}
  </div>
  <div class="demo-box">
    <div><p>{e(t["demo_p"])}</p></div>
    <a class="store demo" href="/demo/"><b>{e(t["demo_cta"])}</b><small>{e(t["demo_note"])} · 3D</small></a>
  </div>
  <div class="more">
  <h2>{e(u["more_h"])}</h2>
  <p class="theme-links">{theme_links(lang, root, key)}</p>
  <p class="cross"><a href="{root}{hub_url(lang)}">{e(u["all"])}</a><a href="{root}{rules_hub_url(lang)}">{e(SECTION[lang]["name"])}</a></p>
  </div>
</div></section>
</main>
{foot(lang)}<script id="acw-data" type="application/json">{jd(data)}</script>
<script src="{root}app.js"></script>
{ANALYTICS}
</body>
</html>
"""


def hub_page(lang, today):
    t, u = T[lang], UI[lang]
    root = "../" * (1 if lang == "es" else 2)
    other = "en" if lang == "es" else "es"
    url = SITE + hub_url(lang)
    alt = {l: SITE + hub_url(l) for l in LANGS}
    groups = ""
    for names, keys in GROUPS:
        items = "".join(f'<li><a href="{root}{theme_url(lang, k)}"><b>{e(THEMES[k][lang]["name"])}</b><span>{e(SHORT[k][lang])}</span></a></li>' for k in keys)
        groups += f'<div class="hub-group"><h2>{e(names[lang])}</h2><ul class="hub-list">{items}</ul></div>\n'
    jsonld = {"@context": "https://schema.org", "@graph": [
        {"@type": "CollectionPage", "name": u["hub_h1"], "description": u["hub_desc"], "inLanguage": lang, "url": url,
         "dateModified": today, "publisher": publisher(),
         "mainEntity": {"@type": "ItemList", "itemListElement": [
             {"@type": "ListItem", "position": i + 1, "name": THEMES[k][lang]["name"], "url": SITE + theme_url(lang, k)} for i, k in enumerate(ORDER)]}},
        crumbs_ld(lang)]}
    how = "".join(f"<p>{e(v)}</p>" for v in u["hub_how"])
    return head(lang, u["hub_title"], u["hub_desc"], url, alt, "website", jsonld, root) + f"""<body>
{top(lang, root, root + hub_url(other), hub_current=True)}<main class="tema">
<section class="band"><div class="wrap">
  {crumbs(lang, root)}
  <h1>{e(u["hub_h1"])}</h1>
  <p class="lead">{e(u["hub_lead"])}</p>
  {groups}
  <p class="cross" style="margin-top:34px"><a href="{root}{rules_hub_url(lang)}">{e(SECTION[lang]["home_link"])}</a><a href="{root}{video_url(lang)}">{e(VIDEO[lang]["h1"])}</a></p>
</div></section>
<section class="band paper"><div class="wrap">
  <div class="prose">
  <h2 style="margin-top:0">{e(u["hub_how_h"])}</h2>
  {how}
  </div>
  <div class="demo-box">
    <div><p>{e(t["demo_p"])}</p></div>
    <a class="store demo" href="/demo/"><b>{e(t["demo_cta"])}</b><small>{e(t["demo_note"])} · 3D</small></a>
  </div>
</div></section>
</main>
{foot(lang)}{ANALYTICS}
</body>
</html>
"""


def boards_data(lang, ids):
    """Los tableros de una lección con sus textos en `lang`, listos para app.js."""
    raw = {b["id"]: b for b in json.load(open(os.path.join(HERE, "datos", "lecciones.json"), encoding="utf-8"))["boards"]}
    out = []
    for bid in ids:
        b, tx = dict(raw[bid]), BOARDS[bid][lang]
        kind = b["kind"]
        if kind == "explorer":
            if not b["lone"]:
                assert set(tx["to"]) == set(b["moves"]), (bid, lang, "un texto por casilla")
            b["text"] = {"note": tx["note"], "to": tx.get("to", {})}
        elif kind == "stepper":
            assert len(tx["plies"]) == len(b["plies"]), (bid, lang, "un texto por jugada")
            b["text"] = {"intro": tx["intro"], "plies": tx["plies"]}
        elif kind == "drill":
            assert len(tx["steps"]) == len(b["steps"]), (bid, lang, "un texto por paso")
            steps = []
            for st in b["steps"]:
                st = dict(st)
                st["also"] = {u: {"san": a["san"], "after": a["after"], "text": tx["also"][a["key"]]} for u, a in st["also"].items()}
                st["notes"] = {u: tx["notes"][k] for u, k in st["notes"].items()}
                st["traps"] = {u: tx["traps"][k] for u, k in st["traps"].items()}
                steps.append(st)
            b["steps"] = steps
            b["text"] = {"q": tx["q"], "steps": tx["steps"], **({"no": tx["no"]} if tx.get("no") else {})}
        b["h"] = tx["h"]
        b["first"] = tx.get("note") or tx.get("intro") or tx.get("q")
        out.append(b)
    return out


def rich(lang, root, text):
    """Texto con enlaces [[clave|texto]] a otras páginas."""
    return re.sub(r"\[\[([a-z0-9-]+)\|([^\]]+)\]\]", lambda m: f'<a href="{root}{page_url(lang, m.group(1))}">{m.group(2)}</a>', e(text))


def lesson_page(lang, key, today):
    """Una lección: texto y tableros de ejemplo intercalados. Sirve para las reglas y para los mates famosos."""
    t, u, sec, pg = T[lang], UI[lang], SECTION[lang], PAGES[key]
    x = pg[lang]
    rules = key in RULES
    root = "../" * (2 if lang == "es" else 3)
    other = "en" if lang == "es" else "es"
    url = SITE + page_url(lang, key)
    alt = {l: SITE + page_url(l, key) for l in LANGS}
    ids = [b for kind, b in x["body"] if kind == "board"]
    assert ids == [b for kind, b in pg[other]["body"] if kind == "board"], (key, "los dos idiomas llevan los mismos tableros")
    boards = {b["id"]: b for b in boards_data(lang, ids)}
    data = {"t": ui_strings(lang), "games": [], "assets": root + "assets/", "puzzles": [],
            "boards": [{k: v for k, v in b.items() if k not in ("h", "first")} for b in boards.values()]}

    def board(bid):
        b = boards[bid]
        return (f'<article class="puzzle" data-kind="{b["kind"]}" data-id="{e(bid)}"><header><h3 class="theme">{e(b["h"])}</h3>'
                f'<span class="src">{e(UI_EXTRA[lang]["k_" + b["kind"]])}</span></header>'
                f'<div class="acw-board-host"></div><p class="note" aria-live="polite">{e(b["first"])}</p><div class="actions"></div></article>')

    # Los bloques de texto seguidos van juntos; los tableros seguidos, en una rejilla.
    html_body, run, kind_run = "", [], None

    def flush():
        nonlocal html_body, run
        if not run:
            return
        if kind_run == "board":
            html_body += f'  <div class="puzzles lesson-boards n{len(run)}">' + "\n".join(run) + "</div>\n"
        else:
            html_body += '  <div class="prose">\n  ' + "\n  ".join(run) + "\n  </div>\n"
        run = []

    for kind, val in x["body"]:
        k = "board" if kind == "board" else "text"
        if k != kind_run:
            flush()
            kind_run = k
        if kind == "board":
            run.append(board(val))
        elif kind == "h2":
            run.append(f"<h2>{e(val)}</h2>")
        elif kind == "ul":
            run.append("<ul>" + "".join(f"<li>{rich(lang, root, v)}</li>" for v in val) + "</ul>")
        else:
            run.append(f"<p>{rich(lang, root, val)}</p>")
    flush()
    src = ""
    if pg.get("sources"):
        src = f'<p class="src">{e(u["sources"])}: ' + " ".join(
            f'<a href="{e(s)}" rel="noopener" target="_blank">{e(s.split("/")[2].replace("www.", ""))}</a>' for s in pg["sources"]) + "</p>"
    faq = "".join(f"<h3>{e(q)}</h3><p>{rich(lang, root, a)}</p>" for q, a in x["faq"])
    jsonld = {"@context": "https://schema.org", "@graph": [
        {"@type": "Article", "headline": x["h1"], "description": x["desc"], "inLanguage": lang, "mainEntityOfPage": url,
         "image": OG_IMAGE, "datePublished": published(key), "dateModified": today,
         "author": {"@type": "Person", "name": "Pablo Prieto Recio", "url": SITE}, "publisher": publisher()},
        crumbs_ld(lang, x["name"], url, rules=rules)]}
    updated = ("Actualizado el " if lang == "es" else "Updated ") + long_date(lang, today)
    if rules:
        links = " ".join(f'<a class="btn quiet" href="{root}{page_url(lang, k)}"' + (' aria-current="page"' if k == key else "") + f'>{e(PAGES[k][lang]["name"])}</a>' for k in RULES)
        more = (f'<h2>{e(sec["more_h"])}</h2>\n  <p class="theme-links">{links}</p>\n'
                f'  <p class="cross"><a href="{root}{rules_hub_url(lang)}">{e(sec["all"])}</a><a href="{root}{hub_url(lang)}">{e(sec["tactics"])}</a></p>')
    else:
        more = (f'<h2>{e(u["more_h"])}</h2>\n  <p class="theme-links">{theme_links(lang, root, key)}</p>\n'
                f'  <p class="cross"><a href="{root}{hub_url(lang)}">{e(u["all"])}</a><a href="{root}{rules_hub_url(lang)}">{e(sec["name"])}</a></p>')
    return head(lang, x["title"], x["desc"], url, alt, "article", jsonld, root) + f"""<body>
{top(lang, root, root + page_url(other, key), rules=rules)}<main class="tema">
<section class="band"><div class="wrap">
  {crumbs(lang, root, x["name"], rules=rules)}
  <h1>{e(x["h1"])}</h1>
  <p class="lead">{e(x["lead"])}</p>
  <p class="meta">{e(updated)}</p>
{html_body}  {f'<div class="prose">{src}</div>' if src else ''}
</div></section>
<section class="band paper"><div class="wrap">
  <div class="faq prose">
  <h2 style="margin-top:0">{e(u["faq_h"])}</h2>
  {faq}
  </div>
  <div class="demo-box">
    <div><p>{e(t["demo_p"])}</p></div>
    <a class="store demo" href="/demo/"><b>{e(t["demo_cta"])}</b><small>{e(t["demo_note"])} · 3D</small></a>
  </div>
  <div class="more">
  {more}
  </div>
</div></section>
</main>
{foot(lang)}<script id="acw-data" type="application/json">{jd(data)}</script>
<script src="{root}app.js"></script>
{ANALYTICS}
</body>
</html>
"""


def rules_hub_page(lang, today):
    t, sec = T[lang], SECTION[lang]
    root = "../" * (1 if lang == "es" else 2)
    other = "en" if lang == "es" else "es"
    url = SITE + rules_hub_url(lang)
    alt = {l: SITE + rules_hub_url(l) for l in LANGS}
    items = "".join(f'<li><a href="{root}{page_url(lang, k)}"><b>{e(PAGES[k][lang]["name"])}</b><span>{e(LESSON_SHORT[k][lang])}</span></a></li>' for k in RULES)
    jsonld = {"@context": "https://schema.org", "@graph": [
        {"@type": "CollectionPage", "name": sec["h1"], "description": sec["desc"], "inLanguage": lang, "url": url,
         "dateModified": today, "publisher": publisher(),
         "mainEntity": {"@type": "ItemList", "itemListElement": [
             {"@type": "ListItem", "position": i + 1, "name": PAGES[k][lang]["name"], "url": SITE + page_url(lang, k)} for i, k in enumerate(RULES)]}},
        crumbs_ld(lang, rules=True)]}
    how = "".join(f"<p>{e(v)}</p>" for v in sec["how"])
    fide = PAGES["enroque"]["sources"][0]
    return head(lang, sec["title"], sec["desc"], url, alt, "website", jsonld, root) + f"""<body>
{top(lang, root, root + rules_hub_url(other), hub_current=True, rules=True)}<main class="tema">
<section class="band"><div class="wrap">
  {crumbs(lang, root, rules=True)}
  <h1>{e(sec["h1"])}</h1>
  <p class="lead">{e(sec["lead"])}</p>
  <div class="hub-group"><ul class="hub-list">{items}</ul></div>
</div></section>
<section class="band paper"><div class="wrap">
  <div class="prose">
  <h2 style="margin-top:0">{e(sec["how_h"])}</h2>
  {how}
  <p class="src">{e(UI[lang]["sources"])}: <a href="{fide}" rel="noopener" target="_blank">handbook.fide.com</a></p>
  <p class="cross"><a href="{root}{hub_url(lang)}">{e(sec["next"])}</a><a href="{root}{video_url(lang)}">{e(VIDEO[lang]["h1"])}</a></p>
  </div>
  <div class="demo-box">
    <div><p>{e(t["demo_p"])}</p></div>
    <a class="store demo" href="/demo/"><b>{e(t["demo_cta"])}</b><small>{e(t["demo_note"])} · 3D</small></a>
  </div>
</div></section>
</main>
{foot(lang)}{ANALYTICS}
</body>
</html>
"""


def video_page(lang, today):
    """Página dedicada al vídeo del tutor: imagen propia hasta que se pulsa ▶, luego el reproductor de YouTube."""
    v = VIDEO[lang]
    root = "../" * (1 if lang == "es" else 2)
    other = "en" if lang == "es" else "es"
    url = SITE + video_url(lang)
    alt = {l: SITE + video_url(l) for l in LANGS}
    yt = v["yt"]
    jsonld = {"@context": "https://schema.org", "@graph": [
        {"@type": "VideoObject", "name": v["h1"], "description": v["desc"], "inLanguage": lang,
         "thumbnailUrl": [SITE + v["thumb"]], "uploadDate": VIDEO_DATE, "duration": "PT1M42S",
         "embedUrl": f"https://www.youtube-nocookie.com/embed/{yt}", "url": url, "publisher": publisher()},
        {"@type": "BreadcrumbList", "itemListElement": [
            {"@type": "ListItem", "position": 1, "name": "A Chess Way", "item": SITE + home_url(lang)},
            {"@type": "ListItem", "position": 2, "name": v["name"], "item": url}]}]}
    sep = '<span class="sep" aria-hidden="true">›</span>'
    chapters = "".join(f"<li><time>{e(t)}</time> {e(c)}</li>" for t, c in v["chapters"])
    text = "".join(f"<p>{e(x)}</p>" for x in v["text"])
    note = f'<p class="yt-note">{e(v["note"])}</p>' if v.get("note") else ""
    player = (f'<div class="yt-box" data-yt="{yt}"><img src="{root}{v["thumb"]}" alt="{e(v["h1"])}" width="1280" height="720">'
              f'<button type="button" aria-label="{e(v["play"])}"><span class="yt-play">▶ {e(v["play"])}</span></button></div>'
              f'<p class="yt-note">{e(v["consent"])} <a href="https://www.youtube.com/watch?v={yt}" rel="noopener" target="_blank">{e(v["yt_link"])}</a></p>')
    script = ("<script>document.querySelectorAll('.yt-box').forEach(function(b){b.querySelector('button').addEventListener('click',function(){"
              "var f=document.createElement('iframe');f.src='https://www.youtube-nocookie.com/embed/'+b.dataset.yt+'?autoplay=1&rel=0';"
              "f.title=b.querySelector('img').alt;f.allow='autoplay; encrypted-media; picture-in-picture; fullscreen';f.allowFullscreen=true;"
              "b.innerHTML='';b.appendChild(f);});});</script>")
    return head(lang, v["title"], v["desc"], url, alt, "video.other", jsonld, root) + f"""<body>
{top(lang, root, root + video_url(other))}<main class="tema">
<section class="band"><div class="wrap">
  <nav class="crumbs" aria-label="{e(UI[lang]["crumbs"])}"><a href="{root}{home_url(lang)}">A Chess Way</a>{sep}<span aria-current="page">{e(v["name"])}</span></nav>
  <h1>{e(v["h1"])}</h1>
  <p class="lead">{e(v["lead"])}</p>
  {player}
  {note}
  <div class="prose">
  <h2>{e(v["chapters_h"])}</h2>
  <ul class="chapters">{chapters}</ul>
  <h2>{e(v["text_h"])}</h2>
  {text}
  </div>
</div></section>
<section class="band paper"><div class="wrap">
  <div class="prose">
  <h2 style="margin-top:0">{e(v["more_h"])}</h2>
  <p>{e(v["more"])}</p>
  <p class="cross"><a href="{root}{home_url(lang)}">{e(v["home"])}</a><a href="{root}{hub_url(lang)}">{e(v["tactics"])}</a><a href="{root}{rules_hub_url(lang)}">{e(v["rules"])}</a></p>
  </div>
</div></section>
</main>
{foot(lang)}{script}
{ANALYTICS}
</body>
</html>
"""


def not_found_page():
    """404.html de GitHub Pages: se sirve en cualquier ruta, así que todo va con rutas absolutas y en los dos idiomas."""
    es, en = UI["es"], UI["en"]
    blocks = ""
    for lang, u in (("es", es), ("en", en)):
        blocks += f"""  <div lang="{lang}">
    <{'h1' if lang == 'es' else 'h2'}>{e(u["nf_h1"])}</{'h1' if lang == 'es' else 'h2'}>
    <p class="lead">{e(u["nf_p"])}</p>
    <p class="ctas" style="margin-top:18px"><a class="btn" href="/{home_url(lang)}">{e(u["nf_home"])}</a> <a class="btn quiet" href="/{hub_url(lang)}">{e(u["hub_name"])}</a> <a class="btn quiet" href="/demo/">{e(u["nf_demo"])}</a></p>
  </div>
"""
    return head("es", es["nf_title"], es["nf_p"], None, {}, "website", None, "/", robots="noindex") + f"""<body>
<header class="top"><div class="wrap">
  <a class="brand" href="/"><img src="/assets/img/icono.png" alt="" width="38" height="38"><span>A Chess Way</span></a>
</div></header>
<main class="tema">
<section class="band"><div class="wrap notfound">
{blocks}</div></section>
</main>
{foot("es")}{ANALYTICS}
</body>
</html>
"""


def write(path, text):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    old = open(path, encoding="utf-8").read() if os.path.exists(path) else None
    if old != text:
        open(path, "w", encoding="utf-8").write(text)
    return old != text


def write_dated(path, render, today):
    """Escribe una página que lleva su fecha de modificación. Si lo único que cambiaría es la fecha, se deja como
    está: la fecha solo avanza cuando cambia el contenido (así <lastmod> y dateModified dicen la verdad)."""
    if os.path.exists(path):
        old = open(path, encoding="utf-8").read()
        m = re.search(r'"dateModified": "(\d{4}-\d\d-\d\d)"', old)
        if m and render(m.group(1)) == old:
            return False
    return write(path, render(today))


def write_pages(out, today):
    """Escribe las páginas de tema, los índices y la 404 en `out`. Devuelve las rutas (relativas) que han cambiado."""
    changed = []
    for lang in LANGS:
        if write_dated(os.path.join(out, hub_url(lang), "index.html"), lambda d, lang=lang: hub_page(lang, d), today):
            changed.append(hub_url(lang))
        for k in ORDER:
            render = lesson_page if THEMES[k].get("lesson") else theme_page
            if write_dated(os.path.join(out, theme_url(lang, k), "index.html"), lambda d, lang=lang, k=k, render=render: render(lang, k, d), today):
                changed.append(theme_url(lang, k))
        if write_dated(os.path.join(out, rules_hub_url(lang), "index.html"), lambda d, lang=lang: rules_hub_page(lang, d), today):
            changed.append(rules_hub_url(lang))
        for k in RULES:
            if write_dated(os.path.join(out, page_url(lang, k), "index.html"), lambda d, lang=lang, k=k: lesson_page(lang, k, d), today):
                changed.append(page_url(lang, k))
        if write_dated(os.path.join(out, video_url(lang), "index.html"), lambda d, lang=lang: video_page(lang, d), today):
            changed.append(video_url(lang))
    write(os.path.join(out, "404.html"), not_found_page())
    return changed


ROBOTS = "User-agent: *\nAllow: /\nDisallow: /app/\n\nSitemap: https://achessway.com/sitemap.xml\n"


def git_date(repo, path, default):
    """Fecha (AAAA-MM-DD) del último cambio de `path` en el repositorio de la web; `default` si no se puede saber."""
    try:
        d = subprocess.run(["git", "-C", repo, "log", "-1", "--format=%cs", "--", path], capture_output=True, text=True).stdout.strip()
        dirty = subprocess.run(["git", "-C", repo, "status", "--porcelain", "--", path], capture_output=True, text=True).stdout.strip()
        return default if dirty or not d else d
    except OSError:
        return default


def sitemap(dest, today):
    """Mapa del sitio completo: las diez portadas, los índices, los temas, la demo y el cine. <lastmod> sale del
    historial de git de la web publicada (hoy, para lo que cambia en esta publicación)."""
    def url(loc, alts, path):
        a = "".join(f'<xhtml:link rel="alternate" hreflang="{l}" href="{h}"/>' for l, h in alts.items())
        if alts:
            a += f'<xhtml:link rel="alternate" hreflang="x-default" href="{alts["es"]}"/>'
        return f"<url><loc>{loc}</loc><lastmod>{git_date(dest, path, today)}</lastmod>{a}</url>\n"

    home = {l: SITE + ("" if l == "es" else l + "/") for l in HOME_LANGS}
    body = "".join(url(home[l], home, ("" if l == "es" else l + "/") + "index.html") for l in HOME_LANGS)
    hub = {l: SITE + hub_url(l) for l in LANGS}
    body += "".join(url(hub[l], hub, hub_url(l) + "index.html") for l in LANGS)
    for k in ORDER:
        alt = {l: SITE + theme_url(l, k) for l in LANGS}
        body += "".join(url(alt[l], alt, theme_url(l, k) + "index.html") for l in LANGS)
    rhub = {l: SITE + rules_hub_url(l) for l in LANGS}
    body += "".join(url(rhub[l], rhub, rules_hub_url(l) + "index.html") for l in LANGS)
    for k in RULES:
        alt = {l: SITE + page_url(l, k) for l in LANGS}
        body += "".join(url(alt[l], alt, page_url(l, k) + "index.html") for l in LANGS)
    vid = {l: SITE + video_url(l) for l in LANGS}
    body += "".join(url(vid[l], vid, video_url(l) + "index.html") for l in LANGS)
    body += url(SITE + "demo/", {}, "demo/index.html") + url(SITE + "cine/", {}, "cine/index.html")
    return ('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" '
            'xmlns:xhtml="http://www.w3.org/1999/xhtml">\n' + body + "</urlset>\n")


def patch_home(dest, lang):
    """En la portada publicada (es/en), pone todos los temas en el bloque de enlaces y añade el enlace al índice."""
    path = os.path.join(dest, home_url(lang), "index.html")
    s = open(path, encoding="utf-8").read()
    root = "" if lang == "es" else "../"
    block = (f'<p class="theme-links">{theme_links(lang, root)}</p>\n'
             f'  <p class="theme-all" style="margin-top:14px"><a href="{root}{hub_url(lang)}">{e(UI[lang]["all"])}</a> · '
             f'<a href="{root}{rules_hub_url(lang)}">{e(SECTION[lang]["home_link"])}</a></p>')
    new, n = re.subn(r'<p class="theme-links">.*?</p>(\s*<p class="theme-all".*?</p>)?', lambda m: block, s, count=1, flags=re.S)
    assert n == 1, (lang, "no encuentro el bloque de temas en la portada")
    return write(path, new)


def publish_partial(dest):
    """Publica solo lo de este módulo sobre una copia de la web (achessway-web), sin tocar lo demás."""
    assert os.path.exists(os.path.join(dest, "CNAME")) and os.path.exists(os.path.join(dest, "fr", "index.html")), "no parece la web publicada"
    today = datetime.date.today().isoformat()
    changed = write_pages(dest, today)
    # Hoja de estilos: se añade (o se sustituye) el bloque de los temas al final de la publicada.
    css_path = os.path.join(dest, "style.css")
    css = open(css_path, encoding="utf-8").read()
    css = css.split(CSS_MARK)[0].rstrip("\n") + "\n\n" + CSS
    write(css_path, css)
    for lang in LANGS:
        if patch_home(dest, lang):
            changed.append(home_url(lang) or "(portada es)")
    write(os.path.join(dest, "robots.txt"), ROBOTS)
    write(os.path.join(dest, "sitemap.xml"), sitemap(dest, today))
    print("temas publicados en", dest, "| páginas cambiadas:", len(changed))
    return changed
