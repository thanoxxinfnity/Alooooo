class_name HistoryAndSettingsUI
extends CanvasLayer
## Glassmorphic mobile HUD: model switcher, voice quick-switch, subtitles,
## mic/text input, Chat History + Memory drawer and the Settings drawer
## (API, Voice, Avatar, Male Models via Sketchfab).

signal open_requested(what: String)
signal pose_mode_changed(on: bool)

const C_PANEL := Color(0.075, 0.09, 0.115, 0.985)     # slate, opaque
const C_BAR := Color(0.075, 0.09, 0.115, 0.82)
const C_CARD := Color(1, 1, 1, 0.045)
const C_BORDER := Color(1, 1, 1, 0.09)
const C_ACCENT := Color(0.231, 0.510, 0.965, 1.0)    # blue
const C_TEXT := Color(0.93, 0.95, 0.98, 1.0)
const C_DIM := Color(0.62, 0.67, 0.75, 1.0)
const C_ERR := Color(0.94, 0.33, 0.35, 1.0)
const PROVIDERS := {
	"Groq": "https://api.groq.com/openai/v1",
	"Gemini": "https://generativelanguage.googleapis.com/v1beta/openai",
	"OpenRouter": "https://openrouter.ai/api/v1",
	"OpenAI": "https://api.openai.com/v1",
}

var api: APIClient
var models: ModelManager
var tts: TTSAndLipSync
var brain: BrainManager
var avatar: PhysicsAvatarController
var actions: AndroidActions

var _theme: Theme
var _root: Control
var _layout: MarginContainer
var _status: Label
var _status_base := ""
var _toast_id := 0
var _subtitle_panel: PanelContainer
var _subtitle: Label
var _input: LineEdit
var _mic_btn: Button
var _recording := false
var _model_bar: HBoxContainer
var _model_group := ButtonGroup.new()
var _voice_bar: HBoxContainer
var _voice_group := ButtonGroup.new()
var _proactive_chk: CheckButton
var _quick: PanelContainer
var _dot: ColorRect
var _onboard: PanelContainer
var _speaking := false
var _thinking := false
var _last_emotion := "neutral"
var _bubble_err := false
var _outfit_box: VBoxContainer
var _outfit_all: CheckButton
var _kb_pad := -1
var _safe_top := 0

var _hist_drawer: PanelContainer
var _hist_tabs: TabContainer
var _hist_search: LineEdit
var _hist_list: VBoxContainer
var _mem_list: VBoxContainer
var _mem_input: LineEdit
var _clear_armed := false
var _clear_btn: Button

var _set_drawer: PanelContainer
var _set_tabs: TabContainer
var _f_base: LineEdit
var _f_key: LineEdit
var _f_model: LineEdit
var _opt_models: OptionButton
var _hdr_box: VBoxContainer
var _f_sketch: LineEdit
var _f_wurl: LineEdit
var _f_wkey: LineEdit
var _f_wmodel: LineEdit
var _api_status: Label

var _voice_info: Label
var _preset_btns: Dictionary = {}
var _auto_link: CheckButton
var _sl_pitch: HSlider
var _sl_rate: HSlider
var _lb_pitch: Label
var _lb_rate: Label
var _opt_voice: OptionButton
var _custom_chk: CheckButton
var _f_turl: LineEdit
var _f_tkey: LineEdit
var _f_tmodel: LineEdit
var _f_tvoice: LineEdit

var _slot_box: VBoxContainer
var _import_target: OptionButton
var _dl_box: VBoxContainer
var _avatar_busy: Label
var _fd: FileDialog
var _rig_label: Label
var _cal_sliders: Array = []
var _flip_chk: CheckButton
var _springs_chk: CheckButton
var _f_uname: LineEdit
var _f_pet: LineEdit
var _opt_rel: OptionButton
var _greet_chk: CheckButton
var _trait_checks: Dictionary = {}
var _fx: Control
var _opt_quality: OptionButton
var _fps_label: Label
var _fps_t := 0.0
var _hap_chk: CheckButton
var _sl_spring: HSlider
var _sl_yaw: HSlider
var _char_drawer: PanelContainer
var _char_list: VBoxContainer
var _char_filter := "all"
var _char_name: Label
var pose_mode := false
var _pose_sheet: PanelContainer
var _pose_parts_box: HBoxContainer
var _pose_sel := -1
var _pose_sel_lbl: Label
var _pose_sl: Array = []
var _pose_lbl: Array = []
var _pose_other: OptionButton
var _pose_other_idx: Array = []
var _pose_freeze: CheckButton
var _pose_name: LineEdit
var _pose_saved_box: VBoxContainer
var _pose_syncing := false
var _ragdoll_chk: CheckButton

var _f_msearch: LineEdit
var _male_status: Label
var _male_results: VBoxContainer
var _male_more: Button
var _male_next := ""
var _syncing := false


func _ready() -> void:
	layer = 10
	_theme = _make_theme()
	_build_hud()
	_build_history_drawer()
	_build_settings_drawer()
	_build_characters_drawer()
	_build_pose_sheet()
	_build_file_dialog()


func setup(p_api: APIClient, p_models: ModelManager, p_tts: TTSAndLipSync, p_brain: BrainManager, p_avatar: PhysicsAvatarController, p_actions: AndroidActions) -> void:
	api = p_api
	models = p_models
	tts = p_tts
	brain = p_brain
	avatar = p_avatar
	actions = p_actions
	_apply_safe_area()
	models.slots_changed.connect(_refresh_slots)
	models.model_equipped.connect(func(_i: Dictionary) -> void:
		_refresh_slots()
		_refresh_rig()
		_refresh_outfit()
		_refresh_pose_parts())
	models.model_failed.connect(func(_id: String, why: String) -> void: toast(why, 5.0))
	models.busy_changed.connect(_on_busy)
	tts.preset_changed.connect(func(_p: Dictionary) -> void: _sync_voice_ui())
	tts.voices_refreshed.connect(_sync_voice_ui)
	brain.emotion_changed.connect(_on_emotion)
	brain.thinking_changed.connect(_on_thinking)
	brain.reply_ready.connect(_on_reply)
	brain.status.connect(_on_brain_status)
	brain.history_changed.connect(_on_history_changed)
	brain.memory_changed.connect(_refresh_memory)
	tts.speech_finished.connect(func(_c: bool) -> void:
		_speaking = false
		_refresh_state()
		_fade_subtitle_later())
	tts.speech_started.connect(func(_t: String) -> void:
		_speaking = true
		_refresh_state())
	tts.preset_changed.connect(func(_p: Dictionary) -> void: _refresh_state())
	api.config_changed.connect(_update_onboarding)
	_proactive_chk.button_pressed = brain.proactive_enabled
	_load_api_fields()
	_refresh_slots()
	_build_voice_buttons()
	_sync_voice_ui()
	_refresh_history()
	_refresh_memory()
	_flip_chk.button_pressed = bool(api.cfg.get("flip_facing", false))
	_springs_chk.button_pressed = bool(api.cfg.get("springs", true))
	_hap_chk.button_pressed = bool(api.cfg.get("haptics", true))
	_syncing = true
	_opt_quality.select(["auto", "high", "medium", "low"].find(str(api.cfg.get("quality", "auto"))))
	_syncing = false
	_sl_spring.value = float(api.cfg.get("spring_strength", 1.0))
	_ragdoll_chk.button_pressed = bool(api.cfg.get("ragdoll", false))
	_refresh_state()
	_sync_partner()
	_update_onboarding()


# ================================================================= theme ====

func _style(bg: Color, radius: int = 24, border: Color = C_BORDER, bw: int = 2) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(bw)
	s.content_margin_left = 20
	s.content_margin_right = 20
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	s.anti_aliasing = true
	return s


