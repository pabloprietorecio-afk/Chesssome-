# Fotogramas fijos (1920x1080) del vídeo horizontal del tutor: fondo + un PNG transparente por subtítulo.
import sys, re, json, asyncio, html, pathlib
from playwright.async_api import async_playwright

WEB = pathlib.Path('/home/claude/achessway-web')
TXT = {
 'es': dict(kicker='El tutor IA, en acción', h='Aprende ajedrez sabiendo por qué',
            sub='Una partida real: el tutor explica cada jugada, enseña cuál era mejor y responde a lo que le preguntas, con la respuesta sobre el tablero.',
            q='Pregunta', t='Tutor', url='achessway.com', pie='Te explica qué amenaza cada jugada, qué permite y cuál era mejor.'),
 'en': dict(kicker='The AI tutor in action', h='Learn chess knowing why',
            sub='A real game: the tutor explains every move, shows what was better and answers your questions, right on the board.',
            q='Question', t='Tutor', url='achessway.com', pie='It explains what each move threatens, what it allows and what was better.'),
}
# Hueco del móvil (se superpone el vídeo, 360x800 -> 450x1000)
PX, PY, PW, PH, PR = 110, 40, 450, 1000, 34

def cues(lang):
    out = []
    blocks = re.split(r'\n\s*\n', pathlib.Path(f'/home/claude/work/vid/web/tutor-ia.{lang}.vtt').read_text(encoding='utf-8').strip())
    for b in blocks:
        m = re.search(r'(\d+):(\d+):([\d.]+) --> (\d+):(\d+):([\d.]+)\n(.+)', b, re.S)
        if not m: continue
        a = int(m[1]) * 3600 + int(m[2]) * 60 + float(m[3]); z = int(m[4]) * 3600 + int(m[5]) * 60 + float(m[6])
        out.append((a, z, ' '.join(m[7].split())))
    return out

CSS = f'''
@font-face {{ font-family: "Inter"; src: url("file://{WEB}/assets/fonts/Inter-Regular.woff2") format("woff2"); font-weight: 400; }}
@font-face {{ font-family: "Inter"; src: url("file://{WEB}/assets/fonts/Inter-SemiBold.woff2") format("woff2"); font-weight: 600; }}
@font-face {{ font-family: "Inter Display"; src: url("file://{WEB}/assets/fonts/InterDisplay-Bold.woff2") format("woff2"); font-weight: 700; }}
* {{ box-sizing: border-box; margin: 0; }}
html, body {{ width: 1920px; height: 1080px; overflow: hidden; }}
body {{ font-family: Inter, sans-serif; color: #2b2540; position: relative; }}
body.fondo {{ background: linear-gradient(155deg, #f4f2fb 0%, #e9e6f4 48%, #d9d4ec 100%); }}
.movil {{ position: absolute; left: {PX}px; top: {PY}px; width: {PW}px; height: {PH}px; border-radius: {PR}px; background: #2b2540;
  box-shadow: 0 30px 70px rgba(43,37,64,.28), 0 0 0 8px #2b2540; }}
.col {{ position: absolute; left: 670px; right: 100px; top: 0; bottom: 0; }}
.marca {{ position: absolute; top: 64px; left: 0; display: flex; align-items: center; gap: 22px; font: 700 54px/1 "Inter Display", Inter, sans-serif; letter-spacing: -.01em; }}
.marca img {{ width: 84px; height: 84px; border-radius: 20px; }}
.kicker {{ position: absolute; top: 76px; right: 0; font: 600 30px/1 Inter; color: #c9651a; letter-spacing: .08em; text-transform: uppercase; }}
.pie {{ position: absolute; left: 0; right: 0; bottom: 60px; display: flex; align-items: center; justify-content: space-between; gap: 40px; }}
.pie p {{ font: 600 32px/1.3 Inter; color: #5d5674; max-width: 620px; }}
.url {{ background: #f0872a; color: #fff; font: 700 52px/1 "Inter Display", Inter; padding: 26px 44px 28px; border-radius: 999px; box-shadow: 0 10px 26px rgba(201,101,26,.35); white-space: nowrap; }}
.sub {{ position: absolute; left: 0; right: 0; top: 200px; bottom: 210px; display: flex; flex-direction: column; justify-content: center; }}
.caja {{ background: #fbf8f1; border-radius: 36px; padding: 46px 54px 52px; box-shadow: 0 14px 40px rgba(43,37,64,.13); }}
.quien {{ display: inline-block; font: 600 28px/1 Inter; letter-spacing: .08em; text-transform: uppercase; padding: 10px 20px 11px; border-radius: 999px; margin-bottom: 26px; }}
.quien.t {{ background: #e9e6f4; color: #5d5674; }}
.quien.q {{ background: #f0872a; color: #fff; }}
.txt {{ font: 600 58px/1.3 Inter; letter-spacing: -.012em; }}
.txt.q {{ font-style: italic; }}
.intro h1 {{ font: 700 104px/1.04 "Inter Display", Inter; letter-spacing: -.025em; margin-bottom: 36px; }}
.intro p {{ font: 400 44px/1.35 Inter; color: #5d5674; max-width: 1050px; }}
'''

