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
	await create_timer(2.0).timeout
	var mm = main.get_node("Systems/ModelManager")
	var av = main.get_node("Systems/PhysicsAvatarController")
	var act = main.get_node("Systems/AndroidActions")
	await mm.equip("female_x_gawr_gura")
	await create_timer(1.5).timeout
	print("GEST idle   Rarm=", snappedf(_ang(mm, "Right"), 1), " Larm=", snappedf(_ang(mm, "Left"), 1))
	act.execute("GESTURE", "wave")
	await create_timer(1.0).timeout
	print("GEST wave   state=", av._state, " Rarm=", snappedf(_ang(mm, "Right"), 1), " (expect large = raised)")
	act.execute("GESTURE", "cheer")
	await create_timer(1.2).timeout
	print("GEST cheer  state=", av._state, " Larm=", snappedf(_ang(mm, "Left"), 1), " Rarm=", snappedf(_ang(mm, "Right"), 1))
	var r0 = mm.avatar_root.rotation.y
	act.execute("TURN", "left")
	await create_timer(1.0).timeout
	print("GEST turn   yaw ", snappedf(r0, 0.01), " -> ", snappedf(mm.avatar_root.rotation.y, 0.01))
	act.execute("TURN", "front")
	await create_timer(1.0).timeout
	print("GEST front  yaw ", snappedf(mm.avatar_root.rotation.y, 0.01))
	print("GEST bad name -> ", av.play_gesture("backflip"))
	await create_timer(5.0).timeout
	print("GEST after  state=", av._state)
	quit()
