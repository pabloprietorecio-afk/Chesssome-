#!/usr/bin/env python3
"""Genera el portal estático de A Chess Way en portal/out/ (español en la raíz, inglés en /en/).
Uso: python3 portal/build.py  (necesita python-chess solo para la posición final de cada partida)."""
import html, json, os, shutil, sys
import chess

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from contenido import T, HISTORY, GAMES, LINKS, PUZZLES, PLAY_URL, CINE_URL  # noqa: E402
from temas import THEMES, ORDER, PUZZLES_NEW  # noqa: E402

PUZZLES.update(PUZZLES_NEW)
HOME_PUZZLES = ["b7Hv2", "Zj9jV"]
THEME_DIR = {"es": "tactica", "en": "tactics"}
THEME_LABEL = {"es": ["Temas tácticos", "Explicados con un problema real de partida."], "en": ["Tactical themes", "Each explained with a real-game puzzle."]}

OUT = os.path.join(HERE, "out")
PRIVACY = "https://pabloprietorecio-afk.github.io/AChessWay-Privacy/"
SITE = "https://achessway.com/"
INDEXNOW_KEY = "c03760765f9e4a98bb8547db6158690a"  # clave pública de IndexNow (Bing y otros); el archivo <clave>.txt la verifica
OG_IMAGE = SITE + "assets/img/pc-inicio.jpg"
e = html.escape


def games_data(lang):
    raw = json.load(open(os.path.join(HERE, "datos", "partidas.json"), encoding="utf-8"))
    out = []
    for g in sorted(raw, key=lambda x: x["year"]):
        b = chess.Board()
        for p in g["plies"]:
            b.push_uci(p["uci"])
        meta = GAMES[g["id"]]
        out.append({
            "id": g["id"], "year": g["year"], "plies": [{"san": p["san"], "uci": p["uci"], "fen": p["fen"]} for p in g["plies"]],
            "final_fen": b.fen(), "asks": g["asks"], "sources": meta["sources"], "text": meta[lang],
            "ply_owner": [g["white"] if i % 2 == 0 else g["black"] for i in range(len(g["plies"]))],
        })
    return out


def theme_url(lang, key):
    return ("" if lang == "es" else "en/") + THEME_DIR[lang] + "/" + THEMES[key]["slug"][lang] + "/"


def puzzles_data(lang, only=None):
    raw = json.load(open(os.path.join(HERE, "datos", "problemas.json"), encoding="utf-8"))
    out = []
    for p in raw:
        if only is not None and p["id"] not in only:
            continue
        steps = []
        for s in p["steps"]:
            b = chess.Board(s["fen"])
            b.push_uci(s["uci"])
            steps.append({**s, "after": b.fen()})
        out.append({**p, "steps": steps, "text": PUZZLES[p["id"]][lang]})
    return out


def theme_links(lang, root, current=None):
    return " ".join(f'<a class="btn quiet" href="{root}{theme_url(lang, k)}"' + (' aria-current="page"' if k == current else "") + f'>{e(THEMES[k][lang]["name"])}</a>' for k in ORDER)


