import re,sys
exec(open('gen.py').read().split("OR='#F0832A'")[0])
# piezas: cada letra = (x, path d). Se emite un .gd con constantes.
def esc(d): return d.replace('"','')
lines=[]
lines.append("class_name OsoSplashData\nextends RefCounted\n## Datos de la intro de OsoStudio, generados de Poppins Bold (SIL OFL 1.1) con tools/oso/gen_gd.py: no editar a mano.\n")
lines.append(f"const VIEW := Rect2({0}, {top:.0f}, {W:.0f}, {H:.0f})")
lines.append(f"const CENTER := Vector2({cx}, {cy})")
lines.append(f"const RADIUS := {R}.0\nconst STROKE := {SW}.0\nconst EAR_R := 112.0\nconst EAR_DX := {R*0.86:.1f}\nconst EAR_DY := {R*0.98:.1f}")
def arr(name,ws):
    lines.append(f"const {name}: Array = [")
    for x,d in ws: lines.append(f'\t[{x}, "{esc(d)}"],')
    lines.append("]")
arr("SO",so); arr("STUDIO",st)
open('../../godot/ui/oso_data.gd','w').write("\n".join(lines)+"\n")
print(len("\n".join(lines)))
