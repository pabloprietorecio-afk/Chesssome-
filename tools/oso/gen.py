from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
f=TTFont('/usr/share/fonts/truetype/google-fonts/Poppins-Bold.ttf'); gs=f.getGlyphSet(); cmap=f.getBestCmap(); hm=f['hmtx']
TRACK=-18
def word(txt,x0):
    out=[];x=x0
    for ch in txt:
        g=cmap[ord(ch)];p=SVGPathPen(gs);gs[g].draw(p)
        out.append((x,p.getCommands()));x+=hm[g][0]+TRACK
    return out,x
R=335; SW=175           # ring centre radius, stroke
cx=R+SW/2+10; cy=-349   # centre at half cap height (y up negative in SVG after flip)
so,x1=word('so',cx+R+SW/2+4)
st,x2=word('Studio',x1+6)
W=x2+30; top=-(349+R+SW/2+150); H=-top+40
OR='#F0832A'; NV='#0B1F42'
def letters(ws,cls,color,start):
    s=''
    for i,(x,d) in enumerate(ws):
        s+=f'<g class="l {cls}" style="--i:{start+i}"><path transform="translate({x:.0f} 0) scale(1 -1)" d="{d}" fill="{color}"/></g>'
    return s
ear=lambda sx:f'<circle class="ear" cx="{cx+sx*R*0.86:.0f}" cy="{cy-R*0.98:.0f}" r="112" fill="{OR}" style="--sx:{sx}"/>'
svg=f'''<svg class="oso" viewBox="0 {top:.0f} {W:.0f} {H:.0f}" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="OsoStudio">
<g class="bear" style="transform-origin:{cx}px {cy}px">
{ear(-1)}{ear(1)}
<circle class="ring" cx="{cx}" cy="{cy}" r="{R}" fill="none" stroke="{OR}" stroke-width="{SW}"/>
</g>
{letters(so,'so',OR,0)}{letters(st,'st',NV,2)}
</svg>'''
css='''
.oso{width:min(78vw,560px);height:auto;overflow:visible}
.oso .bear{animation:bear .7s cubic-bezier(.2,1.5,.4,1) both}
.oso .ear{transform-box:fill-box;transform-origin:center;animation:ear .45s cubic-bezier(.2,1.8,.4,1) .38s both}
.oso .l{animation:letter .5s cubic-bezier(.2,.9,.3,1) both;animation-delay:calc(.62s + var(--i)*.06s)}
@keyframes bear{0%{transform:translateY(-70%) scale(.5);opacity:0}45%{opacity:1}100%{transform:none;opacity:1}}
@keyframes ear{0%{transform:scale(0)}100%{transform:scale(1)}}
@keyframes letter{0%{transform:translateX(-90px);opacity:0}100%{transform:none;opacity:1}}
@media (prefers-reduced-motion:reduce){.oso *{animation:none!important}}
'''
open('oso.svg','w').write(svg)
html=f'''<!DOCTYPE html><html lang="es"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>OsoStudio</title>
<style>html,body{{height:100%;margin:0}}body{{display:grid;place-items:center;background:#FAF9F7}}{css}</style></head><body>{svg}
<script>document.body.addEventListener('click',function(){{var s=document.querySelector('.oso');var c=s.cloneNode(true);s.replaceWith(c);}});</script></body></html>'''
open('index.html','w').write(html)
print(W,H,len(html))
