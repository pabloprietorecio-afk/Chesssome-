import re, json, html, importlib.util, sys
AW='/home/claude/aw'
LANGS=['es','en','fr','it','pt','de','ru','ja','hi','id']
NEW=['fr','it','pt','de','ru','ja','hi','id']
NAMES={'es':'Español','en':'English','fr':'Français','it':'Italiano','pt':'Português','de':'Deutsch','ru':'Русский','ja':'日本語','hi':'हिन्दी','id':'Bahasa Indonesia'}
URL=lambda l: 'https://achessway.com/' if l=='es' else f'https://achessway.com/{l}/'
EN=json.load(open('en.json'))
DATA_RE=re.compile(r'(<script id="acw-data" type="application/json">)(.*?)(</script>)',re.S)
ALT_RE=re.compile(r'(<link rel="alternate" hreflang="[^"]+" href="[^"]+">\n?)+')
CHOOSE={'es':'Elige tu idioma','en':'Choose your language'}
LANGW={'es':'Idioma','en':'Language'}

def load(l):
    spec=importlib.util.spec_from_file_location(l,f'{l}.py'); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
    T=m.T; assert sorted(T)==list(range(len(EN))),(l,set(range(len(EN)))-set(T))
    for i,e in enumerate(EN):
        for ph in re.findall(r'\{\w+\}',e): assert ph in T[i],(l,i,ph)
        for san in re.findall(r'\b\d+\.[KQRBN]?[a-h]?x?[a-h][1-8]\+?|\b[KQRBN]x?[a-h][1-8]\+?',e): assert san in T[i],(l,i,san)
    return {EN[i]:T[i] for i in range(len(EN))}, T

def common(s,l):
    # hreflang alternates y JSON-LD
    alts=''.join(f'<link rel="alternate" hreflang="{x}" href="{URL(x)}">\n' for x in LANGS)+'<link rel="alternate" hreflang="x-default" href="https://achessway.com/">\n'
    s=ALT_RE.sub(lambda m: alts,s,count=1)
    s=re.sub(r'"inLanguage": \[[^\]]*\]','"inLanguage": '+json.dumps(LANGS),s)
    # selector de idioma en la cabecera
    s=re.sub(r'<a class="lang"[^>]*>[^<]*</a>',f'<button class="lang" type="button" data-lang-pick aria-haspopup="dialog"><span aria-hidden="true">🌐</span> <span class="lang-name">{NAMES[l]}</span><span class="lang-code" aria-hidden="true">{l.upper()}</span></button>',s)
    return s

def tdata(s,l,mapping=None,extra=None):
    def f(m):
        d=json.loads(m.group(2))
        if mapping:
            skip={'fen','uci','san','id','game','final_fen','lang','other','other_href','assets','key','url','ply_owner','played','sources','after','start','end','theme'}
            def walk(x,k=''):
                if isinstance(x,dict): return {a:walk(b,a) for a,b in x.items()}
                if isinstance(x,list): return [walk(b,k) for b in x]
                if isinstance(x,str) and (k not in skip) and x in mapping: return mapping[x]
                return x
            t=d['t']; d=walk(d)
            for k,v in t.items():   # en t no se salta nada salvo lo técnico
                if k not in('lang','other','other_href') and isinstance(v,str) and v in mapping: d['t'][k]=mapping[v]
            for p in d['puzzles']:
                if 'text' in p and isinstance(p['text'],dict) and p['text'].get('theme') in mapping: p['text']['theme']=mapping[p['text']['theme']]
        d['t'].update(extra or {})
        return m.group(1)+json.dumps(d,ensure_ascii=False)+m.group(3)
    return DATA_RE.sub(f,s)

def body(s,mapping):
    parts=re.split(r'(<script.*?</script>)',s,flags=re.S)
    def txt(m):
        raw=m.group(1); core=html.unescape(raw.strip())
        if core in mapping:
            lead=raw[:len(raw)-len(raw.lstrip())]; trail=raw[len(raw.rstrip()):]
            return '>'+lead+html.escape(mapping[core],quote=False)+trail+'<'
        return m.group(0)
    def att(m):
        v=html.unescape(m.group(2))
        return f'{m.group(1)}="{html.escape(mapping[v])}"' if v in mapping else m.group(0)
    for i in range(0,len(parts),2):
        p=re.sub(r'>([^<>]+)<',txt,parts[i])
        parts[i]=re.sub(r'\b(alt|aria-label|title|content)="([^"]*)"',att,p)
    return ''.join(parts)

src=open(f'{AW}/en/index.html').read()
for l in NEW:
    mp,T=load(l)
    s=body(src,mp)
    s=s.replace('<html lang="en">',f'<html lang="{l}">')
    s=s.replace('href="https://achessway.com/en/">',f'href="{URL(l)}">').replace('content="https://achessway.com/en/"',f'content="{URL(l)}"')
    s=s.replace('<link rel="canonical" href="https://achessway.com/en/">',f'<link rel="canonical" href="{URL(l)}">')
    # vídeo del tutor en su idioma
    s=s.replace('data-base="../assets/video/" data-lang="en"',f'data-base="../assets/video/" data-lang="{l}"')
    s=s.replace('src="../assets/video/tutor-ia.en.mp4"',f'src="../assets/video/tutor-ia.{l}.mp4"')
    s=s.replace('<track kind="subtitles" src="../assets/video/tutor-ia.en.vtt" srclang="en" label="English">',f'<track kind="subtitles" src="../assets/video/tutor-ia.{l}.vtt" srclang="{l}" label="{NAMES[l]}">')
    s=re.sub(r'(data-lang="(\w+)" aria-pressed=")(true|false)"',lambda m: m.group(1)+('true' if m.group(2)==l else 'false')+'"',s)
    s=s.replace(json.dumps(EN[1],ensure_ascii=False),json.dumps(T[1],ensure_ascii=False))
    s=common(s,l)
    s=tdata(s,l,mp,{'lang':l,'what':T[141],'pieces':dict(zip('pnbrqk',[T[i] for i in range(142,148)])),'colors':{'w':T[148],'b':T[149]},'choose':T[150],'language':T[151]})
    import os; os.makedirs(f'{AW}/{l}',exist_ok=True)
    open(f'{AW}/{l}/index.html','w').write(s)
    left=[x for x in EN if x in s and x not in('Online','Demo','Menu','Video · 1:42','Pin','Links','Sources','Sources:','Attraction','Cinema','en_US')]
    print(l,len(s),'sin traducir:',left[:5])
for l,f in (('es','index.html'),('en','en/index.html')):
    s=open(f'{AW}/{f}').read()
    s=common(s,l); s=tdata(s,l,None,{'choose':CHOOSE[l],'language':LANGW[l]})
    open(f'{AW}/{f}','w').write(s)
# sitemap
sm=open(f'{AW}/sitemap.xml').read()
alts=''.join(f'<xhtml:link rel="alternate" hreflang="{x}" href="{URL(x)}"/>' for x in LANGS)
home=''.join(f'<url><loc>{URL(x)}</loc>{alts}</url>' for x in LANGS)
sm=re.sub(r'<url><loc>https://achessway.com/</loc>.*?</url><url><loc>https://achessway.com/en/</loc>.*?</url>',home,sm,count=1,flags=re.S)
open(f'{AW}/sitemap.xml','w').write(sm)
print('ok')
