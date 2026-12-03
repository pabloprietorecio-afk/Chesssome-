# Transcribe cada tramo de voz (entre silencios) de un vídeo, para saber qué se dice y cuándo.
import sys, subprocess, re, wave, numpy as np, sherpa_onnx
src, lang = sys.argv[1], sys.argv[2]
M = '/home/claude/work/asr/modelo/sherpa-onnx-whisper-small/'
subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', src, '-ac', '1', '-ar', '16000', '/home/claude/work/asr/a.wav'], check=True)
log = subprocess.run(['ffmpeg', '-v', 'info', '-i', src, '-af', 'silencedetect=noise=-35dB:d=0.35', '-f', 'null', '-'], capture_output=True, text=True).stderr
ev = [(k, float(v)) for k, v in re.findall(r'silence_(start|end): ([0-9.]+)', log)]
w = wave.open('/home/claude/work/asr/a.wav'); n = w.getnframes(); x = np.frombuffer(w.readframes(n), dtype=np.int16).astype(np.float32) / 32768.0; dur = n / 16000
segs, t = [], 0.0
for k, v in ev:
    if k == 'start':
        if v - t > 0.25: segs.append((t, v))
    else: t = v
if dur - t > 0.25: segs.append((t, dur))
rec = sherpa_onnx.OfflineRecognizer.from_whisper(encoder=M + 'small-encoder.int8.onnx', decoder=M + 'small-decoder.int8.onnx', tokens=M + 'small-tokens.txt', language=lang, task='transcribe', num_threads=4)
for a, z in segs:
    s = rec.create_stream(); s.accept_waveform(16000, x[int(max(0, a - 0.15) * 16000):int((z + 0.15) * 16000)]); rec.decode_stream(s)
    print(f'{a:6.2f}-{z:6.2f}  {s.result.text.strip()}', flush=True)
