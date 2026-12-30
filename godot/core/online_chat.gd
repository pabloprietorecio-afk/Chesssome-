class_name OnlineChat
extends RefCounted
## Mensajes breves de texto y voz, opt-in por partida. Los datos se mantienen fuera del
## stream de jugadas/ELO; no se graba ni se reproduce nada automáticamente.
const MAX_TEXT := 240
const MAX_MESSAGES := 60
const VOICE_RATE := 8000
const VOICE_SECONDS := 6
const MAX_VOICE_BYTES := VOICE_RATE * VOICE_SECONDS * 2
const MAX_VOICE_BASE64 := 128000
const POLL_MS := 2500

static func clean_text(raw: String) -> String:
	var text := raw.strip_edges()
	if text.length() > MAX_TEXT or text.is_empty():
		return ""
	var lower := text.to_lower()
	if lower.contains("http:") or lower.contains("https:") or lower.contains("www.") or lower.contains("@"):
		return ""
	var digits := 0
	for c in text:
		if c >= "0" and c <= "9":
			digits += 1
		if c == "\n" or c == "\r" or c == "\t":
			return ""
	var offensive := RegEx.new()
	offensive.compile("(^|[^a-zà-ÿ])(idiota|imb[eé]cil|gilipollas|cabr[oó]n|puta|puto|mierda|fuck|fucking|bitch|asshole|idiot|stupid|nigger|faggot)([^a-zà-ÿ]|$)")
	if offensive.search(lower) != null:
		return ""
	if digits >= 8: # Evita números de teléfono y otros contactos directos.
		return ""
	return text


static func encode_voice(wav: AudioStreamWAV) -> String:
	if wav == null or wav.format != AudioStreamWAV.FORMAT_16_BITS or wav.mix_rate <= 0:
		return ""
	var stride := 4 if wav.stereo else 2
	var frames := int(wav.data.size() / stride)
	var count := mini(VOICE_RATE * VOICE_SECONDS, int(frames * float(VOICE_RATE) / wav.mix_rate))
	if count < VOICE_RATE / 5:
		return ""
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in count:
		var j := mini(frames - 1, int(i * float(wav.mix_rate) / VOICE_RATE)) * stride
		var sample := wav.data.decode_s16(j)
		if wav.stereo:
			sample = int((sample + wav.data.decode_s16(j + 2)) / 2)
		pcm.encode_s16(i * 2, sample)
	return Marshalls.raw_to_base64(pcm)


static func decode_voice(encoded: String) -> AudioStreamWAV:
	if encoded.length() < 4 or encoded.length() > MAX_VOICE_BASE64:
		return null
	var bytes := Marshalls.base64_to_raw(encoded)
	if bytes.size() < VOICE_RATE / 5 * 2 or bytes.size() > MAX_VOICE_BYTES or bytes.size() % 2 != 0:
		return null
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.stereo = false
	wav.mix_rate = VOICE_RATE
	wav.data = bytes
	return wav


static func read_rows(raw: Variant, mine: bool) -> Array:
	var rows: Array = []
	if not raw is Dictionary:
		return rows
	for key in raw:
		var msg: Variant = raw[key]
		if not msg is Dictionary or not str(key).begins_with("m") or not str(key).substr(1).is_valid_int() or int(str(key).substr(1)) < 0 or int(str(key).substr(1)) >= MAX_MESSAGES:
			continue
		var kind := str(msg.get("kind", ""))
		var body := str(msg.get("body", ""))
		if kind == "text" and body.length() <= MAX_TEXT or kind == "voice" and body.length() <= MAX_VOICE_BASE64:
			rows.append({"slot":int(str(key).substr(1)), "mine":mine, "kind":kind, "body":body, "t":float(msg.get("t",0))})
	return rows