def theme_page(lang, key):
    t = T[lang]
    th = THEMES[key]
    x = th[lang]
    depth = 2 if lang == "es" else 3
    root = "../" * depth
    a = root + "assets/"
    other = "en" if lang == "es" else "es"
    url = SITE + theme_url(lang, key)
    url_other = SITE + theme_url(other, key)
    url_es, url_en = (url, url_other) if lang == "es" else (url_other, url)
    pz_list = puzzles_data(lang, [th["puzzle"]])
    data = {"t": {k: v for k, v in t.items() if isinstance(v, str)}, "games": [], "assets": a, "puzzles": pz_list}
    p = pz_list[0]
    art = (f'<article class="puzzle" data-id="{e(p["id"])}"><header><span class="theme">{e(p["text"]["theme"])}</span>'
           f'<a class="src" href="{e(p["game"])}" rel="noopener" target="_blank">{e(t["pz_from"])} · {e(t["pz_game"])}</a></header>'
           f'<div class="acw-board-host"></div><p class="note" aria-live="polite"></p><div class="actions"></div></article>')
    ps = lambda xs: "".join(f"<p>{e(v)}</p>" for v in xs)
    lis = "".join(f"<li>{e(v)}</li>" for v in x["spot"])
    jsonld = {"@context": "https://schema.org", "@graph": [
        {"@type": "Article", "headline": x["h1"], "description": x["desc"], "inLanguage": lang, "mainEntityOfPage": url,
         "image": OG_IMAGE, "author": {"@type": "Person", "name": "Pablo Prieto Recio"},
         "publisher": {"@type": "Organization", "name": "A Chess Way", "url": SITE}},
        {"@type": "BreadcrumbList", "itemListElement": [
            {"@type": "ListItem", "position": 1, "name": "A Chess Way", "item": SITE + ("" if lang == "es" else "en/")},
            {"@type": "ListItem", "position": 2, "name": THEME_LABEL[lang][0], "item": url},
            {"@type": "ListItem", "position": 3, "name": x["name"], "item": url}]}]}
    home = root + ("" if lang == "es" else "en/")
    home = "../../" if lang == "es" else "../../"
    home = ("../" * (depth - (0 if lang == "es" else 1)))
    return f"""<!DOCTYPE html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{e(x["title"])}</title>
<meta name="description" content="{e(x["desc"])}">
<link rel="canonical" href="{url}">
<link rel="alternate" hreflang="es" href="{url_es}">
<link rel="alternate" hreflang="en" href="{url_en}">
<link rel="alternate" hreflang="x-default" href="{url_es}">
<meta property="og:type" content="article">
<meta property="og:site_name" content="A Chess Way">
<meta property="og:url" content="{url}">
<meta property="og:locale" content="{"es_ES" if lang == "es" else "en_US"}">
<meta property="og:title" content="{e(x["title"])}">
<meta property="og:description" content="{e(x["desc"])}">
<meta property="og:image" content="{OG_IMAGE}">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{e(x["title"])}">
<meta name="twitter:description" content="{e(x["desc"])}">
<meta name="twitter:image" content="{OG_IMAGE}">
<script type="application/ld+json">{json.dumps(jsonld, ensure_ascii=False).replace("</", "<\\/")}</script>
<link rel="icon" href="{a}img/icono.png">
<link rel="stylesheet" href="{root}style.css">
</head>
<body>
<header class="top"><div class="wrap">
  <a class="brand" href="{home}"><img src="{a}img/icono.png" alt=""><span>A Chess Way</span></a>
  <a class="lang" href="{root}{theme_url(other, key)}" hreflang="{other}">{e(T[other]["other_label"] if False else T[lang]["other_label"])}</a>
</div></header>
<main>
<section class="band"><div class="wrap">
  <div class="intro"><h1>{e(x["h1"])}</h1><p>{e(x["lead"])}</p></div>
  {ps(x["how"])}
  <h2 style="margin-top:26px">{e(x["spot_h"])}</h2>
  <ul>{lis}</ul>
  <h2 style="margin-top:26px">{e(x["mistake_h"])}</h2>
  {ps([x["mistake"]])}
</div></section>
<section class="band"><div class="wrap">
  <div class="puzzles">{art}</div>
  <div class="demo-box" style="margin-top:28px">
    <div><p>{e(t["demo_p"])}</p></div>
    <a class="store demo" href="/demo/"><b>{e(t["demo_cta"])}</b><small>{e(t["demo_note"])} · 3D</small></a>
  </div>
  <div class="intro" style="margin-top:28px"><h3>{e(THEME_LABEL[lang][0])}</h3></div>
  <p class="theme-links">{theme_links(lang, root, key)}</p>
</div></section>
</main>
<footer><div class="wrap"><p>{e(t["foot"])}</p><a href="{PRIVACY}" rel="noopener">{e(t["privacy"])}</a></div></footer>
<script id="acw-data" type="application/json">{json.dumps(data, ensure_ascii=False).replace("</", "<\\/")}</script>
<script src="{root}app.js"></script>
<!-- Cloudflare Web Analytics --><script defer src="https://static.cloudflareinsights.com/beacon.min.js" data-cf-beacon='{{"token": "bb1ed8dfe3004b1e8cc539154b15f79d"}}'></script><!-- End Cloudflare Web Analytics -->
</body>
</html>
"""