func _make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 28
	for type in ["Button", "OptionButton", "CheckButton"]:
		th.set_stylebox("normal", type, _style(Color(1, 1, 1, 0.07), 16, C_BORDER, 1))
		th.set_stylebox("hover", type, _style(Color(1, 1, 1, 0.11), 16, C_BORDER, 1))
		th.set_stylebox("pressed", type, _style(Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, 0.30), 16, C_ACCENT, 2))
		th.set_stylebox("hover_pressed", type, _style(Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, 0.38), 16, C_ACCENT, 2))
		th.set_stylebox("disabled", type, _style(Color(1, 1, 1, 0.03), 16, C_BORDER, 1))
		th.set_stylebox("focus", type, StyleBoxEmpty.new())
		th.set_color("font_color", type, C_TEXT)
		th.set_color("font_pressed_color", type, Color.WHITE)
		th.set_color("font_hover_color", type, Color.WHITE)
		th.set_color("font_hover_pressed_color", type, Color.WHITE)
		th.set_color("font_disabled_color", type, C_DIM)
		th.set_constant("h_separation", type, 10)
	# primary (filled blue) button variation
	th.set_type_variation("PrimaryButton", "Button")
	th.set_stylebox("normal", "PrimaryButton", _style(C_ACCENT, 16, C_ACCENT, 0))
	th.set_stylebox("hover", "PrimaryButton", _style(C_ACCENT.lightened(0.1), 16, C_ACCENT, 0))
	th.set_stylebox("pressed", "PrimaryButton", _style(C_ACCENT.darkened(0.15), 16, C_ACCENT, 0))
	th.set_stylebox("disabled", "PrimaryButton", _style(Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, 0.3), 16, C_ACCENT, 0))
	th.set_color("font_color", "PrimaryButton", Color.WHITE)
	th.set_color("font_hover_color", "PrimaryButton", Color.WHITE)
	th.set_color("font_pressed_color", "PrimaryButton", Color.WHITE)
	th.set_type_variation("DangerButton", "Button")
	th.set_stylebox("normal", "DangerButton", _style(C_ERR, 16, C_ERR, 0))
	th.set_stylebox("hover", "DangerButton", _style(C_ERR.lightened(0.1), 16, C_ERR, 0))
	th.set_stylebox("pressed", "DangerButton", _style(C_ERR.darkened(0.15), 16, C_ERR, 0))
	th.set_color("font_color", "DangerButton", Color.WHITE)
	th.set_stylebox("normal", "LineEdit", _style(Color(0, 0, 0, 0.30), 16, C_BORDER, 1))
	th.set_stylebox("focus", "LineEdit", _style(Color(0, 0, 0, 0.38), 16, C_ACCENT, 2))
	th.set_color("font_color", "LineEdit", C_TEXT)
	th.set_color("font_placeholder_color", "LineEdit", C_DIM)
	th.set_color("caret_color", "LineEdit", C_ACCENT)
	th.set_stylebox("panel", "PanelContainer", _style(C_PANEL, 28, C_BORDER, 1))
	th.set_stylebox("panel", "TabContainer", _style(Color(0, 0, 0, 0.0), 0, Color(0, 0, 0, 0), 0))
	th.set_stylebox("tab_selected", "TabContainer", _style(C_ACCENT, 14, C_ACCENT, 0))
	th.set_stylebox("tab_unselected", "TabContainer", _style(Color(1, 1, 1, 0.06), 14, C_BORDER, 0))
	th.set_stylebox("tab_hovered", "TabContainer", _style(Color(1, 1, 1, 0.12), 14, C_BORDER, 0))
	th.set_color("font_selected_color", "TabContainer", Color.WHITE)
	th.set_color("font_unselected_color", "TabContainer", C_DIM)
	th.set_color("font_hovered_color", "TabContainer", Color.WHITE)
	th.set_font_size("font_size", "TabContainer", 26)
	th.set_constant("side_margin", "TabContainer", 0)
	th.set_color("font_color", "Label", C_TEXT)
	var gi := Image.create(44, 44, false, Image.FORMAT_RGBA8)
	gi.fill(Color(0, 0, 0, 0))
	for yy in 44:
		for xx in 44:
			if Vector2(xx - 21.5, yy - 21.5).length() <= 20.0:
				gi.set_pixel(xx, yy, Color.WHITE if Vector2(xx - 21.5, yy - 21.5).length() > 13.0 else C_ACCENT)
	var gt := ImageTexture.create_from_image(gi)
	th.set_icon("grabber", "HSlider", gt)
	th.set_icon("grabber_highlight", "HSlider", gt)
	th.set_icon("grabber_disabled", "HSlider", gt)
	var sl_bg := StyleBoxFlat.new()
	sl_bg.bg_color = Color(1, 1, 1, 0.12)
	sl_bg.set_corner_radius_all(6)
	sl_bg.content_margin_top = 6
	sl_bg.content_margin_bottom = 6
	th.set_stylebox("slider", "HSlider", sl_bg)
	var sl_fill := StyleBoxFlat.new()
	sl_fill.bg_color = C_ACCENT
	sl_fill.set_corner_radius_all(6)
	sl_fill.content_margin_top = 6
	sl_fill.content_margin_bottom = 6
	th.set_stylebox("grabber_area", "HSlider", sl_fill)
	th.set_stylebox("grabber_area_highlight", "HSlider", sl_fill)
	th.set_constant("separation", "VBoxContainer", 12)
	th.set_constant("separation", "HBoxContainer", 10)
	return th


