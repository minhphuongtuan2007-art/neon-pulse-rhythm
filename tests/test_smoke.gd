extends SceneTree

var _failures: Array[String] = []


func _init() -> void:
	call_deferred("_run")


func _assert(cond: bool, msg: String) -> void:
	if not cond:
		_failures.append(msg)
		push_error("ASSERT FAILED: " + msg)


func _run() -> void:
	print("=== Neon Pulse 4x4 Headless Smoke Test ===")

	# 1. Validate demo charts for all 3 difficulties (Easy = tap+hold only; Normal/Hard = tap+double+hold)
	for diff in ["easy", "normal", "hard"]:
		var chart: Dictionary = BeatmapData.generate_demo_chart(diff)
		var errs: Array[String] = BeatmapData.validate_chart(chart)
		var n_arr: Array = chart.get("notes", []) as Array
		var d_cnt: int = 0
		var h_cnt: int = 0
		for item in n_arr:
			var t_str: String = str((item as Dictionary).get("type", "tap"))
			if t_str == "double":
				d_cnt += 1
			elif t_str == "hold":
				h_cnt += 1
		print("  demo chart [%s]: %d notes (%d double-notes, %d holds), %d errors" % [diff, n_arr.size(), d_cnt, h_cnt, errs.size()])
		for e in errs:
			print("    ERR: " + e)
		_assert(n_arr.size() >= 15, "demo chart %s has too few notes" % diff)
		if diff == "easy":
			_assert(d_cnt == 0, "demo chart easy should have no double notes")
		else:
			_assert(d_cnt >= 2, "demo chart %s missing double notes" % diff)
		_assert(h_cnt >= 1, "demo chart %s missing hold notes" % diff)
		_assert(errs.is_empty(), "demo chart %s failed validation (%d errors)" % [diff, errs.size()])

	# 2. Validate procedural chart generator for arbitrary MP3 parameters
	for diff in ["easy", "normal", "hard"]:
		var p_chart: Dictionary = BeatmapData.generate_procedural_chart("TestSong", "test.mp3", 140.0, 90.0, diff, 42)
		var p_errs: Array[String] = BeatmapData.validate_chart(p_chart)
		var p_arr: Array = p_chart.get("notes", []) as Array
		var pd_cnt: int = 0
		var ph_cnt: int = 0
		for item in p_arr:
			var t_str: String = str((item as Dictionary).get("type", "tap"))
			if t_str == "double":
				pd_cnt += 1
			elif t_str == "hold":
				ph_cnt += 1
		print("  procedural chart [%s]: %d notes (%d double-notes, %d holds), %d errors" % [diff, p_arr.size(), pd_cnt, ph_cnt, p_errs.size()])
		for e in p_errs:
			print("    ERR: " + e)
		if diff == "easy":
			_assert(pd_cnt == 0, "procedural chart easy should have no double notes")
		else:
			_assert(pd_cnt >= 2, "procedural chart %s missing double notes" % diff)
		_assert(ph_cnt >= 1, "procedural chart %s missing hold notes" % diff)
		_assert(p_errs.is_empty(), "procedural chart %s failed validation" % diff)

	# 3. Validate SynthAudio builders + built-in AudioAnalyzer rhythm sync
	var demo_wav: AudioStreamWAV = SynthAudio.build_demo_track()
	var demo_len: float = demo_wav.get_length()
	print("  demo track WAV length: %.2fs" % demo_len)
	_assert(demo_len > 30.0, "demo track length too short: %.2f" % demo_len)
	_assert(SynthAudio.build_sfx_shoot().get_length() > 0.05, "shoot SFX empty")
	_assert(SynthAudio.build_sfx_hit().get_length() > 0.05, "hit SFX empty")
	_assert(SynthAudio.build_sfx_miss().get_length() > 0.05, "miss SFX empty")
	_assert(SynthAudio.build_sfx_countdown(true).get_length() > 0.05, "countdown SFX empty")

	# Verify Drop 1 downbeat (18.75s) has a locked note on Normal & Hard demo charts
	for drop_diff in ["normal", "hard"]:
		var d_chart: Dictionary = BeatmapData.generate_demo_chart(drop_diff)
		var has_drop1: bool = false
		for n_item in (d_chart.get("notes", []) as Array):
			if absf(float((n_item as Dictionary).get("time", -1.0)) - 18.75) <= 0.02:
				has_drop1 = true
				break
		_assert(has_drop1, "demo chart %s should have a note locked on Drop 1 downbeat (18.75s)" % drop_diff)

	# Verify pure-GDScript AudioAnalyzer detects 128 BPM (±3) and generates valid synced charts
	var analysis: Dictionary = AudioAnalyzer.analyze_stream(demo_wav)
	var det_bpm: float = float(analysis.get("bpm", 0.0))
	var det_onsets: Array = analysis.get("onsets", []) as Array
	print("  audio analyzer: ok=%s bpm=%.1f onsets=%d" % [str(analysis.get("ok", false)), det_bpm, det_onsets.size()])
	_assert(bool(analysis.get("ok", false)), "AudioAnalyzer should succeed on demo WAV")
	_assert(absf(det_bpm - 128.0) <= 3.0, "AudioAnalyzer BPM should be ~128.0, got %.1f" % det_bpm)
	_assert(det_onsets.size() >= 30, "AudioAnalyzer should detect >= 30 onsets, got %d" % det_onsets.size())
	for sync_diff in ["easy", "normal", "hard"]:
		var s_chart: Dictionary = BeatmapData.generate_audio_synced_chart("Neon Drive", "demo.wav", analysis, sync_diff)
		var s_errs: Array[String] = BeatmapData.validate_chart(s_chart)
		var s_notes: Array = s_chart.get("notes", []) as Array
		var s_dbl: int = 0
		for sn in s_notes:
			if str((sn as Dictionary).get("type", "tap")) == "double":
				s_dbl += 1
		print("  audio-synced chart [%s]: %d notes (%d doubles), %d errors" % [sync_diff, s_notes.size(), s_dbl, s_errs.size()])
		_assert(s_errs.is_empty(), "audio-synced chart %s failed validation" % sync_diff)
		if sync_diff == "easy":
			_assert(s_dbl == 0, "audio-synced easy chart should have 0 double notes")

	# 4. Audio bus wiring
	_assert(AudioServer.get_bus_index("Music") >= 0, "Music bus missing")
	_assert(AudioServer.get_bus_index("SFX") >= 0, "SFX bus missing")

	# 5. Load & instantiate main scene and test core gameplay state transitions
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_assert(packed != null, "failed to load res://scenes/main.tscn")
	var main_node: Node = packed.instantiate()
	root.add_child(main_node)

	await process_frame
	await process_frame

	_assert(main_node.get("arena") != null, "arena @onready null")
	_assert(main_node.get("hud") != null, "hud @onready null")
	_assert(main_node.get("music_player") != null, "music_player @onready null")
	var fd_chk: FileDialog = main_node.get("file_dialog") as FileDialog
	_assert(fd_chk != null and fd_chk.use_native_dialog and fd_chk.file_mode == FileDialog.FILE_MODE_OPEN_FILES, "Mp3FileDialog should use native OS dialog with multi-file select")

	# Explicitly test Normal difficulty (default is now Easy for newcomers)
	main_node.call("set_no_fail", false)
	main_node.call("set_relax_empty", false)
	main_node.call("set_speed_scale", 1.0)
	main_node.call("_on_difficulty_changed", "normal")
	main_node.call("start_game")
	await process_frame
	_assert(int(main_node.call("get_game_state")) == 1, "expected COUNTDOWN state after start_game()")

	# Force PLAYING at exact first note timestamp to verify hitscan PERFECT hit math
	var rt_notes: Array = main_node.get("_runtime_notes") as Array
	_assert(not rt_notes.is_empty(), "_runtime_notes should not be empty")
	var first_n: Dictionary = rt_notes[0] as Dictionary
	var first_dir: String = str(first_n["dir"])
	var first_lane: int = int(first_n["lane"])
	var first_time: float = float(first_n["time"])

	main_node.set("_state", 2) # PLAYING
	main_node.set("_song_time", first_time)
	main_node.call("set_facing_dir", first_dir)
	var judgement: String = str(main_node.call("fire_lane", first_lane))
	print("  simulated hit on note[0] (%s lane %d @ %.3fs) -> %s" % [first_dir, first_lane, first_time, judgement])
	_assert(judgement == "PERFECT", "expected PERFECT hit, got " + judgement)

	var stats: Dictionary = main_node.call("get_stats") as Dictionary
	_assert(int(stats["score"]) == 300, "expected score 300, got %d" % int(stats["score"]))
	_assert(int(stats["combo"]) == 1, "expected combo 1, got %d" % int(stats["combo"]))

	# Verify miss deduction (Normal = -6 HP)
	main_node.call("_register_miss", rt_notes[1] as Dictionary)
	var stats2: Dictionary = main_node.call("get_stats") as Dictionary
	_assert(int(stats2["combo"]) == 0, "expected combo reset to 0 on miss")
	_assert(is_equal_approx(float(stats2["hp"]), 94.0), "expected hp 94 after 1 Normal miss, got %.1f" % float(stats2["hp"]))

	# Verify 100ms post-hit grace window on empty shot vs MISS after grace (Normal = -6 HP)
	# Use a lane guaranteed empty at current _song_time (or far ahead after demo end)
	var empty_lane: int = -1
	for cand_lane in [1, 2, 3, 4]:
		var has_visible: bool = false
		for n_item in rt_notes:
			var nd_chk: Dictionary = n_item as Dictionary
			if str(nd_chk.get("state", "pending")) == "pending" and str(nd_chk.get("dir", "")) == first_dir and int(nd_chk.get("lane", 0)) == cand_lane:
				var dt_chk: float = float(nd_chk.get("time", 0.0)) - first_time
				if dt_chk <= float(main_node.get("_approach_time")) + 0.30 and dt_chk >= -0.18:
					has_visible = true
					break
		if not has_visible:
			empty_lane = cand_lane
			break
	var grace_time: float = first_time if empty_lane > 0 else 44.5
	if empty_lane < 0:
		empty_lane = 1
	main_node.set("_song_time", grace_time)
	var lht_map: Dictionary = main_node.get("_last_hit_time_by_lane") as Dictionary
	lht_map[empty_lane] = grace_time
	var grace_j: String = str(main_node.call("fire_lane", empty_lane))
	_assert(grace_j == "GRACE", "expected GRACE on empty double-tap within 100ms, got " + grace_j)

	# Advance past 100ms grace and verify empty shot counts as a MISS (drains 6 HP on Normal)
	main_node.set("_song_time", grace_time + 0.25)
	var miss_before: int = int(stats2["miss"])
	var empty_j: String = str(main_node.call("fire_lane", empty_lane))
	_assert(empty_j == "MISS", "expected MISS when shot hits no note after grace, got " + empty_j)
	var stats3: Dictionary = main_node.call("get_stats") as Dictionary
	_assert(int(stats3["miss"]) == miss_before + 1, "empty shot should increment miss count")
	_assert(int(stats3["combo"]) == 0, "empty shot should reset combo to 0")
	_assert(is_equal_approx(float(stats3["hp"]), 88.0), "empty shot should drain 6 HP on Normal (expected 88.0), got %.1f" % float(stats3["hp"]))

	# Verify early-lane shooting (destroy visible tap note far before Strike Zone)
	var early_n: Dictionary = {}
	for cand_item in rt_notes:
		var cand: Dictionary = cand_item as Dictionary
		if str(cand.get("state", "pending")) == "pending" and str(cand.get("type", "tap")) == "tap":
			early_n = cand
			break
	_assert(not early_n.is_empty(), "expected a pending tap note for early-hit test")
	var early_dir: String = str(early_n["dir"])
	var early_lane: int = int(early_n["lane"])
	var early_time: float = float(early_n["time"])
	var score_before_early: int = int(stats3["score"])
	main_node.set("_song_time", early_time - 1.1)
	main_node.call("set_facing_dir", early_dir)
	var early_j: String = str(main_node.call("fire_lane", early_lane))
	print("  simulated early hit (%s lane %d @ %.3fs, fired 1.1s early) -> %s" % [early_dir, early_lane, early_time, early_j])
	_assert(early_j == "HIT", "expected early HIT, got " + early_j)
	_assert(str(early_n["state"]) == "hit", "expected tap note state to be 'hit'")
	var stats4: Dictionary = main_node.call("get_stats") as Dictionary
	_assert(int(stats4["score"]) == score_before_early + 200, "expected score +200 for early HIT, got %d" % int(stats4["score"]))
	main_node.call("release_lane", early_lane)

	# Verify Double Note (prime 1st lane, then shoot 2nd lane within sync window -> DOUBLE!)
	for rel_l in [1, 2, 3, 4]:
		main_node.call("release_lane", rel_l)
	var dbl_a: Dictionary = {}
	var dbl_b: Dictionary = {}
	for cand_item in rt_notes:
		var cand: Dictionary = cand_item as Dictionary
		if str(cand.get("type", "tap")) == "double" and str(cand.get("state", "pending")) == "pending":
			if dbl_a.is_empty():
				dbl_a = cand
			elif int(cand.get("pairId", 0)) == int(dbl_a.get("pairId", -1)):
				dbl_b = cand
				break
	_assert(not dbl_a.is_empty() and not dbl_b.is_empty(), "expected a double-note pair in demo chart")
	main_node.set("_song_time", float(dbl_a["time"]))
	main_node.call("set_facing_dir", str(dbl_a["dir"]))
	var hp_before_dbl: float = float((main_node.call("get_stats") as Dictionary)["hp"])
	var combo_before_dbl: int = int((main_node.call("get_stats") as Dictionary)["combo"])
	var p1: String = str(main_node.call("fire_lane", int(dbl_a["lane"])))
	_assert(p1 == "DOUBLE_PRIME", "expected DOUBLE_PRIME on 1st twin press, got " + p1)
	_assert(is_equal_approx(float((main_node.call("get_stats") as Dictionary)["hp"]), hp_before_dbl), "priming double note must not drain HP")
	var p2: String = str(main_node.call("fire_lane", int(dbl_b["lane"])))
	_assert(p2 == "DOUBLE!", "expected DOUBLE! on 2nd twin press, got " + p2)
	_assert(str(dbl_a["state"]) == "hit" and str(dbl_b["state"]) == "hit", "both double-note twins should be hit")
	_assert(int((main_node.call("get_stats") as Dictionary)["combo"]) == combo_before_dbl + 2, "double note should add +2 combo")
	main_node.call("release_lane", int(dbl_a["lane"]))
	main_node.call("release_lane", int(dbl_b["lane"]))
	print("  double note verified: %s -> %s" % [p1, p2])

	# Verify Long (Hold) Note completion and early-release break
	var holds_found: Array = []
	for cand_item in rt_notes:
		var cand: Dictionary = cand_item as Dictionary
		if str(cand.get("type", "tap")) == "hold" and str(cand.get("state", "pending")) == "pending":
			holds_found.append(cand)
	_assert(holds_found.size() >= 2, "expected at least 2 hold notes in demo chart")
	var h1: Dictionary = holds_found[0] as Dictionary
	var h1_dur: float = float(h1["duration"])
	main_node.set("_song_time", float(h1["time"]))
	main_node.call("set_facing_dir", str(h1["dir"]))
	var hs1: String = str(main_node.call("fire_lane", int(h1["lane"])))
	_assert(hs1 == "HOLD_START", "expected HOLD_START, got " + hs1)
	main_node.call("step_holds", h1_dur + 0.05)
	_assert(str(h1["state"]) == "hit", "expected hold note to complete as 'hit'")
	main_node.call("release_lane", int(h1["lane"]))

	var h2: Dictionary = holds_found[1] as Dictionary
	main_node.set("_song_time", float(h2["time"]))
	main_node.call("set_facing_dir", str(h2["dir"]))
	var hp_before_break: float = float((main_node.call("get_stats") as Dictionary)["hp"])
	var hs2: String = str(main_node.call("fire_lane", int(h2["lane"])))
	_assert(hs2 == "HOLD_START", "expected HOLD_START on hold #2, got " + hs2)
	main_node.call("step_holds", 0.08)
	main_node.call("release_lane", int(h2["lane"]))
	_assert(str(h2["state"]) == "miss", "releasing hold early should mark 'miss'")
	_assert(is_equal_approx(float((main_node.call("get_stats") as Dictionary)["hp"]), hp_before_break - 6.0), "broken hold should drain 6 HP on Normal")
	print("  hold note verified: full clear + early-release break")

	# Verify assist mods (Relax empty shot, No-Fail prevents Game Over, 0.75x Speed)
	main_node.set("_song_time", 44.5)
	main_node.call("set_relax_empty", true)
	var relax_j: String = str(main_node.call("fire_lane", 1))
	_assert(relax_j == "EMPTY", "Relax mode should forgive empty shot as EMPTY, got " + relax_j)
	main_node.call("set_relax_empty", false)

	main_node.call("set_speed_scale", 0.75)
	_assert(is_equal_approx((main_node.get("music_player") as AudioStreamPlayer).pitch_scale, 0.75), "0.75x speed should set music_player.pitch_scale = 0.75")
	main_node.call("set_speed_scale", 1.0)

	main_node.call("set_no_fail", true)
	main_node.set("_hp", 2.0)
	main_node.set("_song_time", float(h2["time"]) + 10.0)
	var nf_j: String = str(main_node.call("fire_lane", 1))
	_assert(nf_j == "MISS", "No-Fail still registers MISS")
	_assert(int(main_node.call("get_game_state")) == 2, "No-Fail must prevent Game Over at 0 HP")
	main_node.call("set_no_fail", false)
	print("  assist mods verified: grace, relax, 0.75x speed, no-fail")

	# Verify Keybind Settings (defaults, rebind, conflict swap, preset, reset)
	main_node.call("reset_keybinds")
	var kb0: Dictionary = main_node.call("get_keybinds") as Dictionary
	_assert(int(kb0["aim_up"]) == KEY_W, "default aim_up should be KEY_W")
	_assert(int(kb0["shoot_1"]) == KEY_1, "default shoot_1 should be KEY_1")
	_assert(str(main_node.call("resolve_action_for_keycode", KEY_UP)) == "aim_up", "KEY_UP fallback should resolve to aim_up")

	main_node.call("set_keybind", "shoot_1", KEY_J)
	_assert(str(main_node.call("resolve_action_for_keycode", KEY_J)) == "shoot_1", "KEY_J should resolve to shoot_1 after rebind")
	var arena_node: Node = main_node.get("arena") as Node
	var labels_after: Array = arena_node.get("lane_key_labels") as Array
	_assert(str(labels_after[0]) == "J", "arena lane_key_labels[0] should update to 'J'")

	main_node.call("set_keybind", "shoot_2", KEY_J)
	var kb_swap: Dictionary = main_node.call("get_keybinds") as Dictionary
	_assert(int(kb_swap["shoot_1"]) == KEY_2 and int(kb_swap["shoot_2"]) == KEY_J, "conflict swap failed for shoot_1/shoot_2")

	main_node.call("apply_keybind_preset", "arrows_zxcv")
	_assert(str(main_node.call("resolve_action_for_keycode", KEY_Z)) == "shoot_1", "arrows_zxcv preset: KEY_Z should be shoot_1")
	_assert(str(main_node.call("resolve_action_for_keycode", KEY_UP)) == "aim_up", "arrows_zxcv preset: KEY_UP should be aim_up")
	print("  keybinds: defaults, rebind, swap, preset verified")

	# Verify song library auto-discovery & safe audio volume muting
	var lib: Array = main_node.call("get_library_tracks") as Array
	var found_demo: bool = false
	for item in lib:
		var entry: Dictionary = item as Dictionary
		if str(entry.get("id", "")).to_lower() == "demo":
			found_demo = true
	_assert(found_demo, "expected built-in demo track to be present in track library")

	main_node.call("set_music_volume", 0.0)
	var m_idx: int = AudioServer.get_bus_index("Music")
	_assert(AudioServer.is_bus_mute(m_idx), "Music bus should mute at linear 0.0 instead of storing -inf dB")
	main_node.call("set_music_volume", 1.0)
	_assert(not AudioServer.is_bus_mute(m_idx), "Music bus should unmute when volume > 0.0")
	print("  library & audio volume mute safety verified (%d tracks)" % lib.size())

	# Verify Dual Shield gamemode (chart adapter, auto-swap, color matching, wrong-color reject)
	var ds_chart: Dictionary = BeatmapData.adapt_chart_for_dual_shield(BeatmapData.generate_demo_chart("normal"))
	var ds_notes: Array = ds_chart.get("notes", []) as Array
	var blue_cnt: int = 0
	var red_cnt: int = 0
	for item in ds_notes:
		var c_str: String = str((item as Dictionary).get("color", ""))
		if c_str == "blue":
			blue_cnt += 1
		elif c_str == "red":
			red_cnt += 1
	_assert(blue_cnt > 0 and red_cnt > 0, "Dual Shield chart must contain both blue and red notes")

	main_node.call("reset_keybinds")
	main_node.call("set_game_mode", "dual_shield")
	main_node.call("start_game")
	main_node.set("_state", 2)
	var dirs0: Dictionary = main_node.call("get_shield_dirs") as Dictionary
	_assert(str(dirs0["blue"]) == "UP" and str(dirs0["red"]) == "RIGHT", "expected initial Blue=UP, Red=RIGHT")
	# Test auto-swap when Red moves onto Blue's side
	main_node.call("set_red_dir", "UP")
	var dirs1: Dictionary = main_node.call("get_shield_dirs") as Dictionary
	_assert(str(dirs1["blue"]) == "RIGHT" and str(dirs1["red"]) == "UP", "expected auto-swap Blue=RIGHT, Red=UP")
	_assert(str(main_node.call("resolve_action_for_keycode", KEY_W)) == "aim_up", "Dual Shield: KEY_W should be Blue UP")
	_assert(str(main_node.call("resolve_action_for_keycode", KEY_UP)) == "red_up", "Dual Shield: KEY_UP should be Red UP")

	# Test Blue accepts Blue, rejects Red, Red accepts Red
	var rt_shield: Array = main_node.get("_shield_notes") as Array
	rt_shield.clear()
	rt_shield.append({"id": 1, "time": 2.0, "dir": "UP", "color": "blue", "state": "pending"})
	rt_shield.append({"id": 2, "time": 3.0, "dir": "LEFT", "color": "red", "state": "pending"})
	rt_shield.append({"id": 3, "time": 4.0, "dir": "DOWN", "color": "red", "state": "pending"})
	main_node.call("set_blue_dir", "UP")
	main_node.call("set_red_dir", "DOWN")
	main_node.call("evaluate_shield_arrival_at", 2.0)
	_assert(str((rt_shield[0] as Dictionary)["state"]) == "hit", "Blue bar should accept Blue note")
	_assert(int((main_node.call("get_stats") as Dictionary)["score"]) == 300, "Dual Shield block should award 300 pts")

	# Move Blue bar to LEFT where Red note arrives -> forgiven inside 130ms grace, rejected past 130ms!
	main_node.call("set_blue_dir", "LEFT")
	main_node.call("evaluate_shield_arrival_at", 3.10)
	_assert(str((rt_shield[1] as Dictionary)["state"]) == "pending", "Dual Shield should forgive within 130ms grace")
	main_node.call("evaluate_shield_arrival_at", 3.15)
	_assert(str((rt_shield[1] as Dictionary)["state"]) == "miss", "Blue bar must reject Red note past 130ms grace")
	_assert(is_equal_approx(float((main_node.call("get_stats") as Dictionary)["hp"]), 94.0), "Wrong color block should drain 6 HP on Normal")

	# Red bar stays on DOWN where Red note arrives -> accepted!
	main_node.call("evaluate_shield_arrival_at", 4.0)
	_assert(str((rt_shield[2] as Dictionary)["state"]) == "hit", "Red bar should accept Red note")
	print("  dual shield verified: %d blue / %d red, swap, color match & reject" % [blue_cnt, red_cnt])

	# Verify ScoreStore persistence, top-5 sorting & NEW RECORD flag
	var tmp_scores: ScoreStore = ScoreStore.new("user://test_scores_smoke.json")
	var r1: bool = tmp_scores.record_score("demo", "shooter", "normal", 10000, 91.5, 25, "A")
	var r2: bool = tmp_scores.record_score("demo", "shooter", "normal", 25000, 98.2, 60, "S")
	var r3: bool = tmp_scores.record_score("demo", "shooter", "normal", 15000, 93.0, 35, "A")
	_assert(r1 and r2 and not r3, "ScoreStore new-record flags incorrect")
	var top_list: Array = tmp_scores.get_scores("demo", "shooter", "normal")
	_assert(top_list.size() == 3 and int((top_list[0] as Dictionary)["score"]) == 25000, "ScoreStore should sort descending")
	_assert(tmp_scores.get_best_rank("demo", "shooter", "normal") == "S", "ScoreStore best rank should be S")
	# Verify normalized filename keys match across different Windows paths & persist after reload
	_assert(ScoreStore.make_key("C:\\Music\\track.mp3", "shooter", "easy") == ScoreStore.make_key("C:/Users/AppData/songs/track.mp3", "shooter", "easy"), "ScoreStore should normalize full MP3 paths by filename")
	tmp_scores.record_score("C:\\Music\\track.mp3", "shooter", "easy", 42000, 99.0, 50, "S")
	var reloaded_scores: ScoreStore = ScoreStore.new("user://test_scores_smoke.json")
	var mp3_list: Array = reloaded_scores.get_scores("C:/Users/Other/songs/track.mp3", "shooter", "easy")
	_assert(mp3_list.size() == 1 and int((mp3_list[0] as Dictionary)["score"]) == 42000, "reloaded ScoreStore should retrieve saved MP3 record across path changes")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_scores_smoke.json"))
	# Verify legacy full-path score key migration & merging
	var mig_path: String = "user://test_scores_migrate.json"
	var mf: FileAccess = FileAccess.open(mig_path, FileAccess.WRITE)
	mf.store_string(JSON.stringify({
		"d:\\bạc phận.mp3|shooter|normal": [{"score": 184300, "accuracy": 78.76, "max_combo": 92, "rank": "B", "timestamp": 100}],
		"c:/users/loq/songs/bạc phận.mp3|shooter|normal": [{"score": 210000, "accuracy": 88.5, "max_combo": 110, "rank": "A", "timestamp": 200}],
	}))
	mf.close()
	var mig_store: ScoreStore = ScoreStore.new(mig_path)
	var mig_arr: Array = mig_store.get_scores("Bạc Phận.mp3", "shooter", "normal")
	_assert(mig_arr.size() == 2 and int((mig_arr[0] as Dictionary)["score"]) == 210000, "legacy full-path keys should merge & sort descending")
	_assert(mig_store.get_best_rank_any_difficulty("Bạc Phận.mp3", "shooter") == "A", "best rank across any difficulty should return A")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(mig_path))
	print("  score store verified: top-5 sort, legacy migration & reload persistence")

	# Verify Retry is restricted strictly to PAUSED screen & _finish_run saves to store
	var orig_store: ScoreStore = main_node.get("_score_store") as ScoreStore
	var tmp_run_store: ScoreStore = ScoreStore.new("user://test_scores_run.json")
	main_node.set("_score_store", tmp_run_store)
	main_node.set("_state", 2) # PLAYING
	main_node.set("_score", 12345)
	main_node.call("_on_pause_retry_requested")
	_assert(int(main_node.call("get_game_state")) == 2 and int((main_node.call("get_stats") as Dictionary)["score"]) == 12345, "retry must be ignored outside PAUSED")
	main_node.call("_finish_run", false)
	_assert(int(main_node.call("get_game_state")) == 4, "expected RESULTS (4) after _finish_run")
	_assert(tmp_run_store.get_scores("demo", main_node.call("get_game_mode"), str(main_node.get("_difficulty"))).size() == 1, "_finish_run should save local record")
	main_node.set("_state", 3) # PAUSED
	main_node.call("_on_pause_retry_requested")
	_assert(int(main_node.call("get_game_state")) == 1, "retry should work from PAUSED state")
	main_node.set("_score_store", orig_store)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_scores_run.json"))
	print("  pause-only retry & end-of-run record save verified")

	# Verify Streak Fire VFX tiers, particle emission & reset
	var a_vfx: ArenaRenderer = main_node.get("arena") as ArenaRenderer
	a_vfx.reduced_motion = false
	a_vfx.streak_combo = 0
	_assert(a_vfx.get_streak_tier() == 0, "combo 0 should be tier 0")
	a_vfx.streak_combo = 10
	_assert(a_vfx.get_streak_tier() == 1, "combo 10 should be tier 1 (ON FIRE)")
	a_vfx.streak_combo = 25
	_assert(a_vfx.get_streak_tier() == 2, "combo 25 should be tier 2 (BLAZING)")
	a_vfx.streak_combo = 50
	_assert(a_vfx.get_streak_tier() == 3, "combo 50 should be tier 3 (OVERDRIVE)")
	a_vfx.streak_combo = 30
	for _s in range(6):
		a_vfx._process(0.05)
	_assert((a_vfx.get("_fire_particles") as Array).size() > 0, "fire particles should spawn at combo 30")
	a_vfx.clear_effects()
	_assert(a_vfx.streak_combo == 0 and (a_vfx.get("_fire_particles") as Array).is_empty(), "clear_effects should reset streak fire")
	print("  streak fire VFX verified: tiers 0-3, particles & reset")

	# Verify Note Volume slider wiring (separate from Music/SFX buses)
	main_node.call("set_note_volume", 0.0)
	var hit_p: AudioStreamPlayer = main_node.get("sfx_hit") as AudioStreamPlayer
	_assert(hit_p.volume_db <= -79.0, "sfx_hit should mute at note_vol 0.0")
	main_node.call("set_note_volume", 0.5)
	_assert(is_equal_approx(hit_p.volume_db, linear_to_db(0.5)), "sfx_hit volume_db should match linear_to_db(0.5)")
	main_node.call("set_note_volume", 0.9)
	print("  note volume verified: 0% mute & 50% linear dB")

	# Verify Pause -> Continue triggers 3-2-1 countdown before returning to PLAYING
	main_node.set("_state", 2) # PLAYING
	main_node.call("_toggle_pause")
	_assert(int(main_node.call("get_game_state")) == 3, "expected PAUSED (3) after first _toggle_pause()")
	main_node.call("_toggle_pause")
	_assert(int(main_node.call("get_game_state")) == 1 and bool(main_node.get("_resuming_from_pause")), "expected COUNTDOWN (1) with _resuming_from_pause on Continue")
	main_node.call("_process", 0.7)
	main_node.call("_process", 0.7)
	main_node.call("_process", 0.7)
	_assert(int(main_node.call("get_game_state")) == 2 and not bool(main_node.get("_resuming_from_pause")), "expected PLAYING (2) after 3-2-1 resume countdown")
	print("  resume countdown verified: PAUSED -> 3-2-1 -> PLAYING")

	# Verify Song Select preview starts at Drop 1 (18.75s) and stops cleanly restoring 0 dB
	main_node.set("_state", 0) # TITLE
	main_node.call("_on_track_selected", "demo")
	_assert(bool(main_node.call("is_previewing")), "selecting a track in TITLE should start song preview")
	_assert(is_equal_approx(float(main_node.get("_preview_start_sec")), 18.75), "demo preview should start at Drop 1 (18.75s), got %.2f" % float(main_node.get("_preview_start_sec")))
	var mp: AudioStreamPlayer = main_node.get("music_player") as AudioStreamPlayer
	_assert(mp.playing, "music_player should be playing during preview")
	main_node.call("stop_song_preview")
	_assert(not bool(main_node.call("is_previewing")) and is_equal_approx(mp.volume_db, 0.0), "stop_song_preview should reset state and restore 0 dB")
	print("  song preview verified: Drop 1 start (18.75s) & clean stop")

	# Verify persistent user://songs library import & safe removal
	var tmp_src_user: String = "user://_tmp_import_test.mp3"
	var tmp_src_abs: String = ProjectSettings.globalize_path(tmp_src_user)
	var tf: FileAccess = FileAccess.open(tmp_src_user, FileAccess.WRITE)
	tf.store_buffer(PackedByteArray([0xFF, 0xFB, 0x90, 0x00, 0x01, 0x02, 0x03, 0x04]))
	tf.close()
	var saved_mp3_path: String = str(main_node.call("import_mp3_to_library", tmp_src_abs))
	_assert(not saved_mp3_path.is_empty() and FileAccess.file_exists(saved_mp3_path), "import_mp3_to_library should save file into user://songs/")
	main_node.call("_scan_song_library")
	var lib_after: Array = main_node.call("get_library_tracks") as Array
	var found_saved: bool = false
	for li in lib_after:
		var ld: Dictionary = li as Dictionary
		if str(ld.get("path", "")).get_file() == "_tmp_import_test.mp3" and bool(ld.get("saved", false)):
			found_saved = true
	_assert(found_saved, "imported song should appear in library with saved=true")
	var removed_ok: bool = bool(main_node.call("remove_saved_track", saved_mp3_path))
	_assert(removed_ok and not FileAccess.file_exists(saved_mp3_path), "remove_saved_track should delete saved MP3 from user://songs/")
	DirAccess.remove_absolute(tmp_src_abs)
	print("  persistent song library verified: import, scan, saved flag & remove")

	# Verify LyricsLoader (.lrc multi-timestamp, UTF-8 Vietnamese, demo, ID3v2 USLT) & ArenaRenderer floating lyrics
	var lrc_sample: String = "[ar:Test]\n[offset:-500]\n[00:02.50][00:10.00]Ánh đèn neon rực sáng\n[00:05.00]Beat line two"
	var lrc_parsed: Array = LyricsLoader.parse_lrc(lrc_sample)
	_assert(lrc_parsed.size() == 3, "parse_lrc should expand multi-timestamp line into 3 entries, got %d" % lrc_parsed.size())
	_assert(is_equal_approx(float((lrc_parsed[0] as Dictionary)["time"]), 2.0) and str((lrc_parsed[0] as Dictionary)["text"]) == "Ánh đèn neon rực sáng", "parse_lrc should apply offset and preserve Vietnamese UTF-8")
	var demo_lyr: Array = LyricsLoader.get_demo_lyrics()
	_assert(demo_lyr.size() >= 8, "demo lyrics should have >= 8 synced lines")

	# Synthetic ID3v2.3 USLT UTF-8 extraction test
	var tmp_id3_path: String = ProjectSettings.globalize_path("user://_tmp_id3_test.mp3")
	var uslt_body: PackedByteArray = PackedByteArray([3, 0x65, 0x6E, 0x67, 0])
	uslt_body.append_array("[00:01.00]Embedded line one\n[00:04.00]Dòng nhạc thứ hai".to_utf8_buffer())
	var fsz: int = uslt_body.size()
	var frame: PackedByteArray = PackedByteArray([0x55, 0x53, 0x4C, 0x54, (fsz >> 24) & 0xFF, (fsz >> 16) & 0xFF, (fsz >> 8) & 0xFF, fsz & 0xFF, 0, 0])
	frame.append_array(uslt_body)
	var tsz: int = frame.size()
	var id3_hdr: PackedByteArray = PackedByteArray([0x49, 0x44, 0x33, 3, 0, 0, (tsz >> 21) & 0x7F, (tsz >> 14) & 0x7F, (tsz >> 7) & 0x7F, tsz & 0x7F])
	id3_hdr.append_array(frame)
	var id3f: FileAccess = FileAccess.open("user://_tmp_id3_test.mp3", FileAccess.WRITE)
	id3f.store_buffer(id3_hdr)
	id3f.close()
	var id3_lines: Array = LyricsLoader.extract_mp3_embedded_lyrics(tmp_id3_path, 30.0)
	DirAccess.remove_absolute(tmp_id3_path)
	_assert(id3_lines.size() == 2 and str((id3_lines[1] as Dictionary)["text"]) == "Dòng nhạc thứ hai", "ID3v2 USLT extraction failed, got size=%d" % id3_lines.size())

	# Verify ArenaRenderer spawns and clears floating background lyrics
	var a_lyr: ArenaRenderer = main_node.get("arena") as ArenaRenderer
	a_lyr.set_lyrics(demo_lyr)
	a_lyr.show_lyrics = true
	a_lyr.lyrics_active = true
	a_lyr.song_time = 19.0
	a_lyr._process(0.05)
	_assert((a_lyr.get("_floating_lyrics") as Array).size() >= 1, "ArenaRenderer should spawn floating lyric when lyrics_active=true")
	a_lyr.clear_effects()
	_assert((a_lyr.get("_floating_lyrics") as Array).is_empty(), "clear_effects() should clear floating lyrics")
	main_node.call("set_show_lyrics", false)
	_assert(not a_lyr.show_lyrics, "set_show_lyrics(false) should disable arena.show_lyrics")
	main_node.call("set_show_lyrics", true)
	print("  floating background lyrics verified: LRC, Vietnamese UTF-8, ID3v2 USLT, demo & toggle")

	# Verify boot splash disabled, safe user_data_dir & desktop shortcut headless guard
	_assert(not bool(ProjectSettings.get_setting("application/boot_splash/show_image", true)), "Godot boot splash image should be disabled")
	_assert(not OS.get_user_data_dir().contains("*"), "user:// data dir must never contain illegal '*' character")
	_assert(OS.get_user_data_dir().ends_with("Neon Pulse 4x4"), "custom user dir should preserve existing saved data folder, got: " + OS.get_user_data_dir())
	_assert(main_node.has_method("create_desktop_shortcut"), "GameController should expose create_desktop_shortcut()")
	_assert(not bool(main_node.call("create_desktop_shortcut")), "create_desktop_shortcut() must safely no-op in headless mode")
	print("  boot splash disabled, safe user_data_dir & desktop shortcut headless guard verified")

	main_node.call("set_game_mode", "shooter")
	main_node.call("reset_keybinds")
	main_node.queue_free()
	await process_frame

	if _failures.is_empty():
		print("SMOKE TEST PASS (all assertions succeeded)")
		quit(0)
	else:
		print("SMOKE TEST FAIL (%d failures)" % _failures.size())
		quit(1)