def page(lang):
    t = T[lang]
    root = "" if lang == "es" else "../"
    a = root + "assets/"
    data = {"t": {k: v for k, v in t.items() if isinstance(v, str)}, "games": games_data(lang), "assets": a,
            "puzzles": puzzles_data(lang, HOME_PUZZLES)}
    pz = "\n".join(
        f'<article class="puzzle" data-id="{e(p["id"])}"><header><span class="theme">{e(p["text"]["theme"])}</span>'
        f'<a class="src" href="{e(p["game"])}" rel="noopener" target="_blank">{e(t["pz_from"])} · {e(t["pz_game"])}</a></header>'
        f'<div class="acw-board-host"></div><p class="note" aria-live="polite"></p><div class="actions"></div></article>'
        for p in data["puzzles"])
    # La partida de la Ópera, para la portada, con su jugador por nombre.
    hist = "\n".join(
        f'<li><span class="yr">{e(h["year"])}</span><div><h3>{e(h[lang][0])}</h3><p>{e(h[lang][1])}</p>'
        f'<p class="src">{t["sources"]}: ' + " ".join(f'<a href="{e(u)}" rel="noopener" target="_blank">{e(u.split("/")[2].replace("www.", ""))}</a>' for u in h["src"]) + "</p></div></li>"
        for h in HISTORY)
    feats = "\n".join(f"<div><h3>{e(x[0])}</h3><p>{e(x[1])}</p></div>" for x in t["app_items"])
    links = "\n".join(f'<li><a href="{e(l["href"])}" rel="noopener" target="_blank">{e(l[lang][0])}</a><p>{e(l[lang][1])}</p></li>' for l in LINKS)
    alt_href = t["other_href"]
    self_path = "" if lang == "es" else "en/"
    jsonld = {"@context": "https://schema.org", "@graph": [
        {"@type": "WebSite", "@id": SITE + "#web", "url": SITE, "name": "A Chess Way", "inLanguage": ["es", "en"]},
        {"@type": "SoftwareApplication", "@id": SITE + "#app", "name": "A Chess Way",
         "description": t["desc"], "url": SITE + self_path, "image": OG_IMAGE,
         "applicationCategory": "EducationalApplication", "operatingSystem": "Web",
         "inLanguage": lang, "offers": {"@type": "Offer", "price": "0", "priceCurrency": "EUR"},
         "author": {"@type": "Person", "name": "Pablo Prieto Recio"}}]}
    return f"""<!DOCTYPE html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{e(t["title"])}</title>
<meta name="description" content="{e(t["desc"])}">
<link rel="canonical" href="{SITE}{self_path}">
<link rel="alternate" hreflang="es" href="{SITE}">
<link rel="alternate" hreflang="en" href="{SITE}en/">
<link rel="alternate" hreflang="x-default" href="{SITE}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="A Chess Way">
<meta property="og:url" content="{SITE}{self_path}">
<meta property="og:locale" content="{"es_ES" if lang == "es" else "en_US"}">
<meta property="og:title" content="{e(t["title"])}">
<meta property="og:description" content="{e(t["desc"])}">
<meta property="og:image" content="{OG_IMAGE}">
<meta property="og:image:width" content="1600">
<meta property="og:image:height" content="900">
<meta name="twitter:card" content="summary_large_image">
<meta name="twitter:title" content="{e(t["title"])}">
<meta name="twitter:description" content="{e(t["desc"])}">
<meta name="twitter:image" content="{OG_IMAGE}">
<script type="application/ld+json">{json.dumps(jsonld, ensure_ascii=False).replace("</", "<\\/")}</script>
<link rel="icon" href="{a}img/icono.png">
<link rel="stylesheet" href="{root}style.css">
</head>
<body>
<header class="top"><div class="wrap">
  <a class="brand" href="./"><img src="{a}img/icono.png" alt=""><span>A Chess Way</span></a>
  <button class="menu-btn" type="button" aria-expanded="false" aria-controls="menu-nav"><span class="bars" aria-hidden="true"></span><span>{e(t["menu"])}</span></button>
  <nav id="menu-nav" aria-label="{e(t["title"].split(" · ")[0])}">
    <a href="#problemas">{e(t["nav_puzzles"])}</a><a href="#demo">{e(t["nav_demo"])}</a><a href="#historia">{e(t["nav_history"])}</a><a href="#partidas">{e(t["nav_games"])}</a><a href="#cine">{e(t["nav_cine"])}</a><a href="#enlaces">{e(t["nav_links"])}</a>
  </nav>
  <a class="lang" href="{alt_href}" hreflang="{t["other"]}">{e(t["other_label"])}</a>
</div></header>

<main>
<section class="hero"><div class="wrap">
  <div>
    <h1>{e(t["hero_h1"])}</h1>
    <p class="lead">{e(t["hero_p"])}</p>
    <div class="ctas">
      <span class="store soon" aria-disabled="true"><b>{e(t["cta_play"])}</b><small>{e(t["cta_play_note"])}</small></span>
      <span class="store soon" aria-disabled="true"><b>{e(t["cta_steam"])}</b><small>{e(t["cta_steam_note"])}</small></span>
      <a class="store demo" href="/demo/"><b>{e(t["cta_demo"])}</b><small>{e(t["demo_note"])} · 3D</small></a>
    </div>
  </div>
  <div class="hero-try" id="hero-board">
    <p class="hand">{e(t["hero_try"])}</p>
    <p class="q">{e(t["hero_q"])}</p>
    <div class="acw-board-host"></div>
    <p class="note" aria-live="polite"></p>
    <div class="actions"></div>
  </div>
</div></section>

<section class="band paper" id="app"><div class="wrap">
  <div class="intro"><h2>{e(t["app_h2"])}</h2><p>{e(t["desc"])}</p></div>
  <div class="shots">
    <img src="{a}img/pc-inicio.jpg" alt="{e(t["shots_alt_home"])}" loading="lazy" width="1600" height="900">
    <img src="{a}img/pc-problema.jpg" alt="{e(t["shots_alt_problem"])}" loading="lazy" width="1600" height="900">
  </div>
  <div class="feats">{feats}</div>
</div></section>

<section class="band" id="problemas"><div class="wrap">
  <div class="intro"><h2>{e(t["pz_h2"])}</h2><p>{e(t["pz_p"])}</p></div>
  <div class="puzzles">{pz}</div>
  <div class="intro" style="margin-top:28px"><h3>{e(THEME_LABEL[lang][0])}</h3><p>{e(THEME_LABEL[lang][1])}</p></div>
  <p class="theme-links">{theme_links(lang, root)}</p>
</div></section>

<section class="band" id="demo"><div class="wrap">
  <div class="demo-box">
    <p class="hand">{e(t["demo_h2"])}</p>
    <div><p>{e(t["demo_p"])}</p><p style="margin-top:8px">{e(t["demo_soon"])}</p></div>
    <a class="store demo" href="/demo/"><b>{e(t["demo_cta"])}</b><small>{e(t["demo_note"])} · 3D</small></a>
  </div>
</div></section>

<section class="band" id="historia"><div class="wrap">
  <div class="intro"><h2>{e(t["hist_h2"])}</h2><p>{e(t["hist_p"])}</p></div>
  <ol class="timeline">{hist}</ol>
</div></section>

<section class="band paper" id="partidas"><div class="wrap" id="games">
  <div class="intro"><h2>{e(t["games_h2"])}</h2><p>{e(t["games_p"])}</p></div>
  <div class="layout">
    <div class="tabs" role="tablist"></div>
    <div class="game">
      <div class="acw-board-host"></div>
      <div class="game-side">
        <div class="game-head"></div>
        <p class="note" aria-live="polite"></p>
        <div class="actions"></div>
        <div class="moves"></div>
        <p class="src"></p>
      </div>
    </div>
  </div>
</div></section>

<section class="band" id="cine"><div class="wrap cine">
  <div><h2>{e(t["cine_h2"])}</h2><p style="margin-top:16px;color:var(--ink-soft);max-width:56ch">{e(t["cine_p"])}</p></div>
  <a class="store demo" href="{CINE_URL}" rel="noopener"><b>{e(t["cine_cta"])}</b><small>YouTube</small></a>
</div></section>

<section class="band paper" id="enlaces"><div class="wrap">
  <div class="intro"><h2>{e(t["links_h2"])}</h2></div>
  <ul class="links">{links}</ul>
</div></section>
</main>

<footer><div class="wrap"><p>{e(t["foot"])}</p><a href="{PRIVACY}" rel="noopener">{e(t["privacy"])}</a></div></footer>
<script id="acw-data" type="application/json">{json.dumps(data, ensure_ascii=False).replace("</", "<\\/")}</script>
<script src="{root}app.js"></script>
<!-- Cloudflare Web Analytics --><script defer src="https://static.cloudflareinsights.com/beacon.min.js" data-cf-beacon='{{"token": "bb1ed8dfe3004b1e8cc539154b15f79d"}}'></script><!-- End Cloudflare Web Analytics -->
</body>
</html>
"""


