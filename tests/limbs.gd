extends SceneTree
func _snap(name: String) -> void:
	await create_timer(0.8).timeout
	root.get_texture().get_image().save_png("/tmp/claude-0/shots/" + name + ".png")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	main.get_node("UI").close_drawers()
	main.get_node("UI").visible = false
	var mm = main.get_node("Systems/ModelManager")
	var av = main.get_node("Systems/PhysicsAvatarController")
	for id in ["female_x_gawr_gura", "female_x_mika_melatika", "female_x_wiz_konosuba", "female_x_murasaki_eta"]:
		await mm.equip(id)
		await create_timer(1.5).timeout
		await _snap("l_%s_ours" % id.substr(9))
		av.set_process(false)
		var sk: Skeleton3D = mm.current.skeleton
		sk.reset_bone_poses()
		await _snap("l_%s_raw" % id.substr(9))
		av.set_process(true)
	quit()
