extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _snap(name: String) -> void:
	await create_timer(0.05).timeout
	root.get_texture().get_image().save_png("/tmp/claude-0/shots/" + name + ".png")
var _base := {}
func _store(mm) -> void:
	var sk: Skeleton3D = mm.current.skeleton
	var bm: Dictionary = mm.current.bone_map
	_base.clear()
	for c in ["Spine", "Chest", "Neck", "Head", "LeftUpperArm", "RightUpperArm", "LeftForeArm", "RightForeArm"]:
		if bm.has(c): _base[bm[c]] = sk.get_bone_pose_rotation(bm[c])
func _pose_dev(av, mm) -> float:
	var sk: Skeleton3D = mm.current.skeleton
	var mx := 0.0
	for i in _base.keys():
		mx = maxf(mx, rad_to_deg((sk.get_bone_pose_rotation(i) as Quaternion).angle_to(_base[i])))
	return mx
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	var ui = main.get_node("UI")
	ui.close_drawers()
	ui._onboard.visible = false
	var mm = main.get_node("Systems/ModelManager")
	var av = main.get_node("Systems/PhysicsAvatarController")
	var cam: Camera3D = main.get_node("CameraRig/Camera3D")
	var vp := root.get_visible_rect().size
	for id in ["female_x_gawr_gura", "female_x_mika_melatika", "male_kuro"]:
		await mm.equip(id)
		await create_timer(1.5).timeout
		_store(mm)
		var base := 0.0
		var peak := 0.0
		# single chest poke
		var hit: Dictionary = {}
		for y in [0.34, 0.4, 0.46]:
			hit = av.poke_screen(cam, Vector2(vp.x * 0.5, vp.y * y), Vector2.ZERO, 1.4)
			if not hit.is_empty(): break
		for k in 30:
			await create_timer(0.03).timeout
			peak = maxf(peak, _pose_dev(av, mm))
			if k == 8: await _snap("rx_%s" % id)
		# spam 12 pokes quickly (should be throttled)
		var spam_peak := 0.0
		for k in 12:
			av.poke_screen(cam, Vector2(vp.x * 0.5, vp.y * 0.4), Vector2(20, 5), 3.0)
			await create_timer(0.05).timeout
			spam_peak = maxf(spam_peak, _pose_dev(av, mm))
		await create_timer(2.5).timeout
		var after := _pose_dev(av, mm)
		print("REACT ", id, " region=", hit.get("region", "-"), " idle_dev=", snappedf(base, 0.1), " peak_dev=", snappedf(peak, 0.1), " spam_peak=", snappedf(spam_peak, 0.1), " after_2.5s=", snappedf(after, 0.1))
	quit()
