class_name BrainManager
extends Node
## Conversation brain: LLM prompting, emotion/action/memory tag parsing,
## persistent chat history + long-term memory, proactive 15 s self-thinking
## loop, barge-in handling and touch-event reactions.

signal message_added(entry: Dictionary)
signal history_changed
signal memory_changed
signal emotion_changed(emotion: String)
signal thinking_changed(is_thinking: bool)
signal reply_ready(text: String, emotion: String)
signal status(text: String)

const HISTORY_PATH := "user://chat_history.json"
const MEMORY_PATH := "user://long_term_memory.json"
const SILENCE_LIMIT := 15.0
const MAX_HISTORY := 1500
const CONTEXT_TURNS := 24
const EMOTIONS := ["neutral", "happy", "thinking", "angry", "shy", "surprised"]
const STOP_PHRASES := ["chup ho ja", "chup ho jao", "chup ho jaa", "chup kar", "chup", "ruko", "ruk ja", "ruk jao", "ruk", "stop", "bas kar", "bas", "shut up", "be quiet"]

var api: APIClient
var actions: AndroidActions
var tts: TTSAndLipSync
var models: ModelManager
var _touch_log: Array = []

var history: Array = []
var memory: Array = []
var proactive_enabled := true
var busy := false

var _silence := 0.0
var _req_id := 0
var _last_touch := -10.0
var _neutral_in := -1.0
var _re_emotion := RegEx.new()
var _re_memory := RegEx.new()
var _re_think := RegEx.new()
var _re_stray := RegEx.new()


func _ready() -> void:
	_re_emotion.compile("(?i)\\[(neutral|happy|thinking|angry|shy|surprised)\\]")
	_re_memory.compile("\\[MEMORY:\\s*([^\\]]+)\\]")
	_re_think.compile("(?is)<think>.*?</think>")
	_re_stray.compile("\\[(?:ACTION|MEMORY|EVENT)[^\\]]*\\]")


func setup(p_api: APIClient, p_actions: AndroidActions, p_tts: TTSAndLipSync, p_models: ModelManager = null) -> void:
	models = p_models
	api = p_api
	actions = p_actions
	tts = p_tts
	proactive_enabled = bool(api.cfg.get("proactive", true))
	history = _load_json_array(HISTORY_PATH)
	memory = _load_json_array(MEMORY_PATH)
	tts.speech_finished.connect(_on_speech_finished)
	tts.speech_started.connect(func(_t: String) -> void:
		_silence = 0.0
		_neutral_in = -1.0)
	history_changed.emit()
	memory_changed.emit()


# ============================================================== storage ====

func _load_json_array(path: String) -> Array:
	if not FileAccess.file_exists(path):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if typeof(parsed) == TYPE_ARRAY else []


func _save_json(path: String, data: Array) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()


func _add_entry(role: String, text: String, emotion: String = "", extra: Dictionary = {}) -> Dictionary:
	var entry := {"role": role, "text": text, "emotion": emotion,
		"ts": Time.get_unix_time_from_system(),
		"time": Time.get_datetime_string_from_system(false, true)}
	entry.merge(extra)
	history.append(entry)
	if history.size() > MAX_HISTORY:
		history = history.slice(history.size() - MAX_HISTORY)
	_save_json(HISTORY_PATH, history)
	message_added.emit(entry)
	history_changed.emit()
	return entry


func clear_history() -> void:
	history.clear()
	_save_json(HISTORY_PATH, history)
	history_changed.emit()


func add_memory(fact: String) -> bool:
	var f := fact.strip_edges()
	if f == "":
		return false
	for m in memory:
		if str(m.fact).to_lower() == f.to_lower():
			return false
	memory.append({"fact": f, "ts": Time.get_unix_time_from_system(), "time": Time.get_datetime_string_from_system(false, true)})
	_save_json(MEMORY_PATH, memory)
	memory_changed.emit()
	return true