func _lbl(text: String, color: Color = C_TEXT, size: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_color_override("font_color", color)
	if size > 0:
		l.add_theme_font_size_override("font_size", size)
	return l


func _press_fx(b: Button) -> void:
	b.resized.connect(func() -> void: b.pivot_offset = b.size * 0.5)
	b.button_down.connect(func() -> void:
		var tw := b.create_tween()
		tw.tween_property(b, "scale", Vector2(0.955, 0.955), 0.07).set_trans(Tween.TRANS_SINE))
	b.button_up.connect(func() -> void:
		var tw2 := b.create_tween()
		tw2.tween_property(b, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))


func _btn(text: String, cb: Callable, min_h: int = 76, primary: bool = false) -> Button:
	var b := Button.new()
	_press_fx(b)
	b.text = text
	b.custom_minimum_size = Vector2(0, min_h)
	if primary:
		b.theme_type_variation = "PrimaryButton"
	b.pressed.connect(cb)
	return b


func _edit(placeholder: String, text: String = "", secret: bool = false) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = text
	e.secret = secret
	e.custom_minimum_size = Vector2(0, 76)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return e


func _vb() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return v


func _hb() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return h


func _ignore(c: Control) -> Control:
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Solid dark style for buttons that float over the 3D character (readable on any background).
func _bar(b: Button) -> Button:
	b.add_theme_stylebox_override("normal", _style(Color(0.075, 0.09, 0.115, 0.94), 16, C_BORDER, 1))
	b.add_theme_stylebox_override("hover", _style(Color(0.12, 0.14, 0.18, 0.96), 16, C_BORDER, 1))
	b.add_theme_stylebox_override("pressed", _style(Color(0.18, 0.3, 0.55, 0.96), 16, C_ACCENT, 1))
	return b


func _clear_children(c: Node) -> void:
	for ch in c.get_children():
		c.remove_child(ch)
		ch.queue_free()


# =================================================================== HUD ====

func _build_hud() -> void:
	_root = Control.new()
	_root.theme = _theme
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ignore(_root)
	add_child(_root)

	_fx = Control.new()
	_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ignore(_fx)
	_root.add_child(_fx)

	_layout = MarginContainer.new()
	_layout.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ignore(_layout)
	for m in ["left", "right"]:
		_layout.add_theme_constant_override("margin_" + m, 22)
	_layout.add_theme_constant_override("margin_top", 16)
	_layout.add_theme_constant_override("margin_bottom", 24)
	_root.add_child(_layout)

	var col := VBoxContainer.new()
	_ignore(col)
	col.add_theme_constant_override("separation", 10)
	_layout.add_child(col)

	# --- top: persona pill + buttons
	var top := _hb()
	_ignore(top)
	col.add_child(top)
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", _style(Color(0.075, 0.09, 0.115, 0.94), 22, C_BORDER, 1))
	pill.custom_minimum_size = Vector2(0, 68)
	pill.clip_contents = true
	pill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(pill)
	var pill_row := HBoxContainer.new()
	pill_row.add_theme_constant_override("separation", 12)
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(pill_row)
	_dot = ColorRect.new()
	_dot.custom_minimum_size = Vector2(16, 16)
	_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_dot.color = Color(0.3, 0.85, 0.5)
	pill_row.add_child(_dot)
	_status = _lbl("...", C_TEXT, 26)
	_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.clip_text = true
	_status.custom_minimum_size = Vector2(10, 0)
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill_row.add_child(_status)
	top.add_child(_bar(_btn("Quick", func() -> void: _quick.visible = not _quick.visible, 68)))
	top.add_child(_bar(_btn("Pose", func() -> void: open_pose(), 68)))
	top.add_child(_bar(_btn("Chat", func() -> void: open_history(0), 68)))
	top.add_child(_bar(_btn("Setup", func() -> void: open_settings(0), 68)))

	# --- quick panel (collapsed by default): model + voice switch + auto-think
	_quick = PanelContainer.new()
	_quick.add_theme_stylebox_override("panel", _style(C_PANEL, 22, C_BORDER, 1))
	_quick.visible = false
	col.add_child(_quick)
	var qv := _vb()
	_quick.add_child(qv)
	qv.add_child(_lbl("Character", C_DIM, 24))
	var crow := _hb()
	qv.add_child(crow)
	_char_name = _lbl("", C_TEXT, 28)
	_char_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	crow.add_child(_char_name)
	crow.add_child(_btn("Change", func() -> void: open_characters(), 68, true))
	_model_bar = HBoxContainer.new()    # kept for compatibility, not shown
	qv.add_child(_lbl("Body", C_DIM, 24))
	var gsc := ScrollContainer.new()
	gsc.custom_minimum_size = Vector2(0, 84)
	gsc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	qv.add_child(gsc)
	var grow := HBoxContainer.new()
	gsc.add_child(grow)
	for g in ["Hug", "Kiss", "Wave", "Nod", "Bow", "Cheer", "Dance", "Shrug"]:
		var gname: String = g
		grow.add_child(_btn(gname, func() -> void: avatar.play_gesture(gname.to_lower()), 68))
	grow.add_child(_btn("Turn", func() -> void: avatar.turn("spin"), 68))
	qv.add_child(_lbl("Voice", C_DIM, 24))
	var vsc := ScrollContainer.new()
	vsc.custom_minimum_size = Vector2(0, 92)
	vsc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	qv.add_child(vsc)
	_voice_bar = HBoxContainer.new()
	vsc.add_child(_voice_bar)
	_proactive_chk = CheckButton.new()
	_proactive_chk.text = "Talk on her own when quiet (15 s)"
	_proactive_chk.add_theme_font_size_override("font_size", 26)
	_proactive_chk.toggled.connect(func(on: bool) -> void:
		if brain != null:
			brain.set_proactive(on))
	qv.add_child(_proactive_chk)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_ignore(spacer)
	col.add_child(spacer)

	_build_onboarding(col)

	# --- subtitle bubble
	_subtitle_panel = PanelContainer.new()
	_subtitle_panel.add_theme_stylebox_override("panel", _style(C_PANEL, 24, C_BORDER, 1))
	_subtitle_panel.visible = false
	col.add_child(_subtitle_panel)
	_subtitle = _lbl("", C_TEXT, 30)
	_subtitle_panel.add_child(_subtitle)

	# --- input row
	var row := _hb()
	_ignore(row)
	col.add_child(row)
	_mic_btn = _bar(_btn("Mic", _on_mic_pressed, 84))
	_mic_btn.custom_minimum_size.x = 112
	row.add_child(_mic_btn)
	_input = _edit("Message...")
	_input.custom_minimum_size.y = 84
	_input.text_submitted.connect(_on_send)
	_input.text_changed.connect(func(_t: String) -> void:
		if brain != null:
			brain.notify_user_activity())
	row.add_child(_input)
	var send := _btn("Send", func() -> void: _on_send(_input.text), 84, true)
	send.custom_minimum_size.x = 132
	row.add_child(send)


func _build_onboarding(col: VBoxContainer) -> void:
	_onboard = PanelContainer.new()
	_onboard.add_theme_stylebox_override("panel", _style(C_PANEL, 26, C_ACCENT, 2))
	_onboard.visible = false
	col.add_child(_onboard)
	var v := _vb()
	_onboard.add_child(v)
	v.add_child(_lbl("Welcome to Myraa", Color.WHITE, 34))
	v.add_child(_lbl("1.  Add your AI (Base URL, key, model) so she can talk back.", C_TEXT, 26))
	v.add_child(_lbl("2.  Pick a voice under Quick or Setup > Voice.", C_TEXT, 26))
	v.add_child(_lbl("3.  Tap her face, shoulder or arm. She reacts to touch.", C_TEXT, 26))
	var row := _hb()
	v.add_child(row)
	row.add_child(_btn("Set up AI", func() -> void: open_settings(0), 76, true))
	row.add_child(_btn("Later", func() -> void: _onboard.visible = false, 76))


func _update_onboarding() -> void:
	if _onboard != null and api != null and api.is_configured():
		_onboard.visible = false


func show_onboarding() -> void:
	if _onboard != null:
		_onboard.visible = true


func _apply_safe_area() -> void:
	var sa := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if win.y <= 0:
		return
	var sc := get_viewport().get_visible_rect().size.y / float(win.y)
	_safe_top = int(maxf(0.0, float(sa.position.y)) * sc)
	_layout.add_theme_constant_override("margin_top", 16 + _safe_top)


func _process(_d: float) -> void:
	if _layout == null:
		return
	if _thinking and _subtitle != null:
		_dots_t += _d
		_subtitle.text = "Thinking" + ".".repeat(1 + int(_dots_t * 3.0) % 3)
	_fps_t += _d
	if _fps_t > 1.0 and _fps_label != null and _set_drawer != null and _set_drawer.visible:
		_fps_t = 0.0
		var m := get_tree().current_scene
		if m != null and "fps_avg" in m:
			_fps_label.text = "Now: %d fps  |  quality: %s" % [int(m.fps_avg), str(m.quality_level)]
	var pad := 0
	if _input != null and _input.has_focus():
		var win_h := DisplayServer.window_get_size().y
		if win_h > 0:
			pad = int(DisplayServer.virtual_keyboard_get_height() * (get_viewport().get_visible_rect().size.y / float(win_h)))
	if pad != _kb_pad:
		_kb_pad = pad
		_layout.add_theme_constant_override("margin_bottom", 24 + pad)


func toast(msg: String, seconds: float = 3.0) -> void:
	_toast_id += 1
	var my := _toast_id
	_status.text = msg
	await get_tree().create_timer(seconds).timeout
	if my == _toast_id:
		_status.text = _status_base


func _set_status(t: String) -> void:
	_status_base = t
	_toast_id += 1
	_status.text = t


func _on_thinking(t: bool) -> void:
	_thinking = t
	if t:
		if _type_tw != null and _type_tw.is_valid():
			_type_tw.kill()
		_subtitle.visible_characters = -1
		_subtitle_panel.add_theme_stylebox_override("panel", _style(C_PANEL, 24, C_BORDER, 1))
		_subtitle_panel.modulate.a = 1.0
		_subtitle_panel.visible = true
		_subtitle.text = "Thinking."
		_bubble_err = false
	_refresh_state()


func _refresh_state() -> void:
	if tts == null:
		return
	var name_s := str(tts.get_persona().name)
	var state := _last_emotion.capitalize()
	var col := Color(0.3, 0.85, 0.5)
	if _recording:
		state = "Listening"
		col = C_ERR
	elif _thinking:
		state = "Thinking"
		col = C_ACCENT
	elif _speaking:
		state = "Speaking"
		col = C_ACCENT
	_dot.color = col
	_set_status("%s  -  %s" % [name_s, state])


func _on_brain_status(t: String) -> void:
	if t != "":
		_show_bubble("Problem: " + t, true)
		toast(t, 6.0)


var _type_tw: Tween
var _dots_t := 0.0


func _show_bubble(text: String, is_err: bool) -> void:
	if _type_tw != null and _type_tw.is_valid():
		_type_tw.kill()
	_subtitle.text = text
	_subtitle_panel.visible = true
	_bubble_err = is_err
	if not is_err and text.length() > 8:
		_subtitle.visible_characters = 0
		_subtitle_panel.modulate.a = 0.0
		_type_tw = create_tween()
		_type_tw.tween_property(_subtitle_panel, "modulate:a", 1.0, 0.15)
		_type_tw.parallel().tween_property(_subtitle, "visible_characters", text.length(), clampf(text.length() * 0.016, 0.25, 2.4))
	else:
		_subtitle.visible_characters = -1
		_subtitle_panel.modulate.a = 1.0
	if is_err:
		_subtitle_panel.add_theme_stylebox_override("panel", _style(Color(0.22, 0.08, 0.1, 0.98), 24, C_ERR, 1))
	else:
		_subtitle_panel.add_theme_stylebox_override("panel", _style(C_PANEL, 24, C_BORDER, 1))


func _on_busy(text: String) -> void:
	if text != "":
		_set_status(text)
		if _avatar_busy != null:
			_avatar_busy.text = text
	else:
		_refresh_state()
		if _avatar_busy != null:
			_avatar_busy.text = ""


func _on_emotion(e: String) -> void:
	_last_emotion = e
	_refresh_state()


func _on_reply(text: String, _emotion: String) -> void:
	_show_bubble(text, false)


func _fade_subtitle_later() -> void:
	var t := _subtitle.text
	await get_tree().create_timer(7.0).timeout
	if _subtitle.text == t and not tts.is_speaking() and not _bubble_err:
		var tw := create_tween()
		tw.tween_property(_subtitle_panel, "modulate:a", 0.0, 0.5)
		await tw.finished
		if _subtitle.text == t:
			_subtitle_panel.visible = false


func _on_send(text: String) -> void:
	var t := text.strip_edges()
	if t == "":
		return
	_input.text = ""
	_input.release_focus()
	brain.submit_text(t, "typed")


func _on_mic_pressed() -> void:
	if tts.is_speaking():
		brain.interrupt_speech("mic")
	if not _recording:
		if not tts.start_recording():
			toast("Allow microphone permission, then tap Mic again.", 4.0)
			return
		_recording = true
		_mic_btn.text = "Stop"
		_mic_btn.theme_type_variation = "DangerButton"
		_refresh_state()
		return
	_recording = false
	_mic_btn.text = "Mic"
	_mic_btn.theme_type_variation = ""
	_refresh_state()
	var wav := tts.stop_recording()
	if not api.whisper_configured():
		toast("Set the Whisper STT endpoint in Setup > API to use voice input.", 5.0)
		open_settings(0)
		return
	_set_status("Transcribing...")
	var res: Dictionary = await api.transcribe(wav)
	if res.ok:
		brain.submit_text(str(res.text), "voice")
	else:
		toast(str(res.error), 5.0)


# ============================================================== switchers ====

func _refresh_slots() -> void:
	if models == null:
		return
	if _char_name != null:
		_char_name.text = str(models.current.get("label", "-")).capitalize()
	_refresh_chars()
	_rebuild_slot_list()


func _build_voice_buttons() -> void:
	_clear_children(_voice_bar)
	_preset_btns.clear()
	for p in TTSAndLipSync.PRESETS:
		var b := Button.new()
		b.text = "%s" % p.name
		b.custom_minimum_size = Vector2(0, 80)
		b.toggle_mode = true
		b.button_group = _voice_group
		var pid: String = p.id
		b.pressed.connect(func() -> void: tts.select_preset(pid))
		_voice_bar.add_child(b)
		_preset_btns[pid] = b


func _sync_voice_ui() -> void:
	if tts == null:
		return
	_syncing = true
	var cur: String = tts.current_preset.id
	for pid in _preset_btns.keys():
		(_preset_btns[pid] as Button).button_pressed = (pid == cur)
	if _sl_pitch != null:
		_sl_pitch.value = tts.pitch
		_sl_rate.value = tts.rate
		_lb_pitch.text = "Pitch %.2f" % tts.pitch
		_lb_rate.text = "Rate %.2f" % tts.rate
		_auto_link.button_pressed = bool(api.cfg.get("voice_auto_link", true))
		_opt_voice.clear()
		var sel := 0
		var active := tts.voice_for_preset(tts.current_preset)
		for i in tts.voices.size():
			var v: Dictionary = tts.voices[i]
			_opt_voice.add_item("%s | %s | %s" % [v.name, v.language, v.gender])
			_opt_voice.set_item_metadata(i, v.id)
			if v.id == active:
				sel = i
		if tts.voices.size() > 0:
			_opt_voice.select(sel)
		var hi := 0
		for v in tts.voices:
			if str(v.language).begins_with("hi") or str(v.language).begins_with("en-in"):
				hi += 1
		if not tts.tts_available:
			_voice_info.text = "System text-to-speech is not available on this device/build."
		elif tts.voices.is_empty():
			_voice_info.text = "No system voices found. Install/enable 'Speech Services by Google' and download hi-IN / en-IN voices in Android Settings > Text-to-speech."
		else:
			_voice_info.text = "%d system voices (%d Hindi/Indian-English). Active: %s - %s" % [tts.voices.size(), hi, tts.current_preset.name, tts.current_preset.tone]
	_syncing = false


# ============================================================ drawers ====

func _make_drawer(title: String, on_close: Callable) -> Array:
	var d := PanelContainer.new()
	d.set_anchors_preset(Control.PRESET_FULL_RECT)
	d.offset_left = 14
	d.offset_right = -14
	d.offset_top = 110 + _safe_top
	d.offset_bottom = -14
	d.clip_contents = true
	d.visible = false
	_root.add_child(d)
	var v := VBoxContainer.new()
	d.add_child(v)
	var head := _hb()
	v.add_child(head)
	var t := _lbl(title, Color.WHITE, 36)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(t)
	head.add_child(_btn("Close", on_close, 68))
	return [d, v]


func _show_drawer(d: Control) -> void:
	for other in [_hist_drawer, _set_drawer, _char_drawer]:
		if other != d and other.visible:
			_hide_drawer(other, true)
	d.set_meta("closing", false)
	var base_top: float = d.get_meta("base_top", d.offset_top)
	var base_bottom: float = d.get_meta("base_bottom", d.offset_bottom)
	d.set_meta("base_top", base_top)
	d.set_meta("base_bottom", base_bottom)
	d.visible = true
	d.modulate.a = 0.0
	d.offset_top = base_top + 150.0
	d.offset_bottom = base_bottom + 150.0
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(d, "modulate:a", 1.0, 0.22)
	tw.tween_property(d, "offset_top", base_top, 0.3)
	tw.tween_property(d, "offset_bottom", base_bottom, 0.3)


func _hide_drawer(d: Control, instant: bool = false) -> void:
	if not d.visible:
		return
	if instant:
		d.visible = false
		return
	d.set_meta("closing", true)
	var base_top: float = d.get_meta("base_top", d.offset_top)
	var base_bottom: float = d.get_meta("base_bottom", d.offset_bottom)
	var tw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(d, "modulate:a", 0.0, 0.18)
	tw.tween_property(d, "offset_top", base_top + 150.0, 0.2)
	tw.tween_property(d, "offset_bottom", base_bottom + 150.0, 0.2)
	tw.chain().tween_callback(func() -> void:
		if d.get_meta("closing", false):
			d.visible = false
			d.offset_top = base_top
			d.offset_bottom = base_bottom)


func close_drawers() -> void:
	if _recording_or_drawer_open():
		_save_api_fields()
		_hide_drawer(_hist_drawer)
		_hide_drawer(_set_drawer)
		_hide_drawer(_char_drawer)
		if pose_mode:
			close_pose()
		_input.release_focus()


func _recording_or_drawer_open() -> bool:
	return _hist_drawer.visible or _set_drawer.visible or _char_drawer.visible or pose_mode


func any_drawer_open() -> bool:
	return _recording_or_drawer_open()


func open_history(tab: int = 0) -> void:
	_hist_tabs.current_tab = tab
	_refresh_history()
	_refresh_memory()
	_show_drawer(_hist_drawer)


func open_settings(tab: int = 0) -> void:
	_set_tabs.current_tab = tab
	if tab == 2:
		_rebuild_slot_list()
	_show_drawer(_set_drawer)


# ============================================================ pose editor ====

func _build_pose_sheet() -> void:
	_pose_sheet = PanelContainer.new()
	_pose_sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pose_sheet.anchor_top = 0.47
	_pose_sheet.offset_left = 10
	_pose_sheet.offset_right = -10
	_pose_sheet.offset_top = 0
	_pose_sheet.offset_bottom = -10
	_pose_sheet.visible = false
	_pose_sheet.clip_contents = true
	_root.add_child(_pose_sheet)
	var outer := _vb()
	_pose_sheet.add_child(outer)
	var head := _hb()
	outer.add_child(head)
	var t := _lbl("Pose editor", Color.WHITE, 32)
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(t)
	head.add_child(_btn("Done", close_pose, 64, true))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(sc)
	var v := _vb()
	sc.add_child(v)
	_pose_freeze = CheckButton.new()
	_pose_freeze.text = "Freeze animation while editing"
	_pose_freeze.button_pressed = true
	_pose_freeze.add_theme_font_size_override("font_size", 24)
	_pose_freeze.toggled.connect(func(on: bool) -> void:
		if avatar != null:
			avatar.set_edit_mode(on))
	v.add_child(_pose_freeze)
	v.add_child(_lbl("Tap a body part on the character, or pick it here. Drag on the body to bend / turn it.", C_DIM, 22))
	var psc := ScrollContainer.new()
	psc.custom_minimum_size = Vector2(0, 76)
	psc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(psc)
	_pose_parts_box = HBoxContainer.new()
	psc.add_child(_pose_parts_box)
	var orow := _hb()
	v.add_child(orow)
	orow.add_child(_lbl("Other:", C_DIM, 24))
	_pose_other = OptionButton.new()
	_pose_other.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pose_other.custom_minimum_size.y = 64
	_pose_other.item_selected.connect(func(i: int) -> void:
		if i >= 0 and i < _pose_other_idx.size():
			select_part(int(_pose_other_idx[i])))
	orow.add_child(_pose_other)
	_pose_sel_lbl = _lbl("Selected: -", C_ACCENT.lightened(0.3), 28)
	v.add_child(_pose_sel_lbl)
	var axes := ["Bend  (forward / back)", "Turn  (left / right)", "Tilt  (sideways)"]
	for i in 3:
		var l := _lbl(axes[i], C_TEXT, 24)
		v.add_child(l)
		_pose_lbl.append(l)
		var sl := HSlider.new()
		sl.min_value = -110.0
		sl.max_value = 110.0
		sl.step = 1.0
		sl.custom_minimum_size.y = 56
		sl.value_changed.connect(func(_x: float) -> void: _on_pose_slider())
		v.add_child(sl)
		_pose_sl.append(sl)
	var rr := _hb()
	v.add_child(rr)
	rr.add_child(_btn("Reset part", func() -> void:
		if _pose_sel >= 0:
			avatar.set_manual(_pose_sel, Vector3.ZERO)
			refresh_pose_sliders(), 64))
	rr.add_child(_btn("Reset all", func() -> void:
		avatar.clear_manual()
		refresh_pose_sliders(), 64))
	v.add_child(_lbl("Save this pose", C_ACCENT.lightened(0.3), 26))
	var sr := _hb()
	v.add_child(sr)
	_pose_name = _edit("Pose name")
	_pose_name.custom_minimum_size.y = 64
	sr.add_child(_pose_name)
	sr.add_child(_btn("Save", _save_pose, 64, true))
	_pose_saved_box = _vb()
	v.add_child(_pose_saved_box)


func open_pose() -> void:
	if avatar == null:
		return
	for d in [_hist_drawer, _set_drawer, _char_drawer]:
		d.visible = false
	_quick.visible = false
	pose_mode = true
	_pose_sheet.visible = true
	_pose_sheet.offset_top = 420.0
	_pose_sheet.modulate.a = 0.0
	var ptw := create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	ptw.tween_property(_pose_sheet, "offset_top", 0.0, 0.32)
	ptw.tween_property(_pose_sheet, "modulate:a", 1.0, 0.2)
	avatar.set_edit_mode(_pose_freeze.button_pressed)
	_refresh_pose_parts()
	pose_mode_changed.emit(true)


func close_pose() -> void:
	pose_mode = false
	_pose_sheet.visible = false
	avatar.set_edit_mode(false)
	pose_mode_changed.emit(false)


func _refresh_pose_parts() -> void:
	if _pose_parts_box == null or avatar == null:
		return
	_clear_children(_pose_parts_box)
	for part in avatar.pose_parts():
		var idx: int = part.idx
		var b := Button.new()
		b.text = str(part.label)
		b.custom_minimum_size = Vector2(0, 64)
		b.pressed.connect(func() -> void: select_part(idx))
		_pose_parts_box.add_child(b)
	_pose_other.clear()
	_pose_other_idx.clear()
	for ob in avatar.other_bones():
		_pose_other.add_item(str(ob.label))
		_pose_other_idx.append(int(ob.idx))
	_pose_other.selected = -1
	_pose_sel = -1
	_pose_sel_lbl.text = "Selected: -"
	refresh_pose_sliders()
	_refresh_saved_poses()


func select_part(idx: int) -> void:
	_pose_sel = idx
	var nm := "-"
	if avatar != null and avatar.get("_skel") != null:
		nm = (avatar.get("_skel") as Skeleton3D).get_bone_name(idx)
	_pose_sel_lbl.text = "Selected: " + nm
	refresh_pose_sliders()


func refresh_pose_sliders() -> void:
	if _pose_sl.is_empty():
		return
	_pose_syncing = true
	var v := avatar.get_manual(_pose_sel) if _pose_sel >= 0 else Vector3.ZERO
	(_pose_sl[0] as HSlider).value = rad_to_deg(v.x)
	(_pose_sl[1] as HSlider).value = rad_to_deg(v.y)
	(_pose_sl[2] as HSlider).value = rad_to_deg(v.z)
	_pose_syncing = false


func _on_pose_slider() -> void:
	if _pose_syncing or _pose_sel < 0 or avatar == null:
		return
	avatar.set_manual(_pose_sel, Vector3(deg_to_rad((_pose_sl[0] as HSlider).value), deg_to_rad((_pose_sl[1] as HSlider).value), deg_to_rad((_pose_sl[2] as HSlider).value)))


func _save_pose() -> void:
	var nm := _pose_name.text.strip_edges()
	if nm == "" or avatar == null:
		toast("Give the pose a name first.", 2.5)
		return
	var all: Dictionary = api.cfg.get("poses", {})
	var mid := str(models.current.get("id", ""))
	var cur: Dictionary = all.get(mid, {})
	cur[nm] = avatar.export_manual()
	all[mid] = cur
	api.set_value("poses", all)
	_pose_name.text = ""
	_refresh_saved_poses()
	toast("Pose saved: " + nm, 2.0)


func _refresh_saved_poses() -> void:
	if _pose_saved_box == null or models == null:
		return
	_clear_children(_pose_saved_box)
	var all: Dictionary = api.cfg.get("poses", {})
	var cur: Dictionary = all.get(str(models.current.get("id", "")), {})
	for nm in cur.keys():
		var row := _hb()
		var pname: String = nm
		row.add_child(_btn(pname, func() -> void:
			avatar.import_manual(cur[pname])
			refresh_pose_sliders(), 64))
		row.add_child(_btn("X", func() -> void:
			cur.erase(pname)
			all[str(models.current.get("id", ""))] = cur
			api.set_value("poses", all)
			_refresh_saved_poses(), 64))
		_pose_saved_box.add_child(row)


# ===================================================== characters picker ====

func _build_characters_drawer() -> void:
	var made := _make_drawer("Characters", func() -> void: _hide_drawer(_char_drawer))
	_char_drawer = made[0]
	var v: VBoxContainer = made[1]
	var chips := _hb()
	v.add_child(chips)
	var grp := ButtonGroup.new()
	for f in [["all", "All"], ["female", "Female"], ["male", "Male"]]:
		var fid: String = f[0]
		var b := Button.new()
		b.text = f[1]
		b.toggle_mode = true
		b.button_group = grp
		b.button_pressed = fid == "all"
		b.custom_minimum_size = Vector2(0, 68)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			_char_filter = fid
			_refresh_chars())
		chips.add_child(b)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_char_list = _vb()
	sc.add_child(_char_list)
	v.add_child(_btn("Import a model (.glb / .vrm)", func() -> void:
		_hide_drawer(_char_drawer)
		open_settings(2), 76))


