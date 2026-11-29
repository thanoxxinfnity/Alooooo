extends SceneTree
var out := "/tmp/claude-0/shots/"
func _snap(name: String) -> void:
	await create_timer(0.6).timeout
	root.get_texture().get_image().save_png(out + name + ".png")
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var tag := OS.get_environment("TAG")
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(3.0).timeout
	var ui = main.get_node("UI")
	ui.close_drawers()
	ui._show_bubble("Namaste! Main Aria hoon. Aaj aapka din kaisa raha, kuch baat karein?", false)
	ui._quick.visible = true
	await _snap("s_%s_home" % tag)
	ui._quick.visible = false
	ui.open_settings(1)
	await _snap("s_%s_voice" % tag)
	ui.open_settings(2)
	await _snap("s_%s_avatar" % tag)
	quit()
