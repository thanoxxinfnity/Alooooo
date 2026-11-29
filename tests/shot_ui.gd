extends SceneTree
var out := "/tmp/claude-0/shots/"
func _snap(name: String) -> void:
	await create_timer(0.6).timeout
	root.get_texture().get_image().save_png(out + name + ".png")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(out)
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(3.0).timeout
	var ui = main.get_node("UI")
	var brain = main.get_node("Systems/BrainManager")
	ui.close_drawers()
	await _snap("u1_home")
	ui._show_bubble("Namaste! Main Aria hoon. Aaj aapka din kaisa raha, kuch baat karein?", false)
	ui._quick.visible = true
	await _snap("u2_quick")
	ui._quick.visible = false
	ui._show_bubble("Problem: LLM is not configured. Open Settings > API and set Base URL and Model.", true)
	await _snap("u3_error")
	for t in 5:
		ui.open_settings(t)
		await _snap("u4_set%d" % t)
	ui.close_drawers()
	ui.open_history(0)
	await _snap("u5_hist")
	ui.open_history(1)
	await _snap("u6_mem")
	quit()
