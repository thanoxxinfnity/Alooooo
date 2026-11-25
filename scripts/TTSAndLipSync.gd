class_name TTSAndLipSync
extends Node
## Android Google Speech Services voices (DisplayServer TTS) with 4 persona
## presets, optional custom HTTP TTS, microphone capture and 60 FPS lip-sync.

signal speech_started(text: String)
signal speech_finished(completed: bool)
signal sentence_finished
signal voices_refreshed
signal preset_changed(preset: Dictionary)

const PRESETS := [
	{"id": "female_1", "name": "Aria", "label": "Female 1 - Aria", "tone": "Soft & Natural Companion", "gender": "female", "pitch": 1.06, "rate": 0.98},
	{"id": "female_2", "name": "Myraa", "label": "Female 2 - Myraa", "tone": "Cute & Expressive", "gender": "female", "pitch": 1.16, "rate": 1.04},
	{"id": "male_1", "name": "Aarav", "label": "Male 1 - Aarav", "tone": "Deep & Calm", "gender": "male", "pitch": 0.90, "rate": 0.96},
	{"id": "male_2", "name": "Kabir", "label": "Male 2 - Kabir", "tone": "Friendly & Energetic", "gender": "male", "pitch": 1.02, "rate": 1.05},
]

# Google TTS voice-id suffixes (xx-yy-x-<code>-local|network). Best-known
# genders; anything unknown can still fill a slot and is user-overridable.
const FEMALE_CODES := ["hia", "hie", "ena", "ene", "ahp", "tpf", "tpc"]
const MALE_CODES := ["hic", "hid", "enc", "end", "cxx", "tpd"]

const VISEMES := ["jawOpen", "aa", "oh", "ee", "mouthFunnel"]

var api: APIClient
var models: ModelManager

var voices: Array = []                 # [{id, name, language, gender, score}]
var current_preset: Dictionary = PRESETS[0]
var pitch: float = 1.06
var rate: float = 0.98
var tts_available := false

var _active := false                   # an utterance batch is in flight
var _full_text := ""
var _sentences: Dictionary = {}        # utterance id -> text
var _base_id := 1000
var _last_id := -1
var _cur_text := ""
var _cursor := 0.0
var _idle_time := 0.0
var _custom_playing := false
var _player: AudioStreamPlayer
var _mic_player: AudioStreamPlayer
var _record: AudioEffectRecord
var _spectrum: AudioEffectSpectrumAnalyzerInstance
var _w := {}                            # viseme -> current value
var _v := {}                            # viseme -> velocity


func _ready() -> void:
	for n in VISEMES:
		_w[n] = 0.0
		_v[n] = 0.0
	_ensure_buses()
	_player = AudioStreamPlayer.new()
	_player.bus = &"VoiceBus"
	add_child(_player)
	_player.finished.connect(_on_custom_finished)
	_mic_player = AudioStreamPlayer.new()
	_mic_player.bus = &"Mic"
	add_child(_mic_player)
	var vb := AudioServer.get_bus_index("VoiceBus")
	if vb >= 0:
		for i in AudioServer.get_bus_effect_count(vb):
			var inst := AudioServer.get_bus_effect_instance(vb, i)
			if inst is AudioEffectSpectrumAnalyzerInstance:
				_spectrum = inst
	var mb := AudioServer.get_bus_index("Mic")
	if mb >= 0:
		for i in AudioServer.get_bus_effect_count(mb):
			var eff := AudioServer.get_bus_effect(mb, i)
			if eff is AudioEffectRecord:
				_record = eff
	tts_available = DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH)
	if tts_available:
		DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_STARTED, Callable(self, "_on_utt_started"))
		DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_ENDED, Callable(self, "_on_utt_ended"))
		DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_CANCELED, Callable(self, "_on_utt_canceled"))
		DisplayServer.tts_set_utterance_callback(DisplayServer.TTS_UTTERANCE_BOUNDARY, Callable(self, "_on_utt_boundary"))


