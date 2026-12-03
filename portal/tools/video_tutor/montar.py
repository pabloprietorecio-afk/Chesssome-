# Monta el vídeo horizontal: fondo fijo + rótulos por tramo + la grabación del móvil con esquinas redondeadas.
import sys, json, subprocess, pathlib
from PIL import Image, ImageDraw
lang, modo = sys.argv[1], sys.argv[2]            # modo: "prueba" (fotogramas) o "final"
crf = sys.argv[3] if len(sys.argv) > 3 else '23'
d = pathlib.Path(lang).resolve()
meta = json.load(open(d / 'cues.json')); cues = meta['cues']; PX, PY, PW, PH, PR = meta['movil']
src = '/home/claude/achessway-web/assets/video/tutor-ia.mp4' if lang == 'es' else f'/home/claude/work/vid/web/tutor-ia.{lang}.mp4'
dur = float(subprocess.check_output(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', src]).decode())
S = 4
m = Image.new('L', (PW * S, PH * S), 0); ImageDraw.Draw(m).rounded_rectangle([0, 0, PW * S - 1, PH * S - 1], radius=PR * S, fill=255)
m.resize((PW, PH), Image.LANCZOS).save(d / 'mascara.png')
ins = ['-framerate', '30', '-i', str(d / 'fondo.png'), '-i', src, '-i', str(d / 'mascara.png'), '-i', str(d / 'intro.png')]
for i in range(len(cues)): ins += ['-i', str(d / f'sub{i:02d}.png')]
f = [f"[0:v]format=yuv420p,loop=-1:1:0,trim=duration={dur:.3f},setpts=PTS-STARTPTS[bg]",
     f"[1:v]fps=30,scale={PW}:{PH}:flags=lanczos,format=rgba[pv]", "[2:v]format=gray[mk]", "[pv][mk]alphamerge[ph]",
     f"[bg][3:v]overlay=0:0:enable='lt(t,{cues[0][0]})+gte(t,{cues[-1][1]})'[o0]"]
prev = 'o0'
for i, (a, z, _) in enumerate(cues):
    fin = cues[i + 1][0] if i + 1 < len(cues) else z
    f.append(f"[{prev}][{4 + i}:v]overlay=0:0:enable='gte(t,{a})*lt(t,{fin})'[s{i}]"); prev = f's{i}'
f.append(f"[{prev}][ph]overlay={PX}:{PY}:shortest=1,format=yuv420p[out]")
fc = ';'.join(f)
if modo == 'prueba':
    for t in sys.argv[3:]:
        subprocess.run(['ffmpeg', '-v', 'error', '-y', *ins, '-filter_complex', fc, '-map', '[out]', '-ss', t, '-frames:v', '1', str(d / f'prueba_{t}.png')], check=True)
        print('ok', t)
else:
    tmp = d / 'tmp_render.mp4'; fin = d / f'tutor-ia-horizontal.{lang}.mp4'
    subprocess.run(['ffmpeg', '-v', 'error', '-y', *ins, '-filter_complex', fc, '-map', '[out]', '-map', '1:a', '-c:v', 'libx264', '-preset', 'veryslow', '-crf', crf,
                    '-g', '300', '-keyint_min', '30', '-pix_fmt', 'yuv420p', '-r', '30', '-c:a', 'copy', '-movflags', '+faststart', '-t', f'{dur:.3f}', str(tmp)], check=True)
    tmp.rename(fin); print(fin, fin.stat().st_size)