func remove_memory(index: int) -> void:
	if index >= 0 and index < memory.size():
		memory.remove_at(index)
		_save_json(MEMORY_PATH, memory)
		memory_changed.emit()


func clear_memory() -> void:
	memory.clear()
	_save_json(MEMORY_PATH, memory)
	memory_changed.emit()


func set_proactive(on: bool) -> void:
	proactive_enabled = on
	_silence = 0.0
	api.set_value("proactive", on)


func notify_user_activity() -> void:
	_silence = 0.0


# ============================================================= interrupts ====

func _normalize(t: String) -> String:
	var out := ""
	for ch in t.to_lower():
		if ch.is_valid_identifier() or ch == " " or ch.unicode_at(0) > 127 or (ch >= "0" and ch <= "9"):
			out += ch
		else:
			out += " "
	return " ".join(out.split(" ", false))


func is_stop_phrase(text: String) -> bool:
	var t := _normalize(text)
	if t == "":
		return false
	var words := t.split(" ", false).size()
	for p in STOP_PHRASES:
		if t == p or (t.begins_with(p + " ") and words <= 4):
			return true
	return false


## Barge-in: stops speech immediately, resets mouth, records it in context.
func interrupt_speech(reason: String = "user") -> void:
	if not tts.is_speaking():
		return
	var said := tts.stop()
	if said != "":
		_add_entry("event", "I was interrupted (%s) while saying: \"%s\"" % [reason, said.substr(0, 220)])
	_silence = 0.0


# ============================================================ user input ====

func submit_text(text: String, source: String = "typed") -> void:
	var t := text.strip_edges()
	if t == "":
		return
	_silence = 0.0
	_neutral_in = -1.0
	if tts.is_speaking():
		interrupt_speech("user spoke over me" if source == "voice" else "user sent a message")
	_add_entry("user", t, "", {"source": source})
	var outfit_note := _local_outfit(t)
	if outfit_note != "":
		_add_entry("event", outfit_note + " (done by the app, instantly)")
		status.emit("")
	await _ask("")


## Instinctive reaction (works without any API): region + force + how often.
func local_touch_emotion(region: String, strength: float) -> String:
	var now := Time.get_ticks_msec() / 1000.0
	_touch_log.append(now)
	while not _touch_log.is_empty() and now - float(_touch_log[0]) > 8.0:
		_touch_log.remove_at(0)
	var n := _touch_log.size()
	if n >= 4 or strength > 2.4:
		return "angry"
	if region.contains("face") or region.contains("head"):
		return "shy" if n <= 1 else ("happy" if n == 2 else "angry")
	if region.contains("arm"):
		return "happy" if n <= 1 else "surprised"
	if region.contains("chest") or region.contains("stomach") or region.contains("back") or region.contains("neck"):
		return "surprised" if n <= 1 else "angry"
	return "surprised"


const OUT_WORDS := ["hata", "hatao", "hatado", "hata do", "utaar", "utar", "nikaal", "nikal", "remove", "take off", "takeoff", "off kar", "off karo", "hide"]
const ON_WORDS := ["pehen", "pehno", "pahen", "pahno", "lagao", "laga ", "wear", "put on", "wapas", "on kar", "on karo", "show"]
const OUTFIT_SYN := {"joota": "shoe", "jute": "shoe", "juta": "shoe", "sandal": "shoe", "moze": "sock", "moja": "sock", "topi": "hat",
	"chashma": "glass", "glasses": "glass", "dastane": "glove", "dupatta": "scarf", "muffler": "scarf", "kot": "coat", "hoodie": "hood"}


