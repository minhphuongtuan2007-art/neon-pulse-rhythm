extends SceneTree

const SIZES: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 720),
	Vector2i(1280, 960),
]

var _failed: int = 0


func _is_inside_scroll(node: Node, ui_root: Control) -> bool:
	var p: Node = node.get_parent()
	while p != null and p != ui_root:
		if p is ScrollContainer:
			return true
		p = p.get_parent()
	return false


func _check_bounds(ui_root: Control, screen_name: String, sz: Vector2i) -> void:
	var screen: Rect2 = Rect2(Vector2.ZERO, Vector2(sz)).grow(1.5)
	for node in ui_root.find_children("*", "Control", true, false):
		var c: Control = node as Control
		if not c.is_visible_in_tree():
			continue
		if _is_inside_scroll(c, ui_root):
			continue
		var r: Rect2 = c.get_global_rect()
		if r.size.x <= 0.0 or r.size.y <= 0.0:
			continue
		if not screen.encloses(r):
			_failed += 1
			push_error("OFF-SCREEN [%s @ %s]: %s rect=%s" % [screen_name, sz, c.get_class() + ":" + c.name, r])


func _check_focus(vp: SubViewport, screen_name: String, sz: Vector2i) -> void:
	if vp.gui_get_focus_owner() == null:
		_failed += 1
		push_error("NO FOCUS [%s @ %s]" % [screen_name, sz])


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	print("=== Neon Pulse 4x4 osu! UI Layout & Focus Audit ===")
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	if packed == null:
		push_error("Failed to load res://scenes/main.tscn")
		quit(1)
		return

	for sz in SIZES:
		var vp: SubViewport = SubViewport.new()
		vp.size = sz
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		root.add_child(vp)

		var main_node: Node = packed.instantiate()
		vp.add_child(main_node)
		await process_frame
		await process_frame
		await process_frame

		var hud: NeonHUD = main_node.get("hud") as NeonHUD
		var ui_root: Control = hud.get("_ui_root") as Control
		var main_screen: Control = hud.get("_main_menu_screen") as Control
		var ss_screen: Control = hud.get("_song_select_screen") as Control

		# 1. Screen 1 — Main Menu
		hud.show_title()
		await process_frame
		await process_frame
		_check_bounds(ui_root, "MainMenu", sz)
		_check_focus(vp, "MainMenu", sz)
		var main_owner_before: Control = vp.gui_get_focus_owner()

		# 1b. Settings Drawer pushed over Main Menu (focus trap + restore)
		hud.open_keybinds()
		hud.set_keybind_tab("shooter")
		await process_frame
		await process_frame
		_check_bounds(ui_root, "Settings(Shooter from Main)", sz)
		_check_focus(vp, "Settings(Shooter from Main)", sz)
		if main_screen.focus_behavior_recursive != Control.FOCUS_BEHAVIOR_DISABLED:
			_failed += 1
			push_error("FOCUS TRAP MISSING on MainMenu when Settings pushed @ %s" % sz)
		hud.set_keybind_tab("dual_shield")
		await process_frame
		await process_frame
		_check_bounds(ui_root, "Settings(DualShield from Main)", sz)
		hud.close_keybinds()
		await process_frame
		await process_frame
		_check_focus(vp, "MainMenu(restored)", sz)
		if main_owner_before != null and vp.gui_get_focus_owner() != main_owner_before:
			_failed += 1
			push_error("FOCUS NOT RESTORED on MainMenu @ %s" % sz)

		# 2. Screen 2 — Song Select Carousel (Shooter & Dual Shield, with a saved track delete button)
		hud.set_track_list([
			{"id": "demo", "label": "Neon Drive (Built-in Demo)", "path": "", "saved": false, "best_rank": "S"},
			{"id": "saved_1", "label": "My Saved Song (my_saved_song.mp3)", "path": "user://songs/my_saved_song.mp3", "saved": true, "best_rank": "A"},
		], "demo")
		hud.show_song_select()
		hud.set_selected_mode("shooter")
		await process_frame
		await process_frame
		_check_bounds(ui_root, "SongSelect(Shooter)", sz)
		_check_focus(vp, "SongSelect(Shooter)", sz)

		hud.set_selected_mode("dual_shield")
		await process_frame
		await process_frame
		_check_bounds(ui_root, "SongSelect(DualShield)", sz)
		_check_focus(vp, "SongSelect(DualShield)", sz)

		# Settings pushed over Song Select
		hud.open_keybinds()
		await process_frame
		await process_frame
		if ss_screen.focus_behavior_recursive != Control.FOCUS_BEHAVIOR_DISABLED:
			_failed += 1
			push_error("FOCUS TRAP MISSING on SongSelect when Settings pushed @ %s" % sz)
		hud.close_keybinds()
		await process_frame
		await process_frame
		_check_focus(vp, "SongSelect(restored)", sz)

		# 3. Screen 3 — Gameplay HUD (Shooter & Dual Shield)
		hud.show_gameplay("Neon Drive", "normal", "shooter")
		hud.on_score_changed(125400, 52, 4, 96.42, "S")
		hud.on_hp_changed(22.0, 100.0)
		hud.on_progress_changed(62.0, 249.0)
		hud.on_offset_changed(-15)
		await process_frame
		await process_frame
		_check_bounds(ui_root, "GameplayHUD(Shooter)", sz)

		hud.show_gameplay("Neon Drive", "hard", "dual_shield")
		hud.update_live_key(0, true, true, "LEFT", true)
		hud.update_live_key(1, true, true, "DOWN", true)
		await process_frame
		await process_frame
		_check_bounds(ui_root, "GameplayHUD(DualShield)", sz)

		# 4. Screen 5A — Pause & Settings over Pause
		hud.show_pause(true)
		await process_frame
		await process_frame
		_check_bounds(ui_root, "Pause", sz)
		_check_focus(vp, "Pause", sz)

		hud.open_keybinds()
		await process_frame
		await process_frame
		_check_bounds(ui_root, "Settings(from Pause)", sz)
		_check_focus(vp, "Settings(from Pause)", sz)
		hud.close_keybinds()
		await process_frame
		await process_frame
		_check_focus(vp, "Pause(restored)", sz)

		# 5. Screen 5B — Results Ranking
		hud.show_results(false, "SS", 284500, 180, 100.0, 320, 0, 0, 0, "normal", true)
		await process_frame
		await process_frame
		_check_bounds(ui_root, "Results(SS)", sz)
		_check_focus(vp, "Results(SS)", sz)

		print("  checked %dx%d: OK" % [sz.x, sz.y])
		main_node.queue_free()
		vp.queue_free()
		await process_frame

	print("UI LAYOUT AUDIT: %d failed" % _failed)
	quit(1 if _failed > 0 else 0)
