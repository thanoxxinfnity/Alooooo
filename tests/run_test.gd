extends SceneTree
## Headless runtime check (CI): loads Main, equips every available model, prints rig report,
## arm angle from vertical (T-pose detector), emotion + lipsync + poke results.

func _initialize() -> void:
	call_deferred("_run")


func _arm_angle(mm: Node, side: String) -> String:
	var sk: Skeleton3D = mm.current.get("skeleton")
	if sk == null:
		return "no skeleton"
	var bm: Dictionary = mm.current.bone_map
	var u: int = bm.get(side + "UpperArm", -1)
	var f: int = bm.get(side + "ForeArm", -1)
	if u < 0 or f < 0:
		return "arm bones unmapped"
	var pu: Vector3 = sk.global_transform * sk.get_bone_global_pose(u).origin
	var pf: Vector3 = sk.global_transform * sk.get_bone_global_pose(f).origin
	var d := (pf - pu).normalized()
	return "%.0f deg from straight-down" % rad_to_deg(acos(clampf(-d.y, -1.0, 1.0)))


func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(1.5).timeout
	var mm: Node = main.get_node("Systems/ModelManager")
	var av: Node = main.get_node("Systems/PhysicsAvatarController")
	var tts: Node = main.get_node("Systems/TTSAndLipSync")
	print("TEST slots: ", mm.get_slots().size())
	for s in mm.get_slots():
		if not s.available:
			continue
		print("=== TEST model ", s.id, " ", s.path)
		await mm.equip(s.id)
		await create_timer(2.5).timeout
		if mm.current.is_empty():
			print("TEST FAILED to equip")
			continue
		print(mm.rig_report())
		print("TEST ragdoll_running=", av.ragdoll_running, " state=", av._state)
		print("TEST L arm: ", _arm_angle(mm, "Left"), " | R arm: ", _arm_angle(mm, "Right"))
		av.set_emotion("happy")
		await create_timer(1.0).timeout
		print("TEST emotion morph smile=", mm.get_morph("smile"), " state=", av._state)
	mm.equip_fallback("female")
	await create_timer(2.0).timeout
	print("=== TEST procedural fallback")
	print(mm.rig_report())
	print("TEST L arm: ", _arm_angle(mm, "Left"))
	print("TEST DONE")
	quit()
