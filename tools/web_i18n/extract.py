import re,json,html
from html.parser import HTMLParser
s=open('/home/claude/aw/en/index.html').read()
d=json.loads(re.search(r'<script id="acw-data" type="application/json">(.*?)</script>',s,re.S).group(1))
body=re.sub(r'<script.*?</script>','',s,flags=re.S)
KEEP={'A Chess Way','Google Play','Steam','FIDE','Lichess','Stockfish','YouTube','Computer History Museum','El Ajedrecista',
'Español','English','Français','Italiano','Português','Deutsch','Русский','日本語','हिन्दी','Bahasa Indonesia','summary_large_image','website','width=device-width, initial-scale=1'}
seen=[]
def add(v):
    v=v.strip()
    if not v or v in KEEP or v in seen: return
    if not re.search('[A-Za-z]{2}',v) or re.fullmatch(r'[\w.-]+\.(com|org|google|edu)',v) or v.startswith('http'): return
    if re.fullmatch(r'[KQRBNa-h1-8x+#=O-]+[!?]*',v): return
    seen.append(v)
class P(HTMLParser):
    skip=0
    def handle_starttag(s,tag,a):
        for k,v in a:
            if k in('alt','aria-label','title','content') and v: add(v)
    def handle_data(s,x): add(x)
P().feed(body)
skip={'fen','uci','san','id','game','final_fen','lang','other','other_href','assets','key','url','ply_owner','played','sources','start','after','end','theme'}
def walk(x,k=''):
    if isinstance(x,dict):
        for a,b in x.items(): walk(b,a)
    elif isinstance(x,list):
        for b in x: walk(b,k)
    elif isinstance(x,str) and k not in skip: add(x)
walk(d['t']); walk(d['games']); walk(d['puzzles'])
# theme in text (English names) only
for p in d['puzzles']:
    t=p.get('text',{}).get('theme')
    if t: add(t)
json.dump(seen,open('en.json','w'),ensure_ascii=False,indent=0)
print(len(seen),sum(map(len,seen)))
for i,v in enumerate(seen): print(i,v)