func setup(p_api: APIClient, p_models: ModelManager) -> void:
	api = p_api
	models = p_models
	refresh_voices()
	var wanted := str(api.cfg.get("voice_preset", "female_1"))
	select_preset(wanted, false)
	pitch = float(api.cfg.get("tts_pitch", current_preset.pitch))
	rate = float(api.cfg.get("tts_rate", current_preset.rate))


func _ensure_buses() -> void:
	if AudioServer.get_bus_index("VoiceBus") == -1:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, "VoiceBus")
		AudioServer.set_bus_send(i, "Master")
		var sp := AudioEffectSpectrumAnalyzer.new()
		sp.buffer_length = 0.1
		AudioServer.add_bus_effect(i, sp)
	if AudioServer.get_bus_index("Mic") == -1:
		AudioServer.add_bus()
		var j := AudioServer.bus_count - 1
		AudioServer.set_bus_name(j, "Mic")
		AudioServer.set_bus_send(j, "Master")
		AudioServer.set_bus_mute(j, true)
		AudioServer.add_bus_effect(j, AudioEffectRecord.new())


# ================================================================ voices ====

func refresh_voices() -> void:
	voices.clear()
	if tts_available:
		for v in DisplayServer.tts_get_voices():
			var id := str(v.get("id", ""))
			var lang := str(v.get("language", "")).replace("_", "-").to_lower()
			var entry := {"id": id, "name": str(v.get("name", id)), "language": lang,
				"gender": _classify_gender(id, str(v.get("name", ""))), "score": _voice_score(id, lang)}
			voices.append(entry)
	voices.sort_custom(func(a, b): return a.score < b.score)
	voices_refreshed.emit()


func _classify_gender(id: String, vname: String) -> String:
	var low := (id + " " + vname).to_lower()
	if low.contains("female"):
		return "female"
	if low.contains("male"):
		return "male"
	var parts := id.to_lower().split("-")
	for i in parts.size():
		if parts[i] == "x" and i + 1 < parts.size():
			var code := parts[i + 1]
			if FEMALE_CODES.has(code):
				return "female"
			if MALE_CODES.has(code):
				return "male"
	return "unknown"


func _voice_score(id: String, lang: String) -> float:
	var s := 9.0
	if lang.begins_with("hi-in") or lang == "hi":
		s = 0.0
	elif lang.begins_with("en-in"):
		s = 1.0
	elif lang.begins_with("en"):
		s = 3.0
	if id.to_lower().contains("network"):
		s += 0.5           # prefer offline (-local) neural voices
	if id.to_lower().contains("google") or id.to_lower().contains("-x-"):
		s -= 0.2           # Google Speech Services naming
	return s


func voice_by_id(id: String) -> Dictionary:
	for v in voices:
		if v.id == id:
			return v
	return {}


func voice_for_preset(preset: Dictionary) -> String:
	var overrides: Dictionary = api.cfg.get("voice_overrides", {}) if api != null else {}
	var ov := str(overrides.get(preset.id, ""))
	if ov != "" and not voice_by_id(ov).is_empty():
		return ov
	var exact: Array = []
	var loose: Array = []
	for v in voices:
		if v.gender == preset.gender:
			exact.append(v)
		elif v.gender == "unknown":
			loose.append(v)
	var pool: Array = exact if not exact.is_empty() else loose
	if pool.is_empty():
		pool = voices
	if pool.is_empty():
		return ""
	var slot := 0 if str(preset.id).ends_with("_1") else 1
	# prefer a distinct voice per slot but never leave a slot empty
	var ordered: Array = []
	var seen := {}
	for v in pool:
		var key := str(v.id).split("-local")[0].split("-network")[0]
		if not seen.has(key):
			seen[key] = true
			ordered.append(v)
	if slot < ordered.size():
		return ordered[slot].id
	return pool[0].id


