class_name AndroidActions
extends Node
## Parses [ACTION:KIND|arg] tags emitted by the LLM and executes them.

signal action_executed(kind: String, arg: String, ok: bool)
signal outfit_requested(arg: String)
signal gesture_requested(name: String)
signal turn_requested(direction: String)

const NOTES_PATH := "user://myra_notes.txt"

var _re_action := RegEx.new()
var _re_url := RegEx.new()


func _ready() -> void:
	_re_action.compile("\\[ACTION:([A-Za-z_]+)\\s*\\|?\\s*([^\\]]*)\\]")
	_re_url.compile("^[A-Za-z0-9\\-]+(\\.[A-Za-z0-9\\-]+)+(:\\d+)?(/\\S*)?$")


## Returns {"text": String (tags removed), "actions": Array[{kind, arg}]}
func extract(text: String) -> Dictionary:
	var actions: Array = []
	for m in _re_action.search_all(text):
		actions.append({"kind": m.get_string(1).to_upper(), "arg": m.get_string(2).strip_edges()})
	var clean := _re_action.sub(text, "", true)
	return {"text": clean, "actions": actions}


func execute_all(actions: Array) -> void:
	for a in actions:
		execute(str(a.kind), str(a.arg))


func execute(kind: String, arg: String) -> bool:
	var ok := false
	match kind:
		"OPEN_CHROME":
			ok = open_chrome(arg)
		"OPEN_YOUTUBE":
			ok = open_youtube(arg)
		"SAVE_NOTE":
			ok = save_note(arg)
		"GESTURE":
			gesture_requested.emit(arg)
			ok = true
		"TURN":
			turn_requested.emit(arg)
			ok = true
		"OUTFIT":
			outfit_requested.emit(arg)
			ok = true
		_:
			push_warning("Unknown action: " + kind)
	action_executed.emit(kind, arg, ok)
	return ok


func looks_like_url(s: String) -> bool:
	var t := s.strip_edges()
	if t.begins_with("http://") or t.begins_with("https://"):
		return true
	return t.find(" ") == -1 and _re_url.search(t) != null


func open_chrome(query_or_url: String) -> bool:
	var q := query_or_url.strip_edges()
	if q == "":
		return false
	var https_url: String
	if looks_like_url(q):
		https_url = q if q.begins_with("http") else "https://" + q
	else:
		https_url = "https://www.google.com/search?q=" + q.uri_encode()
	if OS.get_name() == "Android":
		# Chrome's own scheme first, then plain https (any browser) as fallback.
		if OS.shell_open("googlechrome://navigate?url=" + https_url) == OK:
			return true
	return OS.shell_open(https_url) == OK


func open_youtube(search_query: String) -> bool:
	var q := search_query.strip_edges()
	if q == "":
		return OS.shell_open("https://www.youtube.com") == OK
	return OS.shell_open("https://www.youtube.com/results?search_query=" + q.uri_encode()) == OK


func save_note(content: String) -> bool:
	var note := content.strip_edges()
	if note == "":
		return false
	var f: FileAccess
	if FileAccess.file_exists(NOTES_PATH):
		f = FileAccess.open(NOTES_PATH, FileAccess.READ_WRITE)
		if f != null:
			f.seek_end()
	else:
		f = FileAccess.open(NOTES_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string("[%s] %s\n" % [Time.get_datetime_string_from_system(false, true), note])
	f.close()
	return true


func read_notes() -> String:
	if not FileAccess.file_exists(NOTES_PATH):
		return ""
	return FileAccess.get_file_as_string(NOTES_PATH)
