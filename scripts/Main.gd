extends Node3D
## Scene bootstrap: studio lights, touch orbit/zoom camera, tap/swipe poke
## routing and wiring of every system.

@onready var camera_rig: Node3D = $CameraRig
@onready var camera: Camera3D = $CameraRig/Camera3D
@onready var avatar_root: Node3D = $AvatarRoot
@onready var key_light: DirectionalLight3D = $KeyLight
@onready var fill_light: DirectionalLight3D = $FillLight
@onready var rim_light: DirectionalLight3D = $RimLight
@onready var api: APIClient = $Systems/APIClient
@onready var actions: AndroidActions = $Systems/AndroidActions
@onready var models: ModelManager = $Systems/ModelManager
@onready var avatar: PhysicsAvatarController = $Systems/PhysicsAvatarController
@onready var tts: TTSAndLipSync = $Systems/TTSAndLipSync
@onready var brain: BrainManager = $Systems/BrainManager
@onready var ui: HistoryAndSettingsUI = $UI

const MIN_DIST := 0.9
const MAX_DIST := 5.0

var _yaw := 0.0
var _pitch := 0.10
var _dist := 3.1
var _pivot_y := 0.95
var _t_yaw := 0.0
var _t_pitch := 0.10
var _t_dist := 3.1
var _t_pivot := 0.95

var _touches: Dictionary = {}            # finger index -> position
var _mode := ""                          # "", "orbit", "avatar", "pinch"
var _press_pos := Vector2.ZERO
var _press_ms := 0
var _moved := 0.0
var _pinch_prev := 0.0
var _last_swipe_ms := 0
var _swipe_notified := false


func _ready() -> void:
	Engine.max_fps = 60
	Engine.physics_ticks_per_second = 30
	get_tree().set_quit_on_go_back(false)
	if OS.get_name() == "Android":
		OS.request_permissions()
	_setup_lights()

	api.load_config()
	models.setup(api, avatar_root)
	tts.setup(api, models)
	avatar.setup(models, api, tts, camera)
	brain.setup(api, actions, tts, models)
	actions.outfit_requested.connect(func(a: String) -> void: models.llm_outfit(a))
	actions.gesture_requested.connect(func(g: String) -> void: avatar.play_gesture(g))
	actions.turn_requested.connect(func(d: String) -> void: avatar.turn(d))
	ui.setup(api, models, tts, brain, avatar, actions)

	models.model_equipped.connect(_on_model_equipped)
	avatar.touched.connect(_on_avatar_touched)
	avatar.affection.connect(func(_k: String) -> void: ui.spawn_hearts(6))
	api.config_changed.connect(_maybe_greet)
	ui.pose_mode_changed.connect(_on_pose_mode)
	brain.emotion_changed.connect(avatar.set_emotion)

	apply_quality(str(api.cfg.get("quality", "auto")))
	_apply_camera(1.0)
	await get_tree().process_frame
	await models.equip_best_available()
	if not api.is_configured():
		ui.show_onboarding()
	else:
		_maybe_greet()


func _setup_lights() -> void:
	# 3-point studio rig. Only the key light casts (cheap) shadows.
	key_light.rotation_degrees = Vector3(-38.0, 32.0, 0.0)
	key_light.light_energy = 0.8
	key_light.light_color = Color(1.0, 0.98, 0.95)
	key_light.shadow_enabled = true
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 8.0
	key_light.shadow_bias = 0.03
	fill_light.rotation_degrees = Vector3(-18.0, -55.0, 0.0)
	fill_light.light_energy = 0.22
	fill_light.light_color = Color(0.8, 0.86, 1.0)
	fill_light.shadow_enabled = false
	rim_light.rotation_degrees = Vector3(-14.0, 165.0, 0.0)
	rim_light.light_energy = 0.5
	rim_light.light_color = Color(0.85, 0.9, 1.0)
	rim_light.shadow_enabled = false


