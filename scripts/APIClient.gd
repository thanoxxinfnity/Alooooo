class_name APIClient
extends Node
## Config store + every HTTP call of the app (LLM, models list, Whisper STT,
## custom TTS, Sketchfab, raw downloads). All requests go through `request()`.

signal config_changed

const CONFIG_PATH := "user://myra_config.json"

const DEFAULTS := {
	"base_url": "",
	"api_key": "",
	"model": "",
	"headers": {},
	"sketchfab_key": "",
	"whisper_url": "",
	"whisper_key": "",
	"whisper_model": "whisper-1",
	"custom_tts_enabled": false,
	"custom_tts_url": "",
	"custom_tts_key": "",
	"custom_tts_model": "",
	"custom_tts_voice": "",
	"tts_pitch": 1.06,
	"tts_rate": 0.98,
	"voice_preset": "female_1",
	"voice_auto_link": true,
	"voice_overrides": {},
	"last_preset_female": "female_1",
	"last_preset_male": "male_1",
	"proactive": true,
	"active_model": "",
	"flip_facing": false,
	"ragdoll": false,
	"springs": true,
	"haptics": true,
	"quality": "auto",
	"relationship": "partner",
	"user_name": "",
	"pet_name": "",
	"traits": ["caring", "playful", "shy", "romantic"],
	"greet_on_open": true,
	"spring_strength": 1.0,
	"cfg_version": 3,
}

var cfg: Dictionary = DEFAULTS.duplicate(true)


func _ready() -> void:
	load_config()


# ----------------------------------------------------------------- config --

func load_config() -> void:
	cfg = DEFAULTS.duplicate(true)
	if not FileAccess.file_exists(CONFIG_PATH):
		return
	var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		for k in parsed.keys():
			cfg[k] = parsed[k]
		if int(parsed.get("cfg_version", 0)) < 3:
			cfg["ragdoll"] = false          # older builds saved ragdoll=true, which distorted models
			cfg["cfg_version"] = 3
	config_changed.emit()


func save_config() -> void:
	var f := FileAccess.open(CONFIG_PATH, FileAccess.WRITE)
	if f == null:
		push_warning("Cannot write " + CONFIG_PATH)
		return
	f.store_string(JSON.stringify(cfg, "\t"))
	f.close()
	config_changed.emit()


func set_value(key: String, value: Variant, save: bool = true) -> void:
	cfg[key] = value
	if save:
		save_config()


func is_configured() -> bool:
	return str(cfg.base_url).strip_edges() != "" and str(cfg.model).strip_edges() != ""


func whisper_configured() -> bool:
	return str(cfg.whisper_url).strip_edges() != ""


# ---------------------------------------------------------------- generic --

func request(url: String, method: int, headers: PackedStringArray, body: PackedByteArray = PackedByteArray(), timeout: float = 60.0) -> Dictionary:
	var req := HTTPRequest.new()
	req.timeout = timeout
	req.use_threads = true
	req.download_chunk_size = 262144
	add_child(req)
	var err: int = req.request_raw(url, headers, method, body)
	if err != OK:
		req.queue_free()
		return {"ok": false, "code": 0, "body": PackedByteArray(), "error": "Request could not start: " + error_string(err)}
	var res: Array = await req.request_completed
	req.queue_free()
	var result: int = res[0]
	var code: int = res[1]
	var bytes: PackedByteArray = res[3]
	var out := {"ok": false, "code": code, "body": bytes, "error": ""}
	if result != HTTPRequest.RESULT_SUCCESS:
		out.error = "Network error (%s)" % _result_name(result)
	elif code < 200 or code >= 300:
		out.error = "HTTP %d: %s" % [code, _extract_error(bytes)]
	else:
		out.ok = true
	return out


func _result_name(r: int) -> String:
	match r:
		HTTPRequest.RESULT_CANT_CONNECT: return "cannot connect"
		HTTPRequest.RESULT_CANT_RESOLVE: return "cannot resolve host"
		HTTPRequest.RESULT_CONNECTION_ERROR: return "connection error"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR: return "TLS handshake failed"
		HTTPRequest.RESULT_NO_RESPONSE: return "no response"
		HTTPRequest.RESULT_TIMEOUT: return "timeout"
		_: return "code %d" % r