func open_characters() -> void:
	_refresh_chars()
	_show_drawer(_char_drawer)


func _refresh_chars() -> void:
	if _char_list == null or models == null:
		return
	_clear_children(_char_list)
	var cur := str(models.current.get("id", ""))
	var shown := 0
	for slot in models.get_slots():
		if not slot.available:
			continue
		if _char_filter != "all" and str(slot.gender) != _char_filter:
			continue
		shown += 1
		_char_list.add_child(_make_char_card(slot, str(slot.id) == cur))
	if shown == 0:
		_char_list.add_child(_lbl("No characters here yet. Use Import to add a .glb or .vrm.", C_DIM))


func _make_char_card(slot: Dictionary, selected: bool) -> Control:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _style(Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, 0.14) if selected else C_CARD, 22, C_ACCENT if selected else C_BORDER, 2 if selected else 1))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 16)
	pc.add_child(hb)
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(150, 150)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var tex: Texture2D = models.thumb_for(slot)
	if tex != null:
		tr.texture = tex
	hb.add_child(tr)
	var vb := _vb()
	vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(vb)
	vb.add_child(_lbl(str(slot.label).capitalize(), Color.WHITE, 32))
	vb.add_child(_lbl("%s  -  %s" % [str(slot.gender).capitalize(), "Selected" if selected else "Tap to use"], C_DIM, 24))
	var sid: String = slot.id
	var b := _btn("Selected" if selected else "Use", func() -> void:
		if not selected:
			models.equip(sid)
			_hide_drawer(_char_drawer), 68, not selected)
	b.disabled = selected
	vb.add_child(b)
	return pc