def main():
    if os.path.isdir(OUT):
        shutil.rmtree(OUT)
    os.makedirs(os.path.join(OUT, "en"))
    shutil.copytree(os.path.join(HERE, "src", "assets"), os.path.join(OUT, "assets"))
    for f in ("style.css", "app.js"):
        shutil.copy(os.path.join(HERE, "src", f), os.path.join(OUT, f))
    open(os.path.join(OUT, "index.html"), "w", encoding="utf-8").write(page("es"))
    open(os.path.join(OUT, "en", "index.html"), "w", encoding="utf-8").write(page("en"))
    for lang in ("es", "en"):
        for k in ORDER:
            d = os.path.join(OUT, theme_url(lang, k))
            os.makedirs(d, exist_ok=True)
            open(os.path.join(d, "index.html"), "w", encoding="utf-8").write(theme_page(lang, k))
    open(os.path.join(OUT, ".nojekyll"), "w").close()
    # Buscadores: Google Search Console (verificación por archivo, propiedad https://achessway.com/), robots y mapa.
    open(os.path.join(OUT, "googlece1890a690dbbe71.html"), "w").write("google-site-verification: googlece1890a690dbbe71.html")
    # Portada del repositorio público de la web (pabloprietorecio-afk/achessway-web), que GitHub muestra al entrar en él.
    open(os.path.join(OUT, "README.md"), "w").write(
        "# achessway.com\n\n"
        "Web pública de A Chess Way, ya compilada: portal (raíz y `/en/`), demo 3D (`/demo/`), cine de finales (`/cine/`) y\n"
        "prototipo de pruebas (`/app/`). Se publica con GitHub Pages desde la rama `main`.\n\n"
        "No se edita a mano: la actualizan los flujos automáticos del repositorio del proyecto (portal, demo y prototipo),\n"
        "que publican aquí con el secreto `WEB_DEPLOY_TOKEN`. El código del juego está en un repositorio privado.\n")
    open(os.path.join(OUT, INDEXNOW_KEY + ".txt"), "w").write(INDEXNOW_KEY)
    open(os.path.join(OUT, "robots.txt"), "w").write("User-agent: *\nAllow: /\n\nSitemap: https://achessway.com/sitemap.xml\n")
    urls = [("https://achessway.com/", "es"), ("https://achessway.com/en/", "en")]
    alts = "".join(f'<xhtml:link rel="alternate" hreflang="{l}" href="{u}"/>' for u, l in urls)
    body = "".join(f"<url><loc>{u}</loc>{alts}</url>" for u, _ in urls) + "".join(
        f"<url><loc>{SITE}{theme_url(l, k)}</loc>" + "".join(f'<xhtml:link rel="alternate" hreflang="{ll}" href="{SITE}{theme_url(ll, k)}"/>' for ll in ("es", "en")) + "</url>"
        for k in ORDER for l in ("es", "en")) + "<url><loc>https://achessway.com/demo/</loc></url><url><loc>https://achessway.com/cine/</loc></url>"
    open(os.path.join(OUT, "sitemap.xml"), "w").write('<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9" xmlns:xhtml="http://www.w3.org/1999/xhtml">' + body + "</urlset>\n")
    print("portal en", OUT)


if __name__ == "__main__":
    main()