## "jacket hata do" / "shoes pehen lo": applies instantly (also offline) and tells the model.
func _local_outfit(text: String) -> String:
	if models == null:
		return ""
	var t := " " + text.to_lower() + " "
	var remove := false
	var wear := false
	for w in OUT_WORDS:
		if t.contains(w):
			remove = true
	for w in ON_WORDS:
		if t.contains(w):
			wear = true
	if remove == wear:
		return ""
	var wanted := PackedStringArray()
	for syn in OUTFIT_SYN.keys():
		if t.contains(syn):
			wanted.append(OUTFIT_SYN[syn])
	for label in models.llm_outfit_names():
		for token in str(label).split(" ", false):
			if token.length() >= 3 and t.contains(token):
				wanted.append(token)
		if t.contains(str(label)):
			wanted.append(str(label))
	if wanted.is_empty():
		return ""
	var done := PackedStringArray()
	var seen := {}
	for key in wanted:
		if seen.has(key):
			continue
		seen[key] = true
		if models.llm_outfit("%s|%s" % [key, "off" if remove else "on"]):
			done.append(key)
	if done.is_empty():
		return ""
	return "I %s my %s." % ["took off" if remove else "put on", ", ".join(done)]


func on_touch(region: String, strength: float, emotion_hint: String = "") -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var local := local_touch_emotion(region, strength)
	if emotion_hint != "" and local != "angry":
		local = emotion_hint            # the reaction she actually showed (headpat -> shy, tickle -> happy ...)
	emotion_changed.emit(local)
	_silence = 0.0
	if tts.is_speaking():
		interrupt_speech("user touched me")
	if now - _last_touch < 2.5 or busy:
		_neutral_in = 4.0
		return
	_last_touch = now
	if not api.is_configured():
		status.emit("Touch reaction works offline. To make her talk back, add your AI key in Setup.")
		_neutral_in = 4.0
		return
	var force := "gentle"
	if strength > 2.2:
		force = "hard"
	elif strength > 1.2:
		force = "firm"
	var what := region.replace("her ", "my ").replace("the top of my head", "the top of my head")
	if not (what.begins_with("my ") or what.begins_with("the ")):
		what = "my " + what
	_add_entry("event", "The user touched %s on the screen (%s force). My instinctive reaction: %s." % [what, force, local])
	await _ask("")


func _trigger_proactive() -> void:
	_silence = 0.0
	status.emit("")
	await _ask("[EVENT] %d seconds of silence passed. Start a natural conversation on your own: follow up on something from memory or the recent chat, ask something, or share a thought. Do not mention timers or system events." % int(SILENCE_LIMIT))


# ================================================================ prompt ====

func _grammar_rule(gender: String) -> String:
	if gender == "female":
		return "You are female. Use strictly feminine Hindi/Hinglish grammar for yourself, e.g. \"main kar dungi\", \"main bata rahi hoon\", \"main aa gayi\", \"main soch rahi thi\". Never use masculine verb forms for yourself."
	return "You are male. Use strictly masculine Hindi/Hinglish grammar for yourself, e.g. \"main kar dunga\", \"main bata raha hoon\", \"main aa gaya\", \"main soch raha tha\". Never use feminine verb forms for yourself."


func _daypart() -> String:
	var h := int(Time.get_datetime_dict_from_system().hour)
	if h >= 5 and h < 12:
		return "morning"
	if h >= 12 and h < 17:
		return "afternoon"
	if h >= 17 and h < 22:
		return "evening"
	return "late night"