func set_voice_override(preset_id: String, voice_id: String) -> void:
	var ov: Dictionary = api.cfg.get("voice_overrides", {})
	ov[preset_id] = voice_id
	api.set_value("voice_overrides", ov)


func select_preset(id: String, persist: bool = true) -> void:
	for p in PRESETS:
		if p.id == id:
			current_preset = p
			pitch = p.pitch
			rate = p.rate
			if persist and api != null:
				api.cfg["voice_preset"] = id
				api.cfg["last_preset_" + str(p.gender)] = id
				api.cfg["tts_pitch"] = pitch
				api.cfg["tts_rate"] = rate
				api.save_config()
			preset_changed.emit(p)
			return


func set_pitch_rate(p: float, r: float) -> void:
	pitch = p
	rate = r
	if api != null:
		api.cfg["tts_pitch"] = p
		api.cfg["tts_rate"] = r
		api.save_config()


## Called when a model with a given gender is equipped (auto-link).
func on_model_changed(gender: String) -> void:
	if api == null or not bool(api.cfg.get("voice_auto_link", true)):
		return
	if current_preset.gender == gender:
		return
	var last := str(api.cfg.get("last_preset_" + gender, ""))
	for p in PRESETS:
		if p.id == last:
			select_preset(last)
			return
	for p in PRESETS:
		if p.gender == gender:
			select_preset(p.id)
			return


func get_persona() -> Dictionary:
	return {"name": current_preset.name, "gender": current_preset.gender, "tone": current_preset.tone}


# ============================================================== speaking ====

func is_speaking() -> bool:
	return _active or _custom_playing


func get_full_text() -> String:
	return _full_text


func speak(text: String) -> bool:
	var clean := text.strip_edges()
	if clean == "":
		return false
	if is_speaking():
		stop()
	_full_text = clean
	if api != null and bool(api.cfg.get("custom_tts_enabled", false)):
		_speak_custom(clean)
		return true
	if not tts_available or voices.is_empty():
		return false
	var vid := voice_for_preset(current_preset)
	var chunks := _split_sentences(clean)
	_sentences.clear()
	_active = true
	_idle_time = 0.0
	_cur_text = chunks[0]
	_cursor = 0.0
	for i in chunks.size():
		var uid := _base_id + i
		_sentences[uid] = chunks[i]
		_last_id = uid
		DisplayServer.tts_speak(chunks[i], vid, 100, clampf(pitch, 0.0, 2.0), clampf(rate, 0.1, 10.0), uid, false)
	_base_id += chunks.size() + 1
	speech_started.emit(clean)
	return true


