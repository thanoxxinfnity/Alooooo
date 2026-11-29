extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _meas(av, sb) -> float:
	var mx := 0.0
	for e in sb.bones:
		var q: Quaternion = av.get("_skel").get_bone_pose_rotation(e.i)
		if is_nan(q.x): return 999.0
		mx = maxf(mx, rad_to_deg(q.angle_to(e.rest_q)))
	return mx
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.0).timeout
	var mm = main.get_node("Systems/ModelManager")
	var av = main.get_node("Systems/PhysicsAvatarController")
	for id in ["female_x_wiz_konosuba", "female_x_murasaki_eta", "female_x_rose"]:
		await mm.equip(id)
		await create_timer(1.5).timeout
		var sb: SpringBones = av.springs
		var idle := 0.0
		for k in 90:
			await process_frame
			idle = maxf(idle, _meas(av, sb))
		var shake := 0.0
		for k in 90:
			av.pose_head_yaw = sin(k * 0.4) * 0.5
			av.pose_hip_roll = sin(k * 0.3) * 0.1
			await process_frame
			shake = maxf(shake, _meas(av, sb))
		av.pose_head_yaw = 0.0
		av.pose_hip_roll = 0.0
		print("SPRING ", id, " bones=", sb.bones.size(), " idle_max_deg=", snappedf(idle, 0.1), " headshake_max_deg=", snappedf(shake, 0.1))
	quit()