func _extract_error(bytes: PackedByteArray) -> String:
	var txt := bytes.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_DICTIONARY:
		var e: Variant = parsed.get("error", parsed.get("detail", parsed.get("message", "")))
		if typeof(e) == TYPE_DICTIONARY:
			return str(e.get("message", e))
		if str(e) != "":
			return str(e)
	elif typeof(parsed) == TYPE_ARRAY and parsed.size() > 0 and typeof(parsed[0]) == TYPE_DICTIONARY:
		var e2: Variant = parsed[0].get("error", {})
		if typeof(e2) == TYPE_DICTIONARY:
			return str(e2.get("message", e2))
	return txt.substr(0, 240)


func parse_json(bytes: PackedByteArray) -> Variant:
	return JSON.parse_string(bytes.get_string_from_utf8())


# ------------------------------------------------------------- LLM (chat) --

func base_url() -> String:
	var u: String = str(cfg.base_url).strip_edges()
	while u.ends_with("/"):
		u = u.trim_suffix("/")
	for suffix in ["/chat/completions", "/models"]:
		if u.ends_with(suffix):
			u = u.trim_suffix(suffix)
	return u


func build_headers(json_body: bool = true) -> PackedStringArray:
	var map := {}
	if json_body:
		map["Content-Type"] = "application/json"
	map["Accept"] = "application/json"
	var key: String = str(cfg.api_key).strip_edges()
	if key != "":
		map["Authorization"] = "Bearer " + key
	var custom: Variant = cfg.get("headers", {})
	if typeof(custom) == TYPE_DICTIONARY:
		for k in custom.keys():
			var ks: String = str(k).strip_edges()
			if ks == "":
				continue
			# user supplied headers override defaults (case-insensitive)
			for existing in map.keys():
				if str(existing).to_lower() == ks.to_lower():
					map.erase(existing)
					break
			map[ks] = str(custom[k])
	var out := PackedStringArray()
	for k in map.keys():
		out.append("%s: %s" % [k, map[k]])
	return out


func chat(messages: Array, max_tokens: int = 420, temperature: float = 0.85) -> Dictionary:
	if not is_configured():
		return {"ok": false, "text": "", "error": "LLM is not configured. Open Settings > API and set Base URL and Model."}
	var body := {
		"model": cfg.model,
		"messages": messages,
		"temperature": temperature,
		"max_tokens": max_tokens,
	}
	var res: Dictionary = await request(base_url() + "/chat/completions", HTTPClient.METHOD_POST, build_headers(), JSON.stringify(body).to_utf8_buffer(), 90.0)
	if not res.ok:
		return {"ok": false, "text": "", "error": res.error}
	var data: Variant = parse_json(res.body)
	if typeof(data) != TYPE_DICTIONARY or not data.has("choices") or data.choices.is_empty():
		return {"ok": false, "text": "", "error": "Unexpected LLM response format"}
	var msg: Variant = data.choices[0].get("message", {})
	var content: Variant = msg.get("content", "") if typeof(msg) == TYPE_DICTIONARY else ""
	var text := ""
	if typeof(content) == TYPE_ARRAY:
		for part in content:
			if typeof(part) == TYPE_DICTIONARY:
				text += str(part.get("text", ""))
	else:
		text = str(content)
	if text.strip_edges() == "":
		return {"ok": false, "text": "", "error": "The model returned an empty reply"}
	return {"ok": true, "text": text, "error": ""}


