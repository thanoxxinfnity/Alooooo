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
func _snap(n: String) -> void:
	await create_timer(0.7).timeout
	root.get_texture().get_image().save_png("/tmp/claude-0/shots/" + n + ".png")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	var ui = main.get_node("UI")
	ui.close_drawers()
	ui._onboard.visible = false
	var mm = main.get_node("Systems/ModelManager")
	var av = main.get_node("Systems/PhysicsAvatarController")
	await mm.equip("male_kuro")
	await create_timer(1.5).timeout
	# idle scheduler: collect states over 40 s
	var seen := {}
	var t := 0.0
	while t < 40.0:
		await create_timer(0.5).timeout
		t += 0.5
		seen[av._state] = true
	print("POSE idle states over 40s: ", seen.keys())
	ui.open_pose()
	await create_timer(0.6).timeout
	print("POSE parts=", av.pose_parts().size(), " other=", av.other_bones().size(), " frozen=", av.edit_mode, " tree_active=", av._tree.active)
	var bm: Dictionary = mm.current.bone_map
	var before := _ang(mm, "Left")
	ui.select_part(bm["LeftUpperArm"])
	(ui._pose_sl[2] as HSlider).value = 60.0     # tilt the arm sideways
	await create_timer(0.5).timeout
	var after := _ang(mm, "Left")
	print("POSE L arm angle ", snappedf(before, 1), " -> ", snappedf(after, 1), " (changed=", absf(after - before) > 10.0, ")")
	ui.select_part(bm["Head"])
	(ui._pose_sl[1] as HSlider).value = 40.0
	ui.select_part(bm["RightUpperArm"])
	(ui._pose_sl[0] as HSlider).value = -70.0
	await _snap("pose_edit")
	ui._pose_name.text = "test"
	ui._save_pose()
	var saved: Dictionary = main.get_node("Systems/APIClient").cfg.get("poses", {})
	print("POSE saved=", saved.keys(), " bones=", saved.get("male_kuro", {}).get("test", {}).keys())
	av.clear_manual()
	await create_timer(0.3).timeout
	print("POSE after reset arm=", snappedf(_ang(mm, "Left"), 1))
	av.import_manual(saved["male_kuro"]["test"])
	await create_timer(0.3).timeout
	print("POSE after load arm=", snappedf(_ang(mm, "Left"), 1))
	ui.close_pose()
	await create_timer(0.3).timeout
	print("POSE closed frozen=", av.edit_mode, " tree_active=", av._tree.active)
	quit()
