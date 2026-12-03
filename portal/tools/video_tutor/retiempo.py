# Pista de imagen para los idiomas doblados: mismos fotogramas que el original, pero con los cambios de tarjeta
# donde empieza cada locución doblada (el original los tiene donde habla la voz española).
# Solo se quitan o repiten fotogramas de tramos quietos; el final de cada paso (el toque en el botón) se conserva.
import subprocess, sys, numpy as np
SRC = '/home/claude/achessway-web/assets/video/tutor-ia.mp4'
OUT = sys.argv[1]
FPS = 289 / 12
W, H = 360, 800
# (origen_inicio, origen_fin) en segundos, en orden; un tramo con inicio == fin y dur>0 es un fotograma congelado
PLAN = [
    ('copy', 0.00, 17.50), ('copy', 23.16, 24.66),            # Cc3 y Axe3 (se quitan 5,66 s quietos de Axe3)
    ('copy', 24.66, 29.00), ('copy', 33.34, 34.84),            # fxe3 (se quitan 4,34 s quietos)
    ('copy', 34.84, 37.50), ('hold', 37.50, 4.69), ('copy', 37.50, 40.15),   # d6 (+4,69 s)
    ('copy', 40.15, 47.00), ('hold', 47.00, 0.16), ('copy', 47.00, 54.48),   # Axa7 (+0,16 s)
    ('copy', 54.48, 60.00), ('hold', 60.00, 5.15), ('copy', 60.00, 64.94),   # b6 (+5,15 s)
    ('copy', 64.94, 1e9),
]
n_src = int(subprocess.check_output(['ffprobe', '-v', 'error', '-select_streams', 'v', '-count_frames', '-show_entries', 'stream=nb_read_frames', '-of', 'csv=p=0', SRC]).decode().strip())
f = lambda t: int(round(t * FPS))
idx = []
for p in PLAN:
    if p[0] == 'copy':
        a, z = f(p[1]), min(f(p[2]), n_src)
        idx += list(range(a, z))
    else:
        idx += [f(p[1])] * int(round(p[2] * FPS))
assert all(b >= a for a, b in zip(idx, idx[1:])), 'el orden debe ser no decreciente'
print('fotogramas origen', n_src, 'destino', len(idx), 'dur', len(idx) / FPS)
dec = subprocess.Popen(['ffmpeg', '-v', 'error', '-i', SRC, '-f', 'rawvideo', '-pix_fmt', 'yuv420p', '-'], stdout=subprocess.PIPE)
enc = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'yuv420p', '-s', f'{W}x{H}', '-r', '289/12', '-i', '-',
                        '-c:v', 'libx264', '-preset', 'veryslow', '-crf', '19', '-g', '250', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', OUT + '.tmp.mp4'], stdin=subprocess.PIPE)
size = W * H * 3 // 2; cur = -1; buf = None
for k in idx:
    while cur < k:
        buf = dec.stdout.read(size); cur += 1
        assert len(buf) == size, ('fin inesperado', cur)
    enc.stdin.write(buf)
enc.stdin.close(); enc.wait(); dec.kill()
import os; os.replace(OUT + '.tmp.mp4', OUT)
print(OUT, os.path.getsize(OUT))