# ======================================================= history / memory ====

func _build_history_drawer() -> void:
	var made := _make_drawer("Chat & Memory", func() -> void: _hide_drawer(_hist_drawer))
	_hist_drawer = made[0]
	var v: VBoxContainer = made[1]
	_hist_tabs = TabContainer.new()
	_hist_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_hist_tabs)

	var hp := _vb()
	hp.name = "History"
	_hist_tabs.add_child(hp)
	_hist_search = _edit("Search messages...")
	_hist_search.text_changed.connect(func(_t: String) -> void: _refresh_history())
	hp.add_child(_hist_search)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hp.add_child(sc)
	_hist_list = _vb()
	sc.add_child(_hist_list)
	_clear_btn = _btn("Clear History", _on_clear_history)
	hp.add_child(_clear_btn)

	var mp := _vb()
	mp.name = "Memory"
	_hist_tabs.add_child(mp)
	mp.add_child(_lbl("Long-term facts she/he remembers about you (long_term_memory.json).", C_DIM, 26))
	var msc := ScrollContainer.new()
	msc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	msc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mp.add_child(msc)
	_mem_list = _vb()
	msc.add_child(_mem_list)
	var addrow := _hb()
	mp.add_child(addrow)
	_mem_input = _edit("Add a memory...")
	_mem_input.text_submitted.connect(func(t: String) -> void: _add_mem(t))
	addrow.add_child(_mem_input)
	addrow.add_child(_btn("Add", func() -> void: _add_mem(_mem_input.text), 84))
	mp.add_child(_btn("Clear All Memory", func() -> void: brain.clear_memory()))


func _add_mem(t: String) -> void:
	if brain.add_memory(t):
		_mem_input.text = ""


func _on_clear_history() -> void:
	if not _clear_armed:
		_clear_armed = true
		_clear_btn.text = "Tap again to confirm"
		await get_tree().create_timer(3.0).timeout
		_clear_armed = false
		_clear_btn.text = "Clear History"
		return
	_clear_armed = false
	_clear_btn.text = "Clear History"
	brain.clear_history()


func _on_history_changed() -> void:
	if _hist_drawer != null and _hist_drawer.visible:
		_refresh_history()


func _refresh_history() -> void:
	if brain == null or _hist_list == null:
		return
	_clear_children(_hist_list)
	var q := _hist_search.text.strip_edges().to_lower()
	var shown: Array = []
	for e in brain.history:
		if q == "" or str(e.text).to_lower().contains(q):
			shown.append(e)
	if shown.size() > 150:
		shown = shown.slice(shown.size() - 150)
	if shown.is_empty():
		_hist_list.add_child(_lbl("No messages yet." if q == "" else "No match.", C_DIM))
	for e in shown:
		_hist_list.add_child(_make_msg_row(e))
	await get_tree().process_frame
	var sc := _hist_list.get_parent() as ScrollContainer
	if sc != null:
		sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value)


func _make_msg_row(e: Dictionary) -> Control:
	var role := str(e.role)
	var outer := HBoxContainer.new()
	outer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.size_flags_stretch_ratio = 5.0
	var bg := Color(1, 1, 1, 0.07)
	var bd := C_BORDER
	if role == "user":
		bg = Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, 0.32)
		bd = C_ACCENT
	elif role == "error":
		bg = Color(0.3, 0.09, 0.11, 0.9)
		bd = C_ERR
	elif role == "event":
		bg = Color(1, 1, 1, 0.03)
	pc.add_theme_stylebox_override("panel", _style(bg, 20, bd, 1))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.size_flags_stretch_ratio = 1.0
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if role == "user":
		outer.add_child(spacer)
		outer.add_child(pc)
	else:
		outer.add_child(pc)
		outer.add_child(spacer)
	var v := _vb()
	pc.add_child(v)
	var who := "You"
	if role == "assistant":
		who = "%s  -  %s" % [tts.get_persona().name, str(e.get("emotion", ""))]
	elif role == "event":
		who = "Event"
	elif role == "error":
		who = "Problem"
	v.add_child(_lbl("%s   %s" % [who, str(e.get("time", "")).substr(11, 5)], C_DIM, 22))
	v.add_child(_lbl(str(e.text), C_TEXT, 28))
	if role == "assistant":
		var txt := str(e.text)
		var rb := _btn("Replay voice", func() -> void: tts.speak(txt), 56)
		rb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		rb.add_theme_font_size_override("font_size", 22)
		v.add_child(rb)
	return outer