func fetch_models() -> Dictionary:
	if str(cfg.base_url).strip_edges() == "":
		return {"ok": false, "models": [], "error": "Set the Base URL first"}
	var res: Dictionary = await request(base_url() + "/models", HTTPClient.METHOD_GET, build_headers(false), PackedByteArray(), 30.0)
	if not res.ok:
		return {"ok": false, "models": [], "error": res.error}
	var data: Variant = parse_json(res.body)
	var ids: Array = []
	var list: Variant = []
	if typeof(data) == TYPE_DICTIONARY:
		list = data.get("data", data.get("models", []))
	elif typeof(data) == TYPE_ARRAY:
		list = data
	if typeof(list) == TYPE_ARRAY:
		for m in list:
			if typeof(m) == TYPE_DICTIONARY:
				var id := str(m.get("id", m.get("name", "")))
				if id.begins_with("models/"):
					id = id.trim_prefix("models/")
				if id != "":
					ids.append(id)
			elif typeof(m) == TYPE_STRING:
				ids.append(m)
	ids.sort()
	if ids.is_empty():
		return {"ok": false, "models": [], "error": "No models returned by /models"}
	return {"ok": true, "models": ids, "error": ""}


# ---------------------------------------------------------- Whisper (STT) --

func transcribe(wav: PackedByteArray) -> Dictionary:
	var url: String = str(cfg.whisper_url).strip_edges()
	if url == "":
		return {"ok": false, "text": "", "error": "Whisper endpoint not set (Settings > API)"}
	if wav.is_empty():
		return {"ok": false, "text": "", "error": "Empty recording"}
	var boundary := "----MyraaBoundary%d" % Time.get_ticks_usec()
	var body := PackedByteArray()
	body.append_array(_form_field(boundary, "model", str(cfg.whisper_model)))
	body.append_array(_form_field(boundary, "response_format", "json"))
	var head := "--%s\r\nContent-Disposition: form-data; name=\"file\"; filename=\"speech.wav\"\r\nContent-Type: audio/wav\r\n\r\n" % boundary
	body.append_array(head.to_utf8_buffer())
	body.append_array(wav)
	body.append_array(("\r\n--%s--\r\n" % boundary).to_utf8_buffer())
	var headers := PackedStringArray(["Content-Type: multipart/form-data; boundary=" + boundary, "Accept: application/json"])
	var key: String = str(cfg.whisper_key).strip_edges()
	if key != "":
		headers.append("Authorization: Bearer " + key)
	var res: Dictionary = await request(url, HTTPClient.METHOD_POST, headers, body, 90.0)
	if not res.ok:
		return {"ok": false, "text": "", "error": res.error}
	var data: Variant = parse_json(res.body)
	var text := ""
	if typeof(data) == TYPE_DICTIONARY:
		text = str(data.get("text", "")).strip_edges()
	else:
		text = res.body.get_string_from_utf8().strip_edges()
	if text == "":
		return {"ok": false, "text": "", "error": "No speech recognised"}
	return {"ok": true, "text": text, "error": ""}


func _form_field(boundary: String, field: String, value: String) -> PackedByteArray:
	return ("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % [boundary, field, value]).to_utf8_buffer()


# --------------------------------------------------------- custom HTTP TTS --

func custom_tts(text: String) -> Dictionary:
	var url: String = str(cfg.custom_tts_url).strip_edges()
	if url == "":
		return {"ok": false, "audio": PackedByteArray(), "error": "Custom TTS URL not set"}
	var payload := {"input": text, "response_format": "mp3"}
	if str(cfg.custom_tts_model) != "":
		payload["model"] = cfg.custom_tts_model
	if str(cfg.custom_tts_voice) != "":
		payload["voice"] = cfg.custom_tts_voice
	var headers := PackedStringArray(["Content-Type: application/json"])
	var key: String = str(cfg.custom_tts_key).strip_edges()
	if key != "":
		headers.append("Authorization: Bearer " + key)
	var res: Dictionary = await request(url, HTTPClient.METHOD_POST, headers, JSON.stringify(payload).to_utf8_buffer(), 60.0)
	if not res.ok:
		return {"ok": false, "audio": PackedByteArray(), "error": res.error}
	return {"ok": true, "audio": res.body, "error": ""}


# ---------------------------------------------------------------- Sketchfab --

func sketchfab_headers() -> PackedStringArray:
	var h := PackedStringArray(["Accept: application/json"])
	var token: String = str(cfg.sketchfab_key).strip_edges()
	if token != "":
		h.append("Authorization: Token " + token)
	return h