func _on_model_equipped(info: Dictionary) -> void:
	avatar.attach_model(info)
	_maybe_capture_thumb(str(info.id))
	tts.on_model_changed(str(info.gender))
	var h: float = float(info.get("height", 1.65))
	_t_pivot = h * 0.58
	_t_dist = clampf(h * 1.85, 2.2, 4.2)
	_t_yaw = 0.0
	_t_pitch = 0.08


var _pose_saved_cam := Vector2.ZERO

func _on_pose_mode(on: bool) -> void:
	if on:
		_pose_saved_cam = Vector2(_t_pivot, _t_dist)
		# look at the hips-ish height so the upper body sits in the top half of the screen
		_t_pivot = float(models.current.get("height", 1.65)) * 0.40
		_t_dist = clampf(_t_dist * 1.05, 2.4, 3.6)
	else:
		_t_pivot = _pose_saved_cam.x
		_t_dist = _pose_saved_cam.y


var _greeted := false


func _maybe_greet() -> void:
	if _greeted or not api.is_configured() or models.current.is_empty():
		return
	_greeted = true
	brain.greet_on_open()


func _on_avatar_touched(region: String, strength: float, _pos: Vector3, emotion: String) -> void:
	brain.on_touch(region, strength, emotion)
	if (emotion == "shy" or emotion == "happy") and (region.contains("head") or region.contains("cheek") or region.contains("hand") or region.contains("hair")):
		ui.spawn_hearts(3)


# ================================================================= input ====

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			if _touches.size() == 1:
				_begin_press(st.position)
			else:
				_mode = "pinch"
				_pinch_prev = _pinch_distance()
		else:
			_touches.erase(st.index)
			if _mode == "pinch":
				if _touches.is_empty():
					_mode = ""
			elif _touches.is_empty():
				_end_press(st.position)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _mode == "pinch":
			var d := _pinch_distance()
			if _pinch_prev > 1.0 and d > 1.0:
				_t_dist = clampf(_t_dist * (_pinch_prev / d), MIN_DIST, MAX_DIST)
			_pinch_prev = d
		else:
			_drag(sd)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_t_dist = clampf(_t_dist * 0.92, MIN_DIST, MAX_DIST)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_t_dist = clampf(_t_dist * 1.08, MIN_DIST, MAX_DIST)


func _pinch_distance() -> float:
	var pts := _touches.values()
	if pts.size() < 2:
		return 0.0
	return (pts[0] as Vector2).distance_to(pts[1])


func _begin_press(pos: Vector2) -> void:
	_press_pos = pos
	_press_ms = Time.get_ticks_msec()
	_moved = 0.0
	_swipe_notified = false
	brain.notify_user_activity()
	if ui.pose_mode:
		var part := avatar.pick_part(camera, pos)
		if part >= 0:
			ui.select_part(part)
		_mode = "posedrag" if ui._pose_sel >= 0 else "orbit"
		return
	if avatar.pick(camera, pos):
		_mode = "avatar"
		avatar.set_look_target_screen(camera, pos)
	else:
		_mode = "orbit"
		avatar.set_look_target_screen(camera, pos)


func _drag(sd: InputEventScreenDrag) -> void:
	_moved += sd.relative.length()
	brain.notify_user_activity()
	if _mode == "posedrag":
		var sel: int = ui._pose_sel
		var mv := avatar.get_manual(sel)
		mv.y += sd.relative.x * 0.012          # horizontal drag: turn
		mv.x += sd.relative.y * 0.012          # vertical drag: bend
		avatar.set_manual(sel, mv)
		ui.refresh_pose_sliders()
		return
	if _mode == "orbit":
		_t_yaw -= sd.relative.x * 0.0055
		_t_pitch = clampf(_t_pitch + sd.relative.y * 0.0040, -0.35, 0.85)
		avatar.set_look_target_screen(camera, sd.position)
	elif _mode == "avatar":
		var now := Time.get_ticks_msec()
		if _moved > 40.0 and sd.relative.length() > 5.0 and now - _last_swipe_ms > 400:
			_last_swipe_ms = now
			var strength := clampf(sd.relative.length() / 18.0, 0.6, 3.0)
			var res := avatar.poke_screen(camera, sd.position, sd.relative, strength, not _swipe_notified)
			if not res.is_empty():
				_swipe_notified = true


