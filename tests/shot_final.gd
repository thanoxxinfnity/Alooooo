extends SceneTree
func _snap(name: String) -> void:
	await create_timer(0.7).timeout
	root.get_texture().get_image().save_png("/tmp/claude-0/shots/" + name + ".png")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(3.0).timeout
	var ui = main.get_node("UI")
	ui._onboard.visible = false
	ui._show_bubble("Namaste! Main Aria hoon. Aaj aapka din kaisa raha, kuch baat karein aur mujhse kuch bhi poochh sakte ho?", false)
	await _snap("f1_home")
	ui.open_settings(2)
	await _snap("f2_perf")
	ui.close_drawers()
	await create_timer(0.5).timeout
	ui.open_characters()
	await _snap("f3_chars")
	quit()
