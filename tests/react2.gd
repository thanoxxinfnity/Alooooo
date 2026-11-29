extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _ang(mm: Node, side: String) -> float:
	var sk: Skeleton3D = mm.current.skeleton
	var bm: Dictionary = mm.current.bone_map
	var pu: Vector3 = sk.global_transform * sk.get_bone_global_pose(bm[side + "UpperArm"]).origin
	var pf: Vector3 = sk.global_transform * sk.get_bone_global_pose(bm[side + "ForeArm"]).origin
	var d := (pf - pu).normalized()
	return rad_to_deg(acos(clampf(-d.y, -1.0, 1.0)))
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	main.get_node("UI").close_drawers()
	var mm = main.get_node("Systems/ModelManager")
	var av = main.get_node("Systems/PhysicsAvatarController")
	var cam: Camera3D = main.get_node("CameraRig/Camera3D")
	var vp := root.get_visible_rect().size
	await mm.equip("female_x_gawr_gura")
	await create_timer(2.0).timeout
	print("RX2 before: L=", snappedf(_ang(mm, "Left"), 1), " R=", snappedf(_ang(mm, "Right"), 1), " state=", av._state)
	var hit: Dictionary = {}
	for y in [0.34, 0.4, 0.46]:
		hit = av.poke_screen(cam, Vector2(vp.x * 0.5, vp.y * y), Vector2.ZERO, 1.4)
		if not hit.is_empty(): break
	print("RX2 hit=", hit.get("bone", "-"), " ", hit.get("region", "-"))
	for k in 8:
		await create_timer(0.25).timeout
		print("RX2 t=", snappedf((k + 1) * 0.25, 0.01), " L=", snappedf(_ang(mm, "Left"), 1), " R=", snappedf(_ang(mm, "Right"), 1), " state=", av._state, " fl_cp=", snappedf(av._fl.get("cp", 0.0), 0.001), " fl_fl=", snappedf(av._fl.get("fl", 0.0), 0.001), " emo=", av.emotion)
	quit()