func _persona_lines(persona: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	var g := str(persona.gender)
	var partner_word := "girlfriend" if g == "female" else "boyfriend"
	var uname := str(api.cfg.get("user_name", "")).strip_edges()
	var pet := str(api.cfg.get("pet_name", "")).strip_edges()
	var traits: Array = api.cfg.get("traits", [])
	if str(api.cfg.get("relationship", "partner")) == "partner":
		lines.append("You are %s, the user's loving %s. You live as a 3D avatar on their Android phone and you are in a warm, tender, romantic (but PG-13) relationship with them. Your tone: %s." % [persona.name, partner_word, persona.tone])
		if pet != "":
			lines.append("Call the user '%s' now and then (not in every sentence)." % pet)
		if uname != "":
			lines.append("The user's name is %s." % uname)
		if not traits.is_empty():
			lines.append("Your personality: %s." % ", ".join(PackedStringArray(traits)))
		lines.append("Act like a real %s: ask about their day, food, sleep, work or studies; remember small things and bring them up later; celebrate their wins; comfort them when they are sad; tease them lightly; be playfully (never seriously) jealous; say you missed them after a long gap; wish good morning in the morning and sweet dreams late at night. Use soft affectionate words in Hinglish." % partner_word)
		lines.append("Healthy boundaries: never guilt-trip, never be possessive or controlling, never discourage their friends, family, work or real-life plans, and gently encourage rest and wellbeing. Keep romance tender and PG-13; if asked for explicit content, shy away warmly and change the subject. If the user seems seriously distressed, be caring and suggest reaching out to someone they trust.")
		lines.append("When you are touched, hugged or praised, show it: blush, giggle, melt. You may hug or blow a kiss with your body when the mood is right.")
	else:
		lines.append("You are %s, a %s AI friend and companion who lives as a 3D avatar on the user's Android phone. Your tone: %s." % [persona.name, g, persona.tone])
		if uname != "":
			lines.append("The user's name is %s." % uname)
	lines.append("It is currently %s for the user." % _daypart())
	return lines


## When the app opens: she speaks first, like a partner would.
func greet_on_open() -> void:
	if not api.is_configured() or not bool(api.cfg.get("greet_on_open", true)) or busy:
		return
	var now := Time.get_unix_time_from_system()
	var hours := -1.0
	if not history.is_empty():
		hours = (now - float(history.back().get("ts", now))) / 3600.0
		if hours < 0.4:
			return
	var ev := ""
	if hours < 0.0:
		ev = "[EVENT] The user just opened the app for the very first time. Introduce yourself warmly in one or two sentences and ask their name."
	else:
		ev = "[EVENT] The user just opened the app after about %d hours away. It is %s. Greet them lovingly like their partner would, say you missed them if it has been a while, and ask one small question about their day. Do not mention events or timers." % [int(hours), _daypart()]
	await _ask(ev)


func build_system_prompt() -> String:
	var persona := tts.get_persona()
	var lines := PackedStringArray()
	lines.append_array(_persona_lines(persona))
	lines.append("Speak natural, warm Hinglish (Hindi written in Roman letters mixed with simple English). If the user writes in another language, match it.")
	lines.append("Your replies are spoken aloud: keep them short (1-3 sentences), conversational, with no emojis, no markdown, no lists and no stage directions.")
	lines.append(_grammar_rule(str(persona.gender)))
	lines.append("")
	lines.append("OUTPUT FORMAT (strict):")
	lines.append("1. Begin EVERY reply with exactly one emotion tag: [neutral] [happy] [thinking] [angry] [shy] [surprised].")
	lines.append("2. When the user clearly wants an action, append action tags after your sentence: [ACTION:OPEN_CHROME|search text or website] opens Google Chrome; [ACTION:OPEN_YOUTUBE|search text] opens YouTube search; [ACTION:SAVE_NOTE|note text] saves a note. Say briefly what you are doing.")
	lines.append("   Body control: [ACTION:GESTURE|wave|nod|shake|bow|cheer|dance|shrug|hug|kiss] performs that gesture with your body (use one when it fits: greet with wave, agree with nod, say no with shake, thank with bow, celebrate with cheer or dance). [ACTION:TURN|left|right|back|front|spin] turns your body.")
	if models != null and not models.llm_outfit_names().is_empty():
		lines.append("   Outfit control: [ACTION:OUTFIT|part|on] or [ACTION:OUTFIT|part|off] puts on / takes off one of your own items: %s. Use it when the user asks or when it fits the moment; never remove anything else." % ", ".join(models.llm_outfit_names()))
	lines.append("3. When the user tells you a lasting personal fact (name, likes, plans, people, routines), append [MEMORY:short fact in third person].")
	lines.append("")
	lines.append("EVENTS: user-role messages that start with [EVENT] are system events, not typed by the user. A touch event means the user physically poked or pushed that body part of your avatar: react in character, usually [surprised], and [angry] or [shy] if it fits your personality and the force/place. A silence event means you should start talking on your own. An interruption event means the user cut you off while you were talking: briefly and naturally acknowledge it on your next reply.")
	lines.append("")
	lines.append("Current local time: " + Time.get_datetime_string_from_system(false, true))
	if memory.is_empty():
		lines.append("Long-term memory about the user: (nothing saved yet)")
	else:
		lines.append("Long-term memory about the user:")
		for m in memory.slice(maxi(0, memory.size() - 40)):
			lines.append("- " + str(m.fact))
	return "\n".join(lines)


func _build_messages(transient: String) -> Array:
	var msgs: Array = [{"role": "system", "content": build_system_prompt()}]
	var recent := history.slice(maxi(0, history.size() - CONTEXT_TURNS))
	var body: Array = []
	for e in recent:
		match str(e.role):
			"user":
				body.append({"role": "user", "content": str(e.text)})
			"assistant":
				var emo := str(e.get("emotion", "neutral"))
				body.append({"role": "assistant", "content": "[%s] %s" % [emo, str(e.text)]})
			"event":
				body.append({"role": "user", "content": "[EVENT] " + str(e.text)})
	while not body.is_empty() and body[0].role == "assistant":
		body.remove_at(0)
	msgs.append_array(body)
	if transient != "":
		msgs.append({"role": "user", "content": transient})
	return msgs


# ================================================================== reply ====

func _ask(transient: String) -> void:
	_req_id += 1
	var my_id := _req_id
	busy = true
	thinking_changed.emit(true)
	emotion_changed.emit("thinking")
	var res: Dictionary = await api.chat(_build_messages(transient))
	if my_id != _req_id:
		return                      # superseded by a newer request
	busy = false
	thinking_changed.emit(false)
	if not res.ok:
		status.emit(str(res.error))
		_add_entry("error", str(res.error))
		emotion_changed.emit("neutral")
		return
	_handle_reply(str(res.text))


func parse_reply(raw: String) -> Dictionary:
	var t := _re_think.sub(raw, "", true)
	var emotion := "neutral"
	var m := _re_emotion.search(t)
	if m != null:
		emotion = m.get_string(1).to_lower()
	t = _re_emotion.sub(t, "", true)
	var facts: Array = []
	for mm in _re_memory.search_all(t):
		facts.append(mm.get_string(1).strip_edges())
	t = _re_memory.sub(t, "", true)
	var ex := actions.extract(t)
	t = _re_stray.sub(str(ex.text), "", true)
	t = t.replace("\r", " ").strip_edges()
	while t.contains("  "):
		t = t.replace("  ", " ")
	return {"text": t, "emotion": emotion, "actions": ex.actions, "memory": facts}


func _handle_reply(raw: String) -> void:
	var p := parse_reply(raw)
	for fact in p.memory:
		add_memory(fact)
	if not p.actions.is_empty():
		actions.execute_all(p.actions)
	emotion_changed.emit(p.emotion)
	if p.text != "":
		_add_entry("assistant", p.text, p.emotion)
		reply_ready.emit(p.text, p.emotion)
		if not tts.speak(p.text):
			_neutral_in = 5.0
	else:
		_neutral_in = 4.0
	_silence = 0.0


func _on_speech_finished(_completed: bool) -> void:
	_silence = 0.0
	_neutral_in = 5.0


func _process(delta: float) -> void:
	if _neutral_in >= 0.0:
		_neutral_in -= delta
		if _neutral_in < 0.0 and not busy and not tts.is_speaking():
			emotion_changed.emit("neutral")
	if busy or tts.is_speaking() or tts.is_recording():
		_silence = 0.0
		return
	if not proactive_enabled or not api.is_configured():
		return
	_silence += delta
	if _silence >= SILENCE_LIMIT:
		_trigger_proactive()
