extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _walk(n: Node, d: int) -> void:
	if n is Control and d < 6 and (n is Button or n is PanelContainer or n is HBoxContainer):
		var c := n as Control
		if c.get_global_rect().position.y < 140:
			print("TB ", "  ".repeat(d), n.get_class(), " ", n.name if not (n is Button) else (n as Button).text, " rect=", c.get_global_rect(), " min=", c.get_combined_minimum_size())
	for ch in n.get_children():
		_walk(ch, d + 1)
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	main.get_node("UI").close_drawers()
	await create_timer(0.3).timeout
	print("TB viewport=", root.get_visible_rect().size)
	_walk(main.get_node("UI"), 0)
	quit()
