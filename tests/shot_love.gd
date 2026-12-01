extends SceneTree
func _snap(name: String) -> void:
	await create_timer(0.5).timeout
	root.get_texture().get_image().save_png("/tmp/claude-0/shots/" + name + ".png")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(3.0).timeout
	var ui = main.get_node("UI")
	var av = main.get_node("Systems/PhysicsAvatarController")
	var mm = main.get_node("Systems/ModelManager")
	await mm.equip("female_x_gawr_gura")
	await create_timer(1.5).timeout
	ui._onboard.visible = false
	ui.close_drawers()
	ui._show_bubble("Good morning jaan! Maine tumhe bahut miss kiya, aaj ka din kaisa raha?", false)
	av.play_gesture("hug")
	await create_timer(1.1).timeout
	ui.spawn_hearts(6)
	await _snap("l1_hug")
	ui.open_settings(4)
	await _snap("l2_partner")
	quit()