func _end_press(pos: Vector2) -> void:
	var held := Time.get_ticks_msec() - _press_ms
	if _mode == "avatar" and _moved < 28.0 and held < 700:
		avatar.poke_screen(camera, pos, Vector2.ZERO, 1.4)
	_mode = ""


# ================================================================ camera ====

func _process(delta: float) -> void:
	_apply_camera(clampf(delta * 9.0, 0.0, 1.0))
	_monitor_fps(delta)


func _apply_camera(w: float) -> void:
	_yaw = lerp_angle(_yaw, _t_yaw, w)
	_pitch = lerpf(_pitch, _t_pitch, w)
	_dist = lerpf(_dist, _t_dist, w)
	_pivot_y = lerpf(_pivot_y, _t_pivot, w)
	camera_rig.position = Vector3(0.0, _pivot_y, 0.0)
	camera_rig.rotation = Vector3(-_pitch, _yaw, 0.0)
	camera.position = Vector3(0.0, 0.0, _dist)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if ui != null and ui.any_drawer_open():
			ui.close_drawers()
		else:
			get_tree().quit()


## First time a character is shown, save a real thumbnail for the Characters picker.
func _maybe_capture_thumb(id: String) -> void:
	if models.current.get("fallback", false):
		return
	var slot := models.get_slot(id)
	if slot.is_empty() or models.has_thumb(slot):
		return
	await get_tree().create_timer(1.8).timeout
	if str(models.current.get("id", "")) != id:
		return
	ui.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	ui.visible = true
	var thumb := models.crop_thumb(img, camera)
	if thumb != null:
		DirAccess.make_dir_recursive_absolute("user://thumbs")
		thumb.save_png("user://thumbs/%s.png" % models.thumb_key(slot))
		models.slots_changed.emit()


# ============================================================== quality ====
## "auto" starts at medium and only ever steps DOWN when the phone cannot hold ~50 fps.
var quality_level := "medium"
var fps_avg := 60.0
var _fps_t := 0.0
var _fps_n := 0
var _fps_sum := 0.0
var _low_since := 0.0


func apply_quality(setting: String) -> void:
	var level := setting
	if setting == "auto":
		level = quality_level if quality_level != "" else "medium"
	quality_level = level
	var vp := get_viewport()
	match level:
		"high":
			vp.msaa_3d = Viewport.MSAA_2X
			vp.scaling_3d_scale = 1.0
			vp.mesh_lod_threshold = 1.0
			key_light.shadow_enabled = true
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			avatar.spring_interval = 0.0
		"low":
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.scaling_3d_scale = 0.75
			vp.mesh_lod_threshold = 3.0
			key_light.shadow_enabled = false
			avatar.spring_interval = 1.0 / 20.0
		_:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.scaling_3d_scale = 1.0
			vp.mesh_lod_threshold = 2.0
			key_light.shadow_enabled = true
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
			avatar.spring_interval = 1.0 / 30.0


func _monitor_fps(delta: float) -> void:
	_fps_t += delta
	_fps_n += 1
	_fps_sum += delta
	if _fps_t >= 1.0:
		fps_avg = float(_fps_n) / maxf(_fps_sum, 0.001)
		_fps_t = 0.0
		_fps_n = 0
		_fps_sum = 0.0
		if str(api.cfg.get("quality", "auto")) == "auto" and fps_avg < 48.0:
			_low_since += 1.0
			if _low_since >= 4.0 and quality_level != "low":
				_low_since = 0.0
				quality_level = "low" if quality_level == "medium" else "low"
				apply_quality("auto")
		else:
			_low_since = 0.0
