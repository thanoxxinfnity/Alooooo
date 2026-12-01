extends SceneTree
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	var api = main.get_node("Systems/APIClient")
	var brain = main.get_node("Systems/BrainManager")
	var av = main.get_node("Systems/PhysicsAvatarController")
	var ui = main.get_node("UI")
	brain.clear_history()
	brain.clear_memory()
	api.cfg["base_url"] = "http://127.0.0.1:8099/v1"
	api.cfg["model"] = "mock-model"
	api.cfg["user_name"] = "Rahul"
	api.cfg["pet_name"] = "jaan"
	api.cfg["relationship"] = "partner"
	print("E2E configured=", api.is_configured())
	await brain.greet_on_open()
	await create_timer(1.0).timeout
	print("E2E history=", brain.history.size(), " last=", brain.history.back().get("text", ""), " emo=", brain.history.back().get("emotion", ""))
	print("E2E memory=", brain.memory.map(func(m): return m.fact))
	print("E2E gesture state=", av._state, " hearts_on_screen=", ui._fx.get_child_count())
	await brain.submit_text("tum bahut sundar ho", "typed")
	await create_timer(1.0).timeout
	print("E2E reply2=", brain.history.back().get("text", ""), " emo=", brain.history.back().get("emotion", ""), " state=", av._state)
	var r: Dictionary = await api.fetch_models()
	print("E2E models=", r.get("models", []))
	quit()