func _refresh_memory() -> void:
	if brain == null or _mem_list == null:
		return
	_clear_children(_mem_list)
	if brain.memory.is_empty():
		_mem_list.add_child(_lbl("Nothing remembered yet. Facts you share are saved here automatically.", C_DIM))
	for i in brain.memory.size():
		var m: Dictionary = brain.memory[i]
		var row := _hb()
		var pc := PanelContainer.new()
		pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pc.add_theme_stylebox_override("panel", _style(Color(0.18, 0.16, 0.3, 0.7), 22, C_BORDER, 1))
		pc.add_child(_lbl(str(m.fact), C_TEXT, 28))
		row.add_child(pc)
		var idx := i
		row.add_child(_btn("Del", func() -> void: brain.remove_memory(idx), 76))
		_mem_list.add_child(row)


# ============================================================== settings ====

func _section(page: VBoxContainer, title: String) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pc.add_theme_stylebox_override("panel", _style(C_CARD, 20, C_BORDER, 1))
	page.add_child(pc)
	var inner := _vb()
	pc.add_child(inner)
	inner.add_child(_lbl(title, C_ACCENT.lightened(0.3), 28))
	return inner


func _tab_page(tabs: TabContainer, title: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = title
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tabs.add_child(sc)
	var v := _vb()
	sc.add_child(v)
	return v


func _build_settings_drawer() -> void:
	var made := _make_drawer("Settings", func() -> void:
		_save_api_fields()
		_hide_drawer(_set_drawer))
	_set_drawer = made[0]
	var v: VBoxContainer = made[1]
	_set_tabs = TabContainer.new()
	_set_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_set_tabs)
	_build_api_tab(_tab_page(_set_tabs, "API"))
	_build_voice_tab(_tab_page(_set_tabs, "Voice"))
	_build_avatar_tab(_tab_page(_set_tabs, "Character"))
	_build_outfit_tab(_tab_page(_set_tabs, "Outfit"))
	_build_partner_tab(_tab_page(_set_tabs, "Partner"))


# ---- API tab -------------------------------------------------------------

func _build_api_tab(v: VBoxContainer) -> void:
	var page := v
	v = _section(page, "Language model")
	var pr := _hb()
	v.add_child(pr)
	for pname in PROVIDERS.keys():
		var url: String = PROVIDERS[pname]
		pr.add_child(_btn(pname, func() -> void: _f_base.text = url, 70))
	_f_base = _edit("Base URL, e.g. https://api.groq.com/openai/v1")
	v.add_child(_f_base)
	_f_key = _edit("API key", "", true)
	v.add_child(_f_key)
	_f_model = _edit("Model name")
	v.add_child(_f_model)
	var mr := _hb()
	v.add_child(mr)
	_opt_models = OptionButton.new()
	_opt_models.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_models.custom_minimum_size.y = 84
	_opt_models.item_selected.connect(func(i: int) -> void: _f_model.text = _opt_models.get_item_text(i))
	mr.add_child(_opt_models)
	mr.add_child(_btn("Fetch models", _on_fetch_models, 84))
	v = _section(page, "Custom HTTP headers")
	_hdr_box = _vb()
	v.add_child(_hdr_box)
	v.add_child(_btn("+ Add header", func() -> void: _add_header_row("", ""), 76))
	_f_sketch = LineEdit.new()   # kept only so an old saved token is not lost
	v = _section(page, "Voice input (Whisper)")
	_f_wurl = _edit("Endpoint, e.g. https://api.groq.com/openai/v1/audio/transcriptions")
	v.add_child(_f_wurl)
	_f_wkey = _edit("Whisper API key", "", true)
	v.add_child(_f_wkey)
	_f_wmodel = _edit("Whisper model, e.g. whisper-1 / whisper-large-v3")
	v.add_child(_f_wmodel)
	v = _section(page, "Save & test")
	v.add_child(_btn("Save settings", func() -> void:
		_save_api_fields()
		_api_status.text = "Saved.", 76, true))
	v.add_child(_btn("Test connection", _on_test_connection))
	_api_status = _lbl("", C_DIM, 26)
	v.add_child(_api_status)


func _add_header_row(k: String, val: String) -> void:
	var row := _hb()
	row.set_meta("hdr", true)
	var ke := _edit("Header", k)
	var ve := _edit("Value", val)
	ke.size_flags_stretch_ratio = 0.8
	row.add_child(ke)
	row.add_child(ve)
	row.add_child(_btn("X", func() -> void: _remove_header_row(row), 84))
	_hdr_box.add_child(row)


func _remove_header_row(row: Control) -> void:
	_hdr_box.remove_child(row)
	row.queue_free()


func _load_api_fields() -> void:
	_f_base.text = str(api.cfg.base_url)
	_f_key.text = str(api.cfg.api_key)
	_f_model.text = str(api.cfg.model)
	_f_sketch.text = str(api.cfg.sketchfab_key)
	_f_wurl.text = str(api.cfg.whisper_url)
	_f_wkey.text = str(api.cfg.whisper_key)
	_f_wmodel.text = str(api.cfg.whisper_model)
	_clear_children(_hdr_box)
	var h: Variant = api.cfg.get("headers", {})
	if typeof(h) == TYPE_DICTIONARY:
		for k in h.keys():
			_add_header_row(str(k), str(h[k]))
	_f_turl.text = str(api.cfg.custom_tts_url)
	_f_tkey.text = str(api.cfg.custom_tts_key)
	_f_tmodel.text = str(api.cfg.custom_tts_model)
	_f_tvoice.text = str(api.cfg.custom_tts_voice)
	_custom_chk.button_pressed = bool(api.cfg.custom_tts_enabled)


func _save_api_fields() -> void:
	if api == null or _f_base == null:
		return
	api.cfg["base_url"] = _f_base.text.strip_edges()
	api.cfg["api_key"] = _f_key.text.strip_edges()
	api.cfg["model"] = _f_model.text.strip_edges()
	api.cfg["sketchfab_key"] = _f_sketch.text.strip_edges()
	api.cfg["whisper_url"] = _f_wurl.text.strip_edges()
	api.cfg["whisper_key"] = _f_wkey.text.strip_edges()
	api.cfg["whisper_model"] = _f_wmodel.text.strip_edges()
	var headers := {}
	for row in _hdr_box.get_children():
		if row is HBoxContainer and row.get_child_count() >= 2:
			var k: String = (row.get_child(0) as LineEdit).text.strip_edges()
			if k != "":
				headers[k] = (row.get_child(1) as LineEdit).text
	api.cfg["headers"] = headers
	api.cfg["custom_tts_url"] = _f_turl.text.strip_edges()
	api.cfg["custom_tts_key"] = _f_tkey.text.strip_edges()
	api.cfg["custom_tts_model"] = _f_tmodel.text.strip_edges()
	api.cfg["custom_tts_voice"] = _f_tvoice.text.strip_edges()
	api.cfg["custom_tts_enabled"] = _custom_chk.button_pressed
	api.save_config()


func _on_test_connection() -> void:
	_save_api_fields()
	_api_status.text = "Testing ..."
	var res: Dictionary = await api.chat([{"role": "user", "content": "Reply with the single word OK."}], 16, 0.0)
	if res.ok:
		_api_status.text = "Connected. Model replied: " + str(res.text).strip_edges().substr(0, 60)
	else:
		_api_status.text = "Failed: " + str(res.error)


func _on_fetch_models() -> void:
	_save_api_fields()
	_api_status.text = "Fetching models..."
	var res: Dictionary = await api.fetch_models()
	if not res.ok:
		_api_status.text = str(res.error)
		return
	_opt_models.clear()
	var sel := -1
	for i in res.models.size():
		_opt_models.add_item(str(res.models[i]))
		if str(res.models[i]) == _f_model.text:
			sel = i
	if sel >= 0:
		_opt_models.select(sel)
	_api_status.text = "%d models available. Pick one from the list." % res.models.size()


# ---- Voice tab -----------------------------------------------------------

