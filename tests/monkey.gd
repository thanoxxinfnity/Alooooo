extends SceneTree
## Random "monkey" run: hammer every feature and let the engine report errors.
func _initialize() -> void:
	call_deferred("_run")
func _run() -> void:
	seed(12345)
	var main: Node = load("res://Main.tscn").instantiate()
	root.add_child(main)
	await create_timer(2.5).timeout
	var ui = main.get_node("UI")
	var mm = main.get_node("Systems/ModelManager")
	var av = main.get_node("Systems/PhysicsAvatarController")
	var brain = main.get_node("Systems/BrainManager")
	var tts = main.get_node("Systems/TTSAndLipSync")
	var act = main.get_node("Systems/AndroidActions")
	var cam: Camera3D = main.get_node("CameraRig/Camera3D")
	var vp := root.get_visible_rect().size
	var slots: Array = []
	for s in mm.get_slots():
		if s.available: slots.append(s.id)
	var ops := 0
	for round in 14:
		var id: String = slots[round % slots.size()]
		await mm.equip(id)
		await create_timer(0.8).timeout
		for k in 24:
			var op := randi() % 12
			ops += 1
			match op:
				0, 1, 2:
					av._last_react = -10.0
					av.poke_screen(cam, Vector2(vp.x * randf_range(0.3, 0.7), vp.y * randf_range(0.2, 0.95)), Vector2(randf_range(-30, 30), randf_range(-30, 30)) if randf() < 0.3 else Vector2.ZERO, randf_range(0.5, 3.0))
				3:
					av.play_gesture(["wave", "nod", "shake", "bow", "cheer", "dance", "shrug", "stretch", "look", "bogus"][randi() % 10])
				4:
					av.turn(["left", "right", "front", "back", "spin", "x"][randi() % 6])
				5:
					ui.open_pose()
					var parts: Array = av.pose_parts()
					if not parts.is_empty():
						var p: Dictionary = parts[randi() % parts.size()]
						ui.select_part(p.idx)
						for sl in ui._pose_sl: (sl as HSlider).value = randf_range(-100, 100)
					await create_timer(0.1).timeout
					if randf() < 0.5: ui.close_pose()
				6:
					ui.open_settings(randi() % 4)
				7:
					ui.open_characters()
				8:
					ui.open_history(randi() % 2)
				9:
					ui.close_drawers()
				10:
					brain.emotion_changed.emit(["neutral", "happy", "thinking", "angry", "shy", "surprised"][randi() % 6])
				11:
					act.execute("OUTFIT", "shoe|off")
					act.execute("GESTURE", "wave")
					tts.speak("Hello there, testing one two three.")
			await create_timer(0.08).timeout
		ui.close_drawers()
		if ui.pose_mode: ui.close_pose()
		av.clear_manual()
	await brain.submit_text("hello there", "typed")
	await create_timer(0.5).timeout
	print("MONKEY done ops=", ops, " models=", slots.size())
	quit()