def page_bg(lang):
    T = TXT[lang]
    return f'''<!doctype html><meta charset="utf-8"><style>{CSS}</style><body class="fondo">
<div class="movil"></div>
<div class="col">
  <div class="marca"><img src="file://{WEB}/assets/img/icono.png" alt=""><span>A Chess Way</span></div>
  <div class="kicker">{html.escape(T['kicker'])}</div>
  <div class="pie"><p>{html.escape(T['pie'])}</p><div class="url">{T['url']}</div></div>
</div>'''

def page_cue(lang, text):
    T = TXT[lang]
    q = re.match(r'\[(?:Pregunta|Question)\]\s*', text)
    body = text[q.end():] if q else text
    k = 'q' if q else 't'
    return f'''<!doctype html><meta charset="utf-8"><style>{CSS}</style><body>
<div class="col"><div class="sub"><div class="caja"><span class="quien {k}">{html.escape(T[k])}</span><div class="txt {k}">{html.escape(body)}</div></div></div></div>'''

def page_intro(lang):
    T = TXT[lang]
    return f'''<!doctype html><meta charset="utf-8"><style>{CSS}</style><body>
<div class="col"><div class="sub intro"><h1>{html.escape(T['h'])}</h1><p>{html.escape(T['sub'])}</p></div></div>'''

async def main(lang, out):
    out = pathlib.Path(out).resolve(); out.mkdir(parents=True, exist_ok=True)
    cs = cues(lang)
    async with async_playwright() as p:
        b = await p.chromium.launch(executable_path='/usr/bin/google-chrome', args=['--no-sandbox', '--allow-file-access-from-files'])
        page = await (await b.new_context(viewport={'width': 1920, 'height': 1080}, device_scale_factor=1)).new_page()
        async def shot(doc, name, transparent):
            f = out / (name + '.html'); f.write_text(doc, encoding='utf-8')
            await page.goto('file://' + str(f)); await page.evaluate('document.fonts.ready'); await page.wait_for_timeout(150)
            over = await page.evaluate("(()=>{const c=document.querySelector('.caja');if(!c)return null;const r=c.getBoundingClientRect();const s=document.querySelector('.sub').getBoundingClientRect();return [r.height,s.height]})()")
            await page.screenshot(path=str(out / (name + '.png')), omit_background=transparent)
            return over
        await shot(page_bg(lang), 'fondo', False)
        await shot(page_intro(lang), 'intro', True)
        for i, (a, z, t) in enumerate(cs):
            o = await shot(page_cue(lang, t), f'sub{i:02d}', True)
            print(i, a, z, o, t[:50])
        await b.close()
    json.dump(dict(cues=cs, movil=[PX, PY, PW, PH, PR]), open(out / 'cues.json', 'w'), ensure_ascii=False)

asyncio.run(main(sys.argv[1], sys.argv[2]))