func _split_sentences(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var buf := ""
	for ch in text:
		buf += ch
		if ch in [".", "!", "?", "\n", "।", "…"] and buf.strip_edges().length() >= 12:
			out.append(buf.strip_edges())
			buf = ""
	if buf.strip_edges() != "":
		if out.size() > 0 and buf.strip_edges().length() < 6:
			out[out.size() - 1] = out[out.size() - 1] + " " + buf.strip_edges()
		else:
			out.append(buf.strip_edges())
	if out.is_empty():
		out.append(text)
	return out


## Barge-in. Returns the text that was being spoken.
func stop() -> String:
	var was := is_speaking()
	var txt := _full_text
	if tts_available:
		DisplayServer.tts_stop()
	if _player != null and _player.playing:
		_player.stop()
	_custom_playing = false
	_active = false
	_sentences.clear()
	_reset_visemes()
	if was:
		speech_finished.emit(false)
	return txt


func _reset_visemes() -> void:
	for n in VISEMES:
		_w[n] = 0.0
		_v[n] = 0.0
		if models != null:
			models.set_morph(n, 0.0)


func _on_utt_started(id: int) -> void:
	if _sentences.has(id):
		_cur_text = _sentences[id]
		_cursor = 0.0
		_idle_time = 0.0


func _on_utt_ended(id: int) -> void:
	if not _sentences.has(id):
		return
	sentence_finished.emit()
	if id == _last_id and _active:
		_active = false
		_sentences.clear()
		speech_finished.emit(true)


func _on_utt_canceled(id: int) -> void:
	if id == _last_id and _active:
		_active = false
		_sentences.clear()
		speech_finished.emit(false)


func _on_utt_boundary(a: Variant = 0, b: Variant = -1) -> void:
	var pos := int(a)
	if int(b) != -1 and _sentences.has(int(a)) and not _sentences.has(int(b)):
		pos = int(b)
	_cursor = float(pos)
	_idle_time = 0.0


# ======================================================== custom HTTP TTS ====

func _speak_custom(text: String) -> void:
	_active = false
	var res: Dictionary = await api.custom_tts(text)
	if not res.ok:
		speech_finished.emit(false)
		push_warning("Custom TTS failed: " + str(res.error))
		return
	var stream := decode_audio(res.audio)
	if stream == null:
		speech_finished.emit(false)
		push_warning("Custom TTS returned an unsupported audio format")
		return
	_player.stream = stream
	_player.play()
	_custom_playing = true
	speech_started.emit(text)


func _on_custom_finished() -> void:
	if _custom_playing:
		_custom_playing = false
		_reset_visemes()
		sentence_finished.emit()
		speech_finished.emit(true)


static func decode_audio(b: PackedByteArray) -> AudioStream:
	if b.size() < 16:
		return null
	var head := b.slice(0, 4).get_string_from_ascii()
	if head == "RIFF":
		return _parse_wav(b)
	if head == "OggS":
		return AudioStreamOggVorbis.load_from_buffer(b)
	if head.begins_with("ID3") or (b[0] == 0xFF and (b[1] & 0xE0) == 0xE0):
		var mp3 := AudioStreamMP3.new()
		mp3.data = b
		return mp3
	return null


static func _parse_wav(b: PackedByteArray) -> AudioStreamWAV:
	var pos := 12
	var channels := 1
	var mix_rate := 22050
	var bits := 16
	var fmt_tag := 1
	var data := PackedByteArray()
	while pos + 8 <= b.size():
		var cid := b.slice(pos, pos + 4).get_string_from_ascii()
		var sz := b.decode_u32(pos + 4)
		var body := pos + 8
		if cid == "fmt ":
			fmt_tag = b.decode_u16(body)
			channels = b.decode_u16(body + 2)
			mix_rate = b.decode_u32(body + 4)
			bits = b.decode_u16(body + 14)
		elif cid == "data":
			data = b.slice(body, mini(body + sz, b.size()))
			break
		pos = body + sz + (sz & 1)
	if data.is_empty() or fmt_tag != 1 or (bits != 16 and bits != 8):
		return null
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS if bits == 16 else AudioStreamWAV.FORMAT_8_BITS
	s.mix_rate = mix_rate
	s.stereo = channels == 2
	s.data = data
	return s


# ============================================================ microphone ====

func has_mic_permission() -> bool:
	if OS.get_name() != "Android":
		return true
	for p in OS.get_granted_permissions():
		if str(p).ends_with("RECORD_AUDIO"):
			return true
	return false


func start_recording() -> bool:
	if _record == null:
		return false
	if not has_mic_permission():
		OS.request_permission("RECORD_AUDIO")
		return false
	if _mic_player.stream == null:
		_mic_player.stream = AudioStreamMicrophone.new()
	_mic_player.play()
	_record.set_recording_active(true)
	return true


func stop_recording() -> PackedByteArray:
	if _record == null:
		return PackedByteArray()
	_record.set_recording_active(false)
	_mic_player.stop()
	var rec: AudioStreamWAV = _record.get_recording()
	if rec == null:
		return PackedByteArray()
	var path := "user://tmp/rec.wav"
	DirAccess.make_dir_recursive_absolute("user://tmp")
	if rec.save_to_wav(path) != OK:
		return PackedByteArray()
	return FileAccess.get_file_as_bytes(path)


func is_recording() -> bool:
	return _record != null and _record.is_recording_active()


# ============================================================== lip-sync ====

func _process(delta: float) -> void:
	delta = minf(delta, 0.05)
	var targets := {"jawOpen": 0.0, "aa": 0.0, "oh": 0.0, "ee": 0.0, "mouthFunnel": 0.0}
	var speaking_native := tts_available and DisplayServer.tts_is_speaking()
	if _active:
		_idle_time += delta
		if not speaking_native and _idle_time > 1.5:
			# safety net: the OS engine went quiet without reporting the end
			_active = false
			_sentences.clear()
			speech_finished.emit(true)
		elif speaking_native:
			_idle_time = 0.0
			_cursor += delta * 14.0 * clampf(rate, 0.5, 2.0)
			targets = _targets_from_text()
	elif _custom_playing and _spectrum != null:
		targets = _targets_from_spectrum()
	_step_visemes(targets, delta)


func _targets_from_text() -> Dictionary:
	var t := {"jawOpen": 0.0, "aa": 0.0, "oh": 0.0, "ee": 0.0, "mouthFunnel": 0.0}
	if _cur_text == "":
		return t
	var i := clampi(int(_cursor), 0, _cur_text.length() - 1)
	var ch := _cur_text.substr(i, 1).to_lower()
	match ch:
		"a", "ā":
			t.jawOpen = 0.7; t.aa = 0.9
		"o":
			t.jawOpen = 0.5; t.oh = 0.85
		"u":
			t.jawOpen = 0.3; t.mouthFunnel = 0.85
		"e", "i", "y":
			t.jawOpen = 0.3; t.ee = 0.75
		"m", "b", "p":
			pass
		" ", ",", ".", "!", "?", "।", "…", "\n":
			t.jawOpen = 0.04
		_:
			if ch.unicode_at(0) > 0x7F:
				# non-latin (Devanagari etc.): cycle through shapes deterministically
				var k := ch.unicode_at(0) % 4
				if k == 0:
					t.jawOpen = 0.6; t.aa = 0.8
				elif k == 1:
					t.jawOpen = 0.35; t.ee = 0.7
				elif k == 2:
					t.jawOpen = 0.45; t.oh = 0.7
				else:
					t.jawOpen = 0.2
			else:
				t.jawOpen = 0.16
	return t


func _targets_from_spectrum() -> Dictionary:
	var low: float = _spectrum.get_magnitude_for_frequency_range(150.0, 800.0).length()
	var mid: float = _spectrum.get_magnitude_for_frequency_range(800.0, 1800.0).length()
	var high: float = _spectrum.get_magnitude_for_frequency_range(1800.0, 4500.0).length()
	var total := low + mid + high
	var level := clampf((linear_to_db(maxf(total, 0.000001)) + 48.0) / 30.0, 0.0, 1.0)
	var t := {"jawOpen": level * 0.8, "aa": 0.0, "oh": 0.0, "ee": 0.0, "mouthFunnel": 0.0}
	if total > 0.0001:
		t.aa = level * clampf(low / total * 1.6, 0.0, 1.0)
		t.oh = level * clampf(mid / total * 1.2, 0.0, 1.0) * 0.8
		t.ee = level * clampf(high / total * 2.0, 0.0, 1.0)
	return t


func _step_visemes(targets: Dictionary, delta: float) -> void:
	const K := 650.0
	var c := 2.0 * sqrt(K) * 0.85
	for n in VISEMES:
		var x: float = _w[n]
		var v: float = _v[n]
		v += (K * (float(targets[n]) - x) - c * v) * delta
		x = clampf(x + v * delta, 0.0, 1.0)
		_w[n] = x
		_v[n] = v
		if models != null:
			models.set_morph(n, x)