func _build_voice_tab(v: VBoxContainer) -> void:
	var page := v
	_voice_info = _lbl("", C_DIM, 26)
	v.add_child(_voice_info)
	v = _section(page, "Voice presets")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(grid)
	for p in TTSAndLipSync.PRESETS:
		var pid: String = p.id
		var b := _btn("%s\n%s" % [p.label, p.tone], func() -> void: tts.select_preset(pid), 130)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 26)
		grid.add_child(b)
	_auto_link = CheckButton.new()
	_auto_link.text = "Auto-link voice to model gender"
	_auto_link.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			api.set_value("voice_auto_link", on))
	v.add_child(_auto_link)
	_lb_pitch = _lbl("Pitch", C_TEXT, 28)
	v.add_child(_lb_pitch)
	_sl_pitch = HSlider.new()
	_sl_pitch.min_value = 0.5
	_sl_pitch.max_value = 1.8
	_sl_pitch.step = 0.01
	_sl_pitch.custom_minimum_size.y = 60
	_sl_pitch.value_changed.connect(func(_x: float) -> void: _on_sliders())
	v.add_child(_sl_pitch)
	_lb_rate = _lbl("Rate", C_TEXT, 28)
	v.add_child(_lb_rate)
	_sl_rate = HSlider.new()
	_sl_rate.min_value = 0.6
	_sl_rate.max_value = 1.6
	_sl_rate.step = 0.01
	_sl_rate.custom_minimum_size.y = 60
	_sl_rate.value_changed.connect(func(_x: float) -> void: _on_sliders())
	v.add_child(_sl_rate)
	v = _section(page, "System voice")
	_opt_voice = OptionButton.new()
	_opt_voice.custom_minimum_size.y = 84
	_opt_voice.item_selected.connect(func(i: int) -> void:
		if not _syncing:
			tts.set_voice_override(tts.current_preset.id, str(_opt_voice.get_item_metadata(i))))
	v.add_child(_opt_voice)
	v.add_child(_btn("Test voice", func() -> void:
		tts.speak("Hello, main %s hoon. Yeh meri awaaz hai." % tts.current_preset.name)))
	v = _section(page, "Custom HTTP TTS (optional)")
	_custom_chk = CheckButton.new()
	_custom_chk.text = "Use custom HTTP TTS instead of system voices"
	_custom_chk.add_theme_font_size_override("font_size", 26)
	v.add_child(_custom_chk)
	_f_turl = _edit("TTS endpoint URL")
	_f_tkey = _edit("TTS API key", "", true)
	_f_tmodel = _edit("TTS model")
	_f_tvoice = _edit("TTS voice")
	for f in [_f_turl, _f_tkey, _f_tmodel, _f_tvoice]:
		v.add_child(f)
	v.add_child(_btn("Save voice settings", func() -> void:
		_save_api_fields()
		toast("Voice settings saved", 2.0)))


func _on_sliders() -> void:
	if _syncing:
		return
	_lb_pitch.text = "Pitch %.2f" % _sl_pitch.value
	_lb_rate.text = "Rate %.2f" % _sl_rate.value
	tts.set_pitch_rate(_sl_pitch.value, _sl_rate.value)


# ---- Avatar tab ----------------------------------------------------------

func _build_avatar_tab(v: VBoxContainer) -> void:
	var page := v
	_avatar_busy = _lbl("", C_ACCENT, 28)
	v.add_child(_avatar_busy)
	v = _section(page, "Character")
	v.add_child(_btn("Choose character", func() -> void: open_characters(), 80, true))
	v = _section(page, "Import a model (.glb / .vrm)")
	_import_target = OptionButton.new()
	_import_target.custom_minimum_size.y = 84
	for t in ["Save as Female 1 slot", "Save as Female 2 slot", "Save as new Female", "Save as Male"]:
		_import_target.add_item(t)
	v.add_child(_import_target)
	var r := _hb()
	v.add_child(r)
	r.add_child(_btn("Pick .glb file", _on_pick_file, 84))
	r.add_child(_btn("Scan Downloads", _on_scan_downloads, 84))
	_dl_box = _vb()
	v.add_child(_dl_box)
	v = _section(page, "Performance")
	v.add_child(_lbl("Auto lowers quality by itself if your phone cannot keep 50 fps.", C_DIM, 24))
	_opt_quality = OptionButton.new()
	_opt_quality.custom_minimum_size.y = 72
	for q in ["Auto", "High", "Medium", "Low (4 GB phones)"]:
		_opt_quality.add_item(q)
	_opt_quality.item_selected.connect(func(i: int) -> void:
		if _syncing:
			return
		var key: String = ["auto", "high", "medium", "low"][i]
		api.set_value("quality", key)
		var m := get_tree().current_scene
		if m != null and m.has_method("apply_quality"):
			m.apply_quality(key))
	v.add_child(_opt_quality)
	_fps_label = _lbl("", C_DIM, 24)
	v.add_child(_fps_label)
	v = _section(page, "Display & physics")
	_flip_chk = CheckButton.new()
	_flip_chk.text = "Flip facing (model looks away)"
	_flip_chk.toggled.connect(func(on: bool) -> void:
		api.set_value("flip_facing", on)
		models.apply_facing())
	v.add_child(_flip_chk)
	_hap_chk = CheckButton.new()
	_hap_chk.text = "Touch vibration"
	_hap_chk.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			api.set_value("haptics", on))
	v.add_child(_hap_chk)
	_springs_chk = CheckButton.new()
	_springs_chk.text = "Hair & cloth physics"
	_springs_chk.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			api.set_value("springs", on))
	v.add_child(_springs_chk)
	v.add_child(_lbl("Physics strength (lower = stiffer)", C_DIM, 24))
	_sl_spring = HSlider.new()
	_sl_spring.min_value = 0.3
	_sl_spring.max_value = 2.0
	_sl_spring.step = 0.05
	_sl_spring.custom_minimum_size.y = 56
	_sl_spring.value_changed.connect(func(x: float) -> void:
		if not _syncing:
			api.set_value("spring_strength", x))
	v.add_child(_sl_spring)
	v.add_child(_lbl("Direction (rotate if she faces sideways)", C_DIM, 24))
	_sl_yaw = HSlider.new()
	_sl_yaw.min_value = -180.0
	_sl_yaw.max_value = 180.0
	_sl_yaw.step = 5.0
	_sl_yaw.custom_minimum_size.y = 56
	_sl_yaw.value_changed.connect(func(x: float) -> void:
		if not _syncing:
			models.set_yaw_fix(x))
	v.add_child(_sl_yaw)
	_ragdoll_chk = CheckButton.new()
	_ragdoll_chk.text = "Active ragdoll physics (experimental)"
	_ragdoll_chk.toggled.connect(func(on: bool) -> void:
		api.set_value("ragdoll", on)
		avatar.set_ragdoll_enabled(on))
	v.add_child(_ragdoll_chk)
	v = _section(page, "Rig & lip-sync report")
	_rig_label = _lbl("", C_DIM, 26)
	v.add_child(_rig_label)
	v.add_child(_lbl("Mouth overlay calibration (only used when the model has no blendshapes/jaw)", C_DIM, 24))
	var names := ["Mouth left / right", "Mouth down / up", "Mouth back / forward", "Mouth size"]
	for i in 4:
		var l := _lbl(names[i], C_TEXT, 26)
		v.add_child(l)
		var sl := HSlider.new()
		sl.min_value = 0.5 if i == 3 else -1.0
		sl.max_value = 2.0 if i == 3 else 1.0
		sl.step = 0.01
		sl.value = 1.0 if i == 3 else 0.0
		sl.custom_minimum_size.y = 56
		sl.value_changed.connect(func(_x: float) -> void: _on_cal_changed())
		v.add_child(sl)
		_cal_sliders.append(sl)
	v.add_child(_btn("Test mouth (speak)", func() -> void:
		tts.speak("Aa ee oo aa ee oo. Hello, main apna muh hila rahi hoon."), 80))
	var pr := _hb()
	v.add_child(pr)
	pr.add_child(_btn("Procedural female", func() -> void: models.equip_fallback("female"), 80))
	pr.add_child(_btn("Procedural male", func() -> void: models.equip_fallback("male"), 80))


func _refresh_rig() -> void:
	if _rig_label == null:
		return
	_rig_label.text = models.rig_report()
	_syncing = true
	_sl_yaw.value = models.yaw_fix_for(str(models.current.get("id", "")))
	_syncing = false
	var c := models.get_mouth_cal()
	_syncing = true
	for i in 4:
		(_cal_sliders[i] as HSlider).value = float(c[i])
	_syncing = false


func _on_cal_changed() -> void:
	if _syncing:
		return
	models.set_mouth_cal(_cal_sliders[0].value, _cal_sliders[1].value, _cal_sliders[2].value, _cal_sliders[3].value)


func _rebuild_slot_list() -> void:
	if _slot_box == null or models == null:
		return
	_clear_children(_slot_box)
	for s in models.get_slots():
		var row := _hb()
		var tag := "installed" if s.available else "missing"
		row.add_child(_lbl("%s (%s, %s)" % [s.label, s.gender, tag], C_TEXT, 28))
		var sid: String = s.id
		if s.available:
			row.add_child(_btn("Equip", func() -> void: models.equip(sid), 72))
		if s.has("source"):
			var page := models.sketchfab_page(s)
			row.add_child(_btn("Sketchfab", func() -> void: OS.shell_open(page), 72))
		_slot_box.add_child(row)


func _build_file_dialog() -> void:
	_fd = FileDialog.new()
	_fd.theme = _theme
	_fd.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_fd.access = FileDialog.ACCESS_FILESYSTEM
	_fd.use_native_dialog = false
	_fd.filters = PackedStringArray(["*.glb, *.gltf, *.vrm ; 3D models"])
	_fd.title = "Pick a .glb / .gltf"
	_fd.file_selected.connect(_do_import)
	add_child(_fd)


func _on_pick_file() -> void:
	if OS.get_name() == "Android":
		OS.request_permissions()
	_fd.current_dir = models.download_dir()
	_fd.popup_centered_ratio(0.94)


func _on_scan_downloads() -> void:
	if OS.get_name() == "Android":
		OS.request_permissions()
	_clear_children(_dl_box)
	var found := models.list_downloads()
	if found.is_empty():
		_dl_box.add_child(_lbl("No .glb/.gltf found in Downloads (or storage permission not granted).", C_DIM, 26))
		return
	for p in found:
		var path: String = p
		_dl_box.add_child(_btn(path.get_file(), func() -> void: _do_import(path), 72))


func _do_import(path: String) -> void:
	var target: String = ["female_1", "female_2", "female_new", "male"][_import_target.selected]
	var id := await models.import_file(path, target)
	if id != "":
		toast("Imported and equipped", 2.5)
		_clear_children(_dl_box)


# ---- Partner tab -----------------------------------------------------------

func _build_partner_tab(v: VBoxContainer) -> void:
	var page := v
	v = _section(page, "About you")
	v.add_child(_lbl("She will use these to talk to you personally.", C_DIM, 24))
	_f_uname = _edit("Your name")
	_f_uname.text_changed.connect(func(t: String) -> void:
		if not _syncing:
			api.set_value("user_name", t.strip_edges()))
	v.add_child(_f_uname)
	_f_pet = _edit("What should she call you? (jaan, baby, boss ...)")
	_f_pet.text_changed.connect(func(t: String) -> void:
		if not _syncing:
			api.set_value("pet_name", t.strip_edges()))
	v.add_child(_f_pet)
	v = _section(page, "Relationship")
	_opt_rel = OptionButton.new()
	_opt_rel.custom_minimum_size.y = 72
	_opt_rel.add_item("Partner (girlfriend / boyfriend)")
	_opt_rel.add_item("Best friend")
	_opt_rel.item_selected.connect(func(i: int) -> void:
		if not _syncing:
			api.set_value("relationship", "partner" if i == 0 else "friend"))
	v.add_child(_opt_rel)
	v.add_child(_lbl("Her personality", C_DIM, 24))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(grid)
	for tr in ["caring", "playful", "shy", "romantic", "teasing", "calm"]:
		var key: String = tr
		var cb := CheckButton.new()
		cb.text = key.capitalize()
		cb.add_theme_font_size_override("font_size", 24)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.toggled.connect(func(on: bool) -> void:
			if _syncing:
				return
			var cur: Array = api.cfg.get("traits", [])
			if on and not cur.has(key):
				cur.append(key)
			elif not on:
				cur.erase(key)
			api.set_value("traits", cur))
		grid.add_child(cb)
		_trait_checks[key] = cb
	_greet_chk = CheckButton.new()
	_greet_chk.text = "She greets me first when I open the app"
	_greet_chk.add_theme_font_size_override("font_size", 24)
	_greet_chk.toggled.connect(func(on: bool) -> void:
		if not _syncing:
			api.set_value("greet_on_open", on))
	v.add_child(_greet_chk)


func _sync_partner() -> void:
	if _f_uname == null or api == null:
		return
	_syncing = true
	_f_uname.text = str(api.cfg.get("user_name", ""))
	_f_pet.text = str(api.cfg.get("pet_name", ""))
	_opt_rel.select(0 if str(api.cfg.get("relationship", "partner")) == "partner" else 1)
	var tr: Array = api.cfg.get("traits", [])
	for k in _trait_checks.keys():
		(_trait_checks[k] as CheckButton).button_pressed = tr.has(k)
	_greet_chk.button_pressed = bool(api.cfg.get("greet_on_open", true))
	_syncing = false


# floating hearts (affection feedback)
func spawn_hearts(count: int = 4) -> void:
	if _fx == null:
		return
	var vp := get_viewport().get_visible_rect().size
	for i in count:
		var h := Polygon2D.new()
		var pts := PackedVector2Array()
		for k in 28:
			var t := float(k) / 28.0 * TAU
			pts.append(Vector2(16.0 * pow(sin(t), 3.0), -(13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t))) * randf_range(1.4, 2.6))
		h.polygon = pts
		h.color = Color(1.0, 0.36, 0.5, 0.95)
		h.position = Vector2(vp.x * randf_range(0.3, 0.7), vp.y * randf_range(0.30, 0.45))
		_fx.add_child(h)
		var tw := create_tween().set_parallel(true)
		var delay := float(i) * 0.12
		tw.tween_property(h, "position:y", h.position.y - randf_range(220.0, 380.0), 1.7).set_delay(delay).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.tween_property(h, "position:x", h.position.x + randf_range(-70.0, 70.0), 1.7).set_delay(delay)
		tw.tween_property(h, "modulate:a", 0.0, 1.2).set_delay(delay + 0.5)
		tw.chain().tween_callback(h.queue_free)


# ---- Outfit tab ----------------------------------------------------------

func _build_outfit_tab(v: VBoxContainer) -> void:
	var page := v
	v = _section(page, "Outfit & accessories")
	v.add_child(_lbl("Separate parts of the current character (shoes, outerwear, accessories ...). She can also put these on / take them off herself when you ask. Clothes that are baked into the body mesh cannot be split.", C_DIM, 24))
	_outfit_all = CheckButton.new()
	_outfit_all.text = "Show all mesh parts (advanced)"
	_outfit_all.add_theme_font_size_override("font_size", 26)
	_outfit_all.toggled.connect(func(_on: bool) -> void: _refresh_outfit())
	v.add_child(_outfit_all)
	_outfit_box = _vb()
	v.add_child(_outfit_box)


func _refresh_outfit() -> void:
	if _outfit_box == null or models == null:
		return
	_clear_children(_outfit_box)
	var shown := 0
	for part in models.outfit_parts():
		if part.core:
			continue
		if not part.llm and not _outfit_all.button_pressed:
			continue
		shown += 1
		var cb := CheckButton.new()
		cb.text = str(part.label) + ("" if part.llm else "  (%s)" % part.id)
		cb.add_theme_font_size_override("font_size", 28)
		cb.button_pressed = not part.hidden
		var pid: String = part.id
		cb.toggled.connect(func(on: bool) -> void: models.set_part_hidden(pid, not on))
		_outfit_box.add_child(cb)
	if shown == 0:
		_outfit_box.add_child(_lbl("This character has no separate accessories. Turn on 'Show all mesh parts' to experiment.", C_DIM, 26))


# ---- Male Sketchfab tab --------------------------------------------------

func _build_male_tab(v: VBoxContainer) -> void:
	var page := v
	v = _section(page, "Browse male 3D models (Sketchfab)")
	v.add_child(_lbl("Downloadable models under %d triangles (safe for 60 FPS). Downloading needs your Sketchfab API token (Setup > API)." % ModelManager.MAX_TRIS, C_DIM, 26))
	var r := _hb()
	v.add_child(r)
	_f_msearch = _edit("Search", "anime boy character rigged")
	_f_msearch.text_submitted.connect(func(_t: String) -> void: _search_male(false))
	r.add_child(_f_msearch)
	r.add_child(_btn("Search", func() -> void: _search_male(false), 84))
	_male_status = _lbl("", C_DIM, 26)
	v.add_child(_male_status)
	_male_results = _vb()
	v.add_child(_male_results)
	_male_more = _btn("Load more", func() -> void: _search_male(true))
	_male_more.visible = false
	v.add_child(_male_more)


func _search_male(more: bool) -> void:
	_save_api_fields()
	_male_status.text = "Searching Sketchfab..."
	var res: Dictionary = await models.sketchfab_search(_f_msearch.text, _male_next if more else "")
	if not more:
		_clear_children(_male_results)
	if not res.ok:
		_male_status.text = str(res.error)
		return
	_male_next = str(res.next)
	for m in res.models:
		_male_results.add_child(_make_card(m))
	_male_more.visible = _male_next != ""
	_male_status.text = "%d shown" % _male_results.get_child_count()


func _make_card(m: Dictionary) -> Control:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", _style(Color(0.14, 0.13, 0.26, 0.85), 26, C_BORDER, 1))
	var hb := HBoxContainer.new()
	pc.add_child(hb)
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(190, 190)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	hb.add_child(tr)
	var vb := _vb()
	hb.add_child(vb)
	vb.add_child(_lbl(str(m.name), Color.WHITE, 30))
	vb.add_child(_lbl("%s tris | %s | %s" % [_fmt_int(int(m.faces)), str(m.author), str(m.license)], C_DIM, 24))
	var b := Button.new()
	b.text = "Download & Equip .glb"
	b.custom_minimum_size = Vector2(0, 76)
	b.add_theme_font_size_override("font_size", 26)
	vb.add_child(b)
	b.pressed.connect(func() -> void: _download_male(m, b))
	_load_thumb(str(m.thumb), tr)
	return pc


func _fmt_int(n: int) -> String:
	var s := str(n)
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out


func _load_thumb(url: String, tr: TextureRect) -> void:
	var tex: Texture2D = await models.sketchfab_thumbnail(url)
	if tex != null and is_instance_valid(tr):
		tr.texture = tex


func _download_male(m: Dictionary, b: Button) -> void:
	b.disabled = true
	b.text = "Downloading..."
	var res: Dictionary = await models.sketchfab_download(str(m.uid), str(m.name))
	if is_instance_valid(b):
		b.disabled = false
		b.text = "Download & Equip .glb"
	if res.ok:
		toast("Male model equipped", 3.0)
		_set_drawer.visible = false
	else:
		_male_status.text = str(res.error)
		toast(str(res.error), 6.0)
