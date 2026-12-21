class_name BeatmapData
extends RefCounted

const DIRS: Array[String] = ["UP", "RIGHT", "DOWN", "LEFT"]
const BAND_NAMES: Array[String] = ["bass", "mid", "high-mid", "treble"]

const DIFFICULTY_CONFIG: Dictionary = {
	"easy": {
		"approach_time": 2.8,
		"min_gap": 0.48,
		"dir_cooldown_beats": 2.0,
		"dir_cooldown_min_sec": 1.0,
		"phrase_min": 8,
		"phrase_max": 14,
		"allow_chords": false,
		"chord_prob": 0.0,
		"subdiv_prob": 0.0,
	},
	"normal": {
		"approach_time": 2.15,
		"min_gap": 0.24,
		"dir_cooldown_beats": 1.25,
		"dir_cooldown_min_sec": 0.60,
		"phrase_min": 6,
		"phrase_max": 12,
		"allow_chords": true,
		"chord_prob": 0.08,
		"subdiv_prob": 0.22,
	},
	"hard": {
		"approach_time": 1.55,
		"min_gap": 0.13,
		"dir_cooldown_beats": 0.75,
		"dir_cooldown_min_sec": 0.35,
		"phrase_min": 5,
		"phrase_max": 9,
		"allow_chords": true,
		"chord_prob": 0.18,
		"subdiv_prob": 0.50,
	},
}


static func get_config(difficulty: String) -> Dictionary:
	var key: String = difficulty.to_lower()
	if DIFFICULTY_CONFIG.has(key):
		return DIFFICULTY_CONFIG[key] as Dictionary
	return DIFFICULTY_CONFIG["normal"] as Dictionary


static func get_dir_cooldown_sec(difficulty: String, bpm: float) -> float:
	var cfg: Dictionary = get_config(difficulty)
	var beats: float = float(cfg.get("dir_cooldown_beats", 1.0))
	var min_sec: float = float(cfg.get("dir_cooldown_min_sec", 0.45))
	var beat_sec: float = 60.0 / maxf(bpm, 40.0)
	return maxf(beats * beat_sec, min_sec)


static func get_telegraph_lead_sec(bpm: float) -> float:
	var beat_sec: float = 60.0 / maxf(bpm, 40.0)
	return clampf(2.4 * beat_sec, 0.85, 1.50)


static func load_from_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "File not found: " + path, "data": {}}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "error": "Cannot open file: " + path, "data": {}}
	var text: String = f.get_as_text()
	f.close()

	var parser: JSON = JSON.new()
	var parse_err: Error = parser.parse(text)
	if parse_err != OK:
		return {
			"ok": false,
			"error": "JSON parse error line %d: %s" % [parser.get_error_line(), parser.get_error_message()],
			"data": {},
		}
	if not (parser.data is Dictionary):
		return {"ok": false, "error": "Root JSON value must be an object.", "data": {}}

	var raw: Dictionary = parser.data as Dictionary
	var normalized: Dictionary = _normalize_chart(raw)
	var errors: Array[String] = validate_chart(normalized)
	if not errors.is_empty():
		return {"ok": false, "error": errors[0], "data": normalized}
	return {"ok": true, "error": "", "data": normalized}


static func save_to_json(path: String, chart: Dictionary) -> Error:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(chart, "  "))
	f.close()
	return OK


static func _normalize_chart(raw: Dictionary) -> Dictionary:
	var meta_raw: Dictionary = raw.get("meta", {}) as Dictionary if raw.get("meta") is Dictionary else {}
	var diff: String = str(meta_raw.get("difficulty", "normal")).to_lower()
	var cfg: Dictionary = get_config(diff)
	var meta: Dictionary = {
		"title": str(meta_raw.get("title", "Untitled Track")),
		"audioFile": str(meta_raw.get("audioFile", "")),
		"difficulty": diff,
		"bpm": float(meta_raw.get("bpm", 128.0)),
		"duration": float(meta_raw.get("duration", 0.0)),
		"offsetSec": float(meta_raw.get("offsetSec", 0.0)),
		"approachTime": float(meta_raw.get("approachTime", float(cfg.get("approach_time", 1.7)))),
	}

	var sections: Array = []
	var sections_raw: Variant = raw.get("sections", [])
	if sections_raw is Array:
		for item in (sections_raw as Array):
			if item is Dictionary:
				var sd: Dictionary = item as Dictionary
				sections.append({
					"start": float(sd.get("start", 0.0)),
					"end": float(sd.get("end", 0.0)),
					"label": str(sd.get("label", "verse")),
					"energy": float(sd.get("energy", 0.5)),
				})

	var notes: Array = []
	var notes_raw: Variant = raw.get("notes", [])
	if notes_raw is Array:
		for item in (notes_raw as Array):
			if item is Dictionary:
				var nd: Dictionary = item as Dictionary
				var lane_i: int = int(nd.get("lane", 1))
				var n_type: String = str(nd.get("type", "tap")).to_lower()
				if n_type != "tap" and n_type != "double" and n_type != "hold":
					n_type = "tap"
				var dur_f: float = float(nd.get("duration", 0.0)) if n_type == "hold" else 0.0
				var entry: Dictionary = {
					"id": int(nd.get("id", notes.size() + 1)),
					"time": float(nd.get("time", 0.0)),
					"dir": str(nd.get("dir", "UP")).to_upper(),
					"lane": lane_i,
					"band": str(nd.get("band", BAND_NAMES[clampi(lane_i - 1, 0, 3)])),
					"type": n_type,
					"duration": dur_f,
				}
				if nd.has("pairId") and int(nd.get("pairId", 0)) > 0:
					entry["pairId"] = int(nd.get("pairId", 0))
				notes.append(entry)

	notes.sort_custom(_sort_notes_asc)
	var next_pair_id: int = 1
	for i in range(notes.size()):
		var n_dict: Dictionary = notes[i] as Dictionary
		n_dict["id"] = i + 1
		if int(n_dict.get("pairId", 0)) >= next_pair_id:
			next_pair_id = int(n_dict.get("pairId", 0)) + 1

	# Auto-pair simultaneous same-direction non-hold notes as "double" for backwards compatibility
	var idx: int = 0
	while idx < notes.size() - 1:
		var a: Dictionary = notes[idx] as Dictionary
		var b: Dictionary = notes[idx + 1] as Dictionary
		if (
			str(a["type"]) != "hold"
			and str(b["type"]) != "hold"
			and str(a["dir"]) == str(b["dir"])
			and absf(float(b["time"]) - float(a["time"])) < 0.05
			and int(a["lane"]) != int(b["lane"])
		):
			var pid: int = int(a.get("pairId", b.get("pairId", 0)))
			if pid <= 0:
				pid = next_pair_id
				next_pair_id += 1
			a["type"] = "double"
			b["type"] = "double"
			a["pairId"] = pid
			b["pairId"] = pid
			a["duration"] = 0.0
			b["duration"] = 0.0
			idx += 2
		else:
			idx += 1

	var telegraphs: Array = []
	var tele_raw: Variant = raw.get("telegraphs", [])
	if tele_raw is Array:
		for item in (tele_raw as Array):
			if item is Dictionary:
				var td: Dictionary = item as Dictionary
				telegraphs.append({
					"time": float(td.get("time", 0.0)),
					"toDir": str(td.get("toDir", "UP")).to_upper(),
					"duration": float(td.get("duration", 0.7)),
				})
	telegraphs.sort_custom(_sort_telegraphs_asc)

	return {
		"version": int(raw.get("version", 1)),
		"meta": meta,
		"sections": sections,
		"telegraphs": telegraphs,
		"notes": notes,
	}


static func _sort_notes_asc(a: Variant, b: Variant) -> bool:
	var da: Dictionary = a as Dictionary
	var db: Dictionary = b as Dictionary
	var ta: float = float(da.get("time", 0.0))
	var tb: float = float(db.get("time", 0.0))
	if absf(ta - tb) > 0.0001:
		return ta < tb
	return int(da.get("lane", 1)) < int(db.get("lane", 1))


static func _sort_telegraphs_asc(a: Variant, b: Variant) -> bool:
	var da: Dictionary = a as Dictionary
	var db: Dictionary = b as Dictionary
	return float(da.get("time", 0.0)) < float(db.get("time", 0.0))


static func generate_demo_chart(difficulty: String = "normal") -> Dictionary:
	var diff: String = difficulty.to_lower()
	if not DIFFICULTY_CONFIG.has(diff):
		diff = "normal"
	var cfg: Dictionary = get_config(diff)
	var bpm: float = 128.0
	var beat_sec: float = 60.0 / bpm # 0.46875s
	var duration: float = 45.0 # 24 bars = 96 beats
	var approach_time: float = float(cfg.get("approach_time", 1.7))

	var sections: Array = [
		{"start": 0.0, "end": 7.5, "label": "intro", "energy": 0.30},
		{"start": 7.5, "end": 15.0, "label": "verse", "energy": 0.55},
		{"start": 15.0, "end": 18.75, "label": "buildup", "energy": 0.72},
		{"start": 18.75, "end": 26.25, "label": "drop", "energy": 0.96},
		{"start": 26.25, "end": 30.0, "label": "breakdown", "energy": 0.45},
		{"start": 30.0, "end": 37.5, "label": "drop", "energy": 1.00},
		{"start": 37.5, "end": 45.0, "label": "outro", "energy": 0.35},
	]

	# Hand-shaped phrase schedule aligned to bars (1 bar = 4 beats = 1.875s)
	# Each tuple: [start_beat, end_beat_exclusive, dir, energy_mode]
	# Gaps at direction switches enforce cooldown on Easy/Normal/Hard cleanly.
	# Phrase boundaries locked 1:1 to real Neon Drive audio sections:
	# intro 0..15, verse 16..31, buildup 32..39, DROP 1 = beat 40 (18.75s),
	# BREAKDOWN = beat 56 (26.25s), DROP 2 = beat 64 (30.0s), outro = beat 80 (37.5s).
	# Brief breath at end of each phrase enforces direction-switch cooldown + telegraph cleanly.
	var phrases: Array = [
		[6, 15, "UP", "intro"],
		[18, 29, "RIGHT", "verse"],
		[32, 37, "RIGHT", "buildup"],
		[40, 53, "DOWN", "drop"],
		[56, 61, "DOWN", "breakdown"],
		[64, 77, "LEFT", "drop"],
		[80, 92, "UP", "outro"],
	] if diff == "easy" else [
		[6, 14, "UP", "intro"],
		[16, 30, "RIGHT", "verse"],
		[32, 38, "DOWN", "buildup"],
		[40, 54, "UP", "drop"],
		[56, 62, "DOWN", "breakdown"],
		[64, 78, "LEFT", "drop"],
		[80, 92, "RIGHT", "outro"],
	]

	var lead_sec: float = get_telegraph_lead_sec(bpm)
	var min_gap: float = float(cfg.get("min_gap", 0.18))
	var allow_chords: bool = bool(cfg.get("allow_chords", false))

	var notes: Array = []
	var telegraphs: Array = []
	var prev_dir: String = ""
	var last_end_time: float = -10.0
	var next_pair_id: int = 1

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 20261221 + diff.hash()

	for p_item in phrases:
		var p_arr: Array = p_item as Array
		var start_beat: int = int(p_arr[0])
		var end_beat: int = int(p_arr[1])
		var dir_name: String = str(p_arr[2])
		var mode: String = str(p_arr[3])

		var first_added_in_phrase: bool = false
		var phrase_start_time: float = float(start_beat) * beat_sec
		if prev_dir != "" and prev_dir != dir_name:
			var t_tele: float = maxf(0.0, phrase_start_time - lead_sec)
			telegraphs.append({
				"time": snappedf(t_tele, 0.001),
				"toDir": dir_name,
				"duration": snappedf(lead_sec, 0.001),
			})

		var skip_until_beat: int = -1
		for b in range(start_beat, end_beat):
			if b < skip_until_beat:
				continue
			var t_beat: float = float(b) * beat_sec
			if t_beat < approach_time or t_beat > duration - 0.55:
				continue

			var local_b: int = b - start_beat
			var b_mod: int = b % 8
			var lanes_on_beat: Array[int] = []
			var hold_dur: float = 0.0

			# Map lanes deterministically to Neon Drive's audible lead melody & drums:
			# 1 = Kick/Bass/Low, 2 = Snare/Low-Mid, 3 = Mid-High Lead, 4 = High Peak/Drop Crash
			if mode == "intro" or mode == "outro":
				if diff == "easy" and (b_mod % 2 == 1) and b_mod != 2:
					continue
				var intro_lanes: Array[int] = [1, 2, 3, 3, 2, 2, 1, 1]
				lanes_on_beat.append(intro_lanes[b_mod])
				# Sustained pad shimmer plays on b_mod == 2
				if b_mod == 2 and (b + 2) <= end_beat and t_beat + beat_sec * 1.25 <= duration - 0.55:
					hold_dur = snappedf(beat_sec * 1.25, 0.001)
					skip_until_beat = b + 2
			elif mode == "verse":
				if diff == "easy" and (b_mod % 2 == 1) and b_mod != 4:
					continue
				var verse_lanes: Array[int] = [1, 2, 3, 2, 4, 4, 3, 2]
				lanes_on_beat.append(verse_lanes[b_mod])
				# Sustained pad shimmer plays on b_mod == 4
				if b_mod == 4 and (b + 2) <= end_beat and t_beat + beat_sec * 1.20 <= duration - 0.55:
					hold_dur = snappedf(beat_sec * 1.20, 0.001)
					skip_until_beat = b + 2
			elif mode == "breakdown":
				if diff == "easy" and (b_mod % 2 == 1) and b_mod != 0 and b_mod != 4:
					continue
				var break_lanes: Array[int] = [3, 3, 4, 3, 2, 2, 1, 1]
				lanes_on_beat.append(break_lanes[b_mod])
				# Sustained pad shimmer plays on b_mod == 0 and b_mod == 4
				if (b_mod == 0 or b_mod == 4) and (b + 2) <= end_beat and t_beat + beat_sec * 1.25 <= duration - 0.55:
					hold_dur = snappedf(beat_sec * 1.25, 0.001)
					skip_until_beat = b + 2
			elif mode == "buildup":
				if diff == "easy" and (b_mod % 2 == 1):
					continue
				var buildup_lanes: Array[int] = [1, 2, 3, 2, 4, 4, 3, 4]
				lanes_on_beat.append(buildup_lanes[b_mod])
			else: # drop (b_mod == 0 is the exact Drop crash/stab!)
				if diff == "easy" and (b_mod % 2 == 1):
					continue
				var drop_lanes: Array[int] = [4, 3, 2, 1, 2, 3, 4, 4]
				var primary_lane: int = drop_lanes[b_mod]
				lanes_on_beat.append(primary_lane)
				# Double notes ONLY on Drop downbeat crash (b_mod == 0) and chord accent (b_mod == 4)
				if allow_chords and (b_mod == 0 or (diff == "hard" and b_mod == 4)):
					var second_lane: int = 1 if primary_lane == 4 else ((primary_lane + 1) % 4) + 1
					lanes_on_beat.append(second_lane)

			if not lanes_on_beat.is_empty():
				if last_end_time > -1.0 and (t_beat - last_end_time) < min_gap:
					continue
				if not first_added_in_phrase and prev_dir != "" and prev_dir != dir_name:
					var t_actual_tele: float = maxf(0.0, t_beat - lead_sec)
					var last_t_idx: int = telegraphs.size() - 1
					if last_t_idx >= 0:
						var td: Dictionary = telegraphs[last_t_idx] as Dictionary
						td["time"] = snappedf(t_actual_tele, 0.001)
				first_added_in_phrase = true

				if lanes_on_beat.size() == 2:
					var pid: int = next_pair_id
					next_pair_id += 1
					for lane_val in lanes_on_beat:
						notes.append({
							"id": notes.size() + 1,
							"time": snappedf(t_beat, 0.001),
							"dir": dir_name,
							"lane": lane_val,
							"band": BAND_NAMES[lane_val - 1],
							"type": "double",
							"duration": 0.0,
							"pairId": pid,
						})
					last_end_time = t_beat
				elif hold_dur >= 0.25:
					var h_lane: int = lanes_on_beat[0]
					notes.append({
						"id": notes.size() + 1,
						"time": snappedf(t_beat, 0.001),
						"dir": dir_name,
						"lane": h_lane,
						"band": BAND_NAMES[h_lane - 1],
						"type": "hold",
						"duration": hold_dur,
					})
					last_end_time = t_beat + hold_dur
				else:
					var t_lane: int = lanes_on_beat[0]
					notes.append({
						"id": notes.size() + 1,
						"time": snappedf(t_beat, 0.001),
						"dir": dir_name,
						"lane": t_lane,
						"band": BAND_NAMES[t_lane - 1],
						"type": "tap",
						"duration": 0.0,
					})
					last_end_time = t_beat

			# Add musical eighth-note syncopations on Normal/Hard (skip when inside a hold)
			if hold_dur <= 0.0 and (mode == "drop" or mode == "buildup"):
				var t_half: float = t_beat + beat_sec * 0.5
				var add_half: bool = false
				if diff == "hard" and (local_b % 2 == 0 or mode == "drop"):
					add_half = true
				elif diff == "normal" and mode == "drop" and (local_b % 2 == 1):
					add_half = true
				if add_half and t_half >= approach_time and t_half <= duration - 0.55:
					if (t_half - last_end_time) >= min_gap:
						var off_lane: int = 1 + ((local_b * 3 + 1) % 4)
						if b + 1 < end_beat:
							notes.append({
								"id": notes.size() + 1,
								"time": snappedf(t_half, 0.001),
								"dir": dir_name,
								"lane": off_lane,
								"band": BAND_NAMES[off_lane - 1],
								"type": "tap",
								"duration": 0.0,
							})
							last_end_time = t_half

		if first_added_in_phrase:
			prev_dir = dir_name
		elif prev_dir != "" and prev_dir != dir_name and not telegraphs.is_empty():
			var last_td: Dictionary = telegraphs[telegraphs.size() - 1] as Dictionary
			if str(last_td.get("toDir", "")) == dir_name:
				telegraphs.pop_back()

	notes.sort_custom(_sort_notes_asc)
	for i in range(notes.size()):
		var nd: Dictionary = notes[i] as Dictionary
		nd["id"] = i + 1

	return {
		"version": 1,
		"meta": {
			"title": "Neon Drive (Demo)",
			"audioFile": "procedural://neon_drive_128bpm",
			"difficulty": diff,
			"bpm": bpm,
			"duration": duration,
			"offsetSec": 0.0,
			"approachTime": approach_time,
		},
		"sections": sections,
		"telegraphs": telegraphs,
		"notes": notes,
	}


static func generate_procedural_chart(
	title: String,
	audio_file: String,
	bpm: float,
	duration: float,
	difficulty: String = "normal",
	seed_val: int = 1337
) -> Dictionary:
	var diff: String = difficulty.to_lower()
	if not DIFFICULTY_CONFIG.has(diff):
		diff = "normal"
	var cfg: Dictionary = get_config(diff)
	var safe_bpm: float = clampf(bpm, 60.0, 220.0)
	var beat_sec: float = 60.0 / safe_bpm
	var approach_time: float = float(cfg.get("approach_time", 1.7))
	var min_gap: float = float(cfg.get("min_gap", 0.18))
	var cooldown_sec: float = get_dir_cooldown_sec(diff, safe_bpm)
	var lead_sec: float = get_telegraph_lead_sec(safe_bpm)
	var phrase_min: int = int(cfg.get("phrase_min", 4))
	var phrase_max: int = int(cfg.get("phrase_max", 10))
	var allow_chords: bool = bool(cfg.get("allow_chords", false))
	var chord_prob: float = float(cfg.get("chord_prob", 0.0))
	var subdiv_prob: float = float(cfg.get("subdiv_prob", 0.3))

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val + title.hash() + diff.hash()

	var end_limit: float = maxf(approach_time + 1.0, duration - 0.55)
	var sections: Array = _build_generic_sections(duration)

	var notes: Array = []
	var telegraphs: Array = []
	var dir_idx: int = 0
	var current_dir: String = DIRS[dir_idx]
	var prev_dir: String = ""
	var phrase_count: int = 0
	var phrase_target: int = rng.randi_range(phrase_min, phrase_max)
	var t: float = ceilf(approach_time / beat_sec) * beat_sec
	var last_end_time: float = -10.0
	var next_pair_id: int = 1

	while t <= end_limit:
		var sec_energy: float = _section_energy_at(sections, t)

		if phrase_count >= phrase_target:
			# Advance to a new direction with cooldown gap and telegraph
			prev_dir = current_dir
			dir_idx = (dir_idx + rng.randi_range(1, 3)) % 4
			current_dir = DIRS[dir_idx]
			var next_t: float = maxf(t, last_end_time + cooldown_sec)
			var beat_index: float = ceilf(next_t / beat_sec)
			t = beat_index * beat_sec
			if t > end_limit:
				break
			var tele_time: float = maxf(0.0, t - lead_sec)
			telegraphs.append({
				"time": snappedf(tele_time, 0.001),
				"toDir": current_dir,
				"duration": snappedf(lead_sec, 0.001),
			})
			phrase_count = 0
			phrase_target = rng.randi_range(phrase_min, phrase_max)

		var skip_beat: bool = (diff == "easy" and phrase_count > 0 and rng.randf() < (0.45 if sec_energy < 0.75 else 0.25))
		if not skip_beat and (last_end_time < 0.0 or (t - last_end_time) >= min_gap):
			var lane_a: int = rng.randi_range(1, 4)
			var make_double: bool = (
				allow_chords
				and (sec_energy >= 0.78 and rng.randf() < maxf(0.10, chord_prob))
				and (phrase_count + 1 < phrase_target)
			)
			var make_hold: bool = (
				not make_double
				and phrase_count >= 1
				and phrase_count + 1 < phrase_target
				and t + beat_sec * 1.25 <= end_limit
				and rng.randf() < (0.20 if sec_energy < 0.7 else 0.12)
			)

			if make_double:
				var lane_b: int = ((lane_a + rng.randi_range(0, 2)) % 4) + 1
				var pid: int = next_pair_id
				next_pair_id += 1
				notes.append({
					"id": notes.size() + 1,
					"time": snappedf(t, 0.001),
					"dir": current_dir,
					"lane": lane_a,
					"band": BAND_NAMES[lane_a - 1],
					"type": "double",
					"duration": 0.0,
					"pairId": pid,
				})
				notes.append({
					"id": notes.size() + 1,
					"time": snappedf(t, 0.001),
					"dir": current_dir,
					"lane": lane_b,
					"band": BAND_NAMES[lane_b - 1],
					"type": "double",
					"duration": 0.0,
					"pairId": pid,
				})
				phrase_count += 2
				last_end_time = t
			elif make_hold:
				var h_dur: float = snappedf(beat_sec * 1.25, 0.001)
				notes.append({
					"id": notes.size() + 1,
					"time": snappedf(t, 0.001),
					"dir": current_dir,
					"lane": lane_a,
					"band": BAND_NAMES[lane_a - 1],
					"type": "hold",
					"duration": h_dur,
				})
				phrase_count += 1
				last_end_time = t + h_dur
				t = ceilf((last_end_time + min_gap) / beat_sec) * beat_sec
				continue
			else:
				notes.append({
					"id": notes.size() + 1,
					"time": snappedf(t, 0.001),
					"dir": current_dir,
					"lane": lane_a,
					"band": BAND_NAMES[lane_a - 1],
					"type": "tap",
					"duration": 0.0,
				})
				phrase_count += 1
				last_end_time = t

				# Optional half-beat note inside the same phrase
				var t_half: float = t + beat_sec * 0.5
				if (
					phrase_count < phrase_target
					and t_half <= end_limit
					and (t_half - last_end_time) >= min_gap
					and sec_energy >= 0.55
					and rng.randf() < subdiv_prob * sec_energy
				):
					var lane_h: int = rng.randi_range(1, 4)
					notes.append({
						"id": notes.size() + 1,
						"time": snappedf(t_half, 0.001),
						"dir": current_dir,
						"lane": lane_h,
						"band": BAND_NAMES[lane_h - 1],
						"type": "tap",
						"duration": 0.0,
					})
					phrase_count += 1
					last_end_time = t_half

		t += beat_sec

	notes.sort_custom(_sort_notes_asc)
	for i in range(notes.size()):
		var nd: Dictionary = notes[i] as Dictionary
		nd["id"] = i + 1

	return {
		"version": 1,
		"meta": {
			"title": title,
			"audioFile": audio_file,
			"difficulty": diff,
			"bpm": safe_bpm,
			"duration": duration,
			"offsetSec": 0.0,
			"approachTime": approach_time,
		},
		"sections": sections,
		"telegraphs": telegraphs,
		"notes": notes,
	}


static func _build_generic_sections(duration: float) -> Array:
	var d: float = maxf(duration, 10.0)
	return [
		{"start": 0.0, "end": snappedf(d * 0.14, 0.01), "label": "intro", "energy": 0.35},
		{"start": snappedf(d * 0.14, 0.01), "end": snappedf(d * 0.34, 0.01), "label": "verse", "energy": 0.62},
		{"start": snappedf(d * 0.34, 0.01), "end": snappedf(d * 0.45, 0.01), "label": "buildup", "energy": 0.78},
		{"start": snappedf(d * 0.45, 0.01), "end": snappedf(d * 0.68, 0.01), "label": "drop", "energy": 0.96},
		{"start": snappedf(d * 0.68, 0.01), "end": snappedf(d * 0.78, 0.01), "label": "breakdown", "energy": 0.48},
		{"start": snappedf(d * 0.78, 0.01), "end": snappedf(d * 0.92, 0.01), "label": "drop", "energy": 1.00},
		{"start": snappedf(d * 0.92, 0.01), "end": snappedf(d, 0.01), "label": "outro", "energy": 0.32},
	]


static func generate_audio_synced_chart(title: String, audio_file: String, analysis: Dictionary, difficulty: String = "normal") -> Dictionary:
	var diff: String = difficulty.to_lower()
	if not DIFFICULTY_CONFIG.has(diff):
		diff = "normal"
	var bpm: float = maxf(60.0, float(analysis.get("bpm", 128.0)))
	var duration: float = maxf(8.0, float(analysis.get("duration", 45.0)))
	var raw_onsets: Array = analysis.get("onsets", []) as Array
	if raw_onsets.is_empty():
		return generate_procedural_chart(title, audio_file, bpm, duration, diff)

	var cfg: Dictionary = get_config(diff)
	var approach_time: float = float(cfg.get("approach_time", 2.15))
	var min_gap: float = float(cfg.get("min_gap", 0.24))
	var cooldown_sec: float = get_dir_cooldown_sec(diff, bpm)
	var lead_sec: float = get_telegraph_lead_sec(bpm)
	var phrase_min: int = int(cfg.get("phrase_min", 6))
	var phrase_max: int = int(cfg.get("phrase_max", 12))
	var allow_chords: bool = bool(cfg.get("allow_chords", false))
	var end_limit: float = duration - 0.55

	var sections: Array = (analysis.get("sections", []) as Array).duplicate(true)
	if sections.is_empty():
		sections = _build_generic_sections(duration)

	var strength_floor: float = 0.62 if diff == "easy" else (0.34 if diff == "normal" else 0.14)
	var eff_min_gap: float = maxf(min_gap, 0.52 if diff == "easy" else (0.28 if diff == "normal" else 0.15))

	var candidates: Array = []
	for item in raw_onsets:
		var od: Dictionary = item as Dictionary
		var t: float = float(od.get("time", -1.0))
		if t < approach_time or t > end_limit:
			continue
		var st: float = float(od.get("strength", 0.0))
		var on_b: bool = bool(od.get("on_beat", false))
		var req: float = strength_floor * (0.78 if on_b else 1.08)
		if st >= req:
			candidates.append(od)

	if candidates.size() < 12:
		candidates.clear()
		for item in raw_onsets:
			var od: Dictionary = item as Dictionary
			var t: float = float(od.get("time", -1.0))
			if t >= approach_time and t <= end_limit:
				candidates.append(od)

	if candidates.is_empty():
		return generate_procedural_chart(title, audio_file, bpm, duration, diff)

	var notes: Array = []
	var telegraphs: Array = []
	var dir_idx: int = 0
	var current_dir: String = DIRS[dir_idx]
	var phrase_count: int = 0
	var phrase_target: int = phrase_min
	var last_end_time: float = -10.0
	var last_lane: int = 0
	var same_lane_streak: int = 0
	var next_pair_id: int = 1
	var last_section_lbl: String = ""

	var i: int = 0
	while i < candidates.size():
		var od: Dictionary = candidates[i] as Dictionary
		var t: float = snappedf(float(od.get("time", 0.0)), 0.001)
		if last_end_time >= 0.0 and (t - last_end_time) < eff_min_gap:
			i += 1
			continue

		var sec_energy: float = _section_energy_at(sections, t)
		var sec_lbl: String = _section_label_at(sections, t)
		var want_switch: bool = (
			not notes.is_empty()
			and (phrase_count >= phrase_target or (phrase_count >= maxi(4, phrase_min - 2) and sec_lbl != last_section_lbl and sec_lbl != ""))
		)
		if want_switch:
			if (t - last_end_time) >= cooldown_sec + 0.01:
				dir_idx = (dir_idx + 1) % 4
				current_dir = DIRS[dir_idx]
				var t_tele: float = maxf(0.0, t - lead_sec)
				telegraphs.append({
					"time": snappedf(t_tele, 0.001),
					"toDir": current_dir,
					"duration": snappedf(lead_sec, 0.001),
				})
				phrase_count = 0
				phrase_target = phrase_max if diff == "easy" else phrase_min + ((notes.size() + i) % maxi(1, phrase_max - phrase_min + 1))
			else:
				i += 1
				continue

		last_section_lbl = sec_lbl
		var lane_a: int = clampi(int(od.get("primary_lane", 1)), 1, 4)
		var lane_b: int = clampi(int(od.get("secondary_lane", (lane_a % 4) + 1)), 1, 4)
		if lane_b == lane_a:
			lane_b = (lane_a % 4) + 1
		if lane_a == last_lane:
			same_lane_streak += 1
			if same_lane_streak >= 3:
				lane_a = lane_b
				same_lane_streak = 0
		else:
			same_lane_streak = 0
		last_lane = lane_a

		var strength: float = float(od.get("strength", 0.5))
		var on_beat: bool = bool(od.get("on_beat", false))
		var sus_sec: float = float(od.get("sustain_sec", 0.0))

		var next_t: float = end_limit + 10.0
		if i + 1 < candidates.size():
			next_t = float((candidates[i + 1] as Dictionary).get("time", end_limit + 10.0))

		var make_double: bool = (
			allow_chords
			and on_beat
			and sec_energy >= 0.72
			and strength >= (0.88 if diff == "normal" else 0.74)
			and phrase_count >= 1
		)
		var desired_hold: float = clampf(sus_sec, 0.48, 1.35)
		var make_hold: bool = (
			not make_double
			and sus_sec >= 0.48
			and (t + desired_hold) <= end_limit
			and (next_t - (t + desired_hold)) >= (min_gap + 0.04)
		)

		if make_double:
			var pid: int = next_pair_id
			next_pair_id += 1
			notes.append({
				"id": notes.size() + 1,
				"time": t,
				"dir": current_dir,
				"lane": lane_a,
				"band": BAND_NAMES[lane_a - 1],
				"type": "double",
				"duration": 0.0,
				"pairId": pid,
			})
			notes.append({
				"id": notes.size() + 1,
				"time": t,
				"dir": current_dir,
				"lane": lane_b,
				"band": BAND_NAMES[lane_b - 1],
				"type": "double",
				"duration": 0.0,
				"pairId": pid,
			})
			phrase_count += 2
			last_end_time = t
		elif make_hold:
			notes.append({
				"id": notes.size() + 1,
				"time": t,
				"dir": current_dir,
				"lane": lane_a,
				"band": BAND_NAMES[lane_a - 1],
				"type": "hold",
				"duration": snappedf(desired_hold, 0.001),
			})
			phrase_count += 1
			last_end_time = t + desired_hold
		else:
			notes.append({
				"id": notes.size() + 1,
				"time": t,
				"dir": current_dir,
				"lane": lane_a,
				"band": BAND_NAMES[lane_a - 1],
				"type": "tap",
				"duration": 0.0,
			})
			phrase_count += 1
			last_end_time = t

		i += 1

	if notes.is_empty():
		return generate_procedural_chart(title, audio_file, bpm, duration, diff)

	notes.sort_custom(_sort_notes_asc)
	for ni in range(notes.size()):
		(notes[ni] as Dictionary)["id"] = ni + 1

	var result: Dictionary = {
		"version": 1,
		"meta": {
			"title": title,
			"audioFile": audio_file,
			"difficulty": diff,
			"bpm": bpm,
			"duration": duration,
			"offsetSec": 0.0,
			"approachTime": approach_time,
		},
		"sections": sections,
		"telegraphs": telegraphs,
		"notes": notes,
	}
	if not validate_chart(result).is_empty():
		return generate_procedural_chart(title, audio_file, bpm, duration, diff)
	return result


static func _section_label_at(sections: Array, time_sec: float) -> String:
	for s_item in sections:
		var sd: Dictionary = s_item as Dictionary
		if time_sec >= float(sd.get("start", 0.0)) and time_sec < float(sd.get("end", 0.0)):
			return str(sd.get("label", ""))
	return ""


static func _section_energy_at(sections: Array, time_sec: float) -> float:
	for s_item in sections:
		var sd: Dictionary = s_item as Dictionary
		if time_sec >= float(sd.get("start", 0.0)) and time_sec < float(sd.get("end", 0.0)):
			return float(sd.get("energy", 0.5))
	return 0.5


static func validate_chart(chart: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var meta_v: Variant = chart.get("meta", {})
	if not (meta_v is Dictionary):
		errors.append("meta must be a Dictionary.")
		return errors
	var meta: Dictionary = meta_v as Dictionary
	var bpm: float = float(meta.get("bpm", 0.0))
	var duration: float = float(meta.get("duration", 0.0))
	var approach_time: float = float(meta.get("approachTime", 0.0))
	var difficulty: String = str(meta.get("difficulty", "normal")).to_lower()
	var cfg: Dictionary = get_config(difficulty)
	var min_gap: float = float(cfg.get("min_gap", 0.18))
	var cooldown_sec: float = get_dir_cooldown_sec(difficulty, bpm)

	if bpm <= 0.0:
		errors.append("meta.bpm must be > 0.")
	if duration <= approach_time:
		errors.append("meta.duration must be > meta.approachTime.")

	var notes_v: Variant = chart.get("notes", [])
	var tele_v: Variant = chart.get("telegraphs", [])
	if not (notes_v is Array):
		errors.append("notes must be an Array.")
		return errors
	var notes: Array = notes_v as Array
	var telegraphs: Array = tele_v as Array if tele_v is Array else []

	if notes.is_empty():
		errors.append("notes array is empty.")
		return errors

	var pair_counts: Dictionary = {}
	for i in range(notes.size()):
		var n: Dictionary = notes[i] as Dictionary
		var t: float = float(n.get("time", -1.0))
		var d: String = str(n.get("dir", ""))
		var lane: int = int(n.get("lane", 0))
		var n_type: String = str(n.get("type", "tap")).to_lower()
		var n_dur: float = float(n.get("duration", 0.0))
		if not DIRS.has(d):
			errors.append("Note %d has invalid dir '%s'." % [i, d])
		if lane < 1 or lane > 4:
			errors.append("Note %d has invalid lane %d." % [i, lane])
		if n_type != "tap" and n_type != "double" and n_type != "hold":
			errors.append("Note %d has invalid type '%s'." % [i, n_type])
		if t < approach_time - 0.001 or t > duration - 0.5 + 0.001:
			errors.append("Note %d time %.3f outside lead-in/end bounds [%.3f, %.3f]." % [i, t, approach_time, duration - 0.5])
		if n_type == "hold":
			if n_dur < 0.25:
				errors.append("Hold note %d duration %.3f < 0.25s." % [i, n_dur])
			if t + n_dur > duration - 0.5 + 0.001:
				errors.append("Hold note %d tail %.3f exceeds song end bound %.3f." % [i, t + n_dur, duration - 0.5])
		if n_type == "double":
			var pid: int = int(n.get("pairId", 0))
			if pid <= 0:
				errors.append("Double note %d missing positive pairId." % i)
			else:
				pair_counts[pid] = int(pair_counts.get(pid, 0)) + 1

		if i > 0:
			var prev: Dictionary = notes[i - 1] as Dictionary
			var pt: float = float(prev.get("time", 0.0))
			var p_dur: float = float(prev.get("duration", 0.0)) if str(prev.get("type", "tap")) == "hold" else 0.0
			var prev_end: float = pt + p_dur
			var pd: String = str(prev.get("dir", ""))
			var plane: int = int(prev.get("lane", 0))
			var dt: float = t - pt
			var dt_after_end: float = t - prev_end
			if dt < -0.0001:
				errors.append("Notes out of ascending time order at index %d (%.3f < %.3f)." % [i, t, pt])
			elif pd != d:
				if dt < 0.05:
					errors.append("Invariant 1 violated: cross-direction simultaneous notes at %.3fs (%s vs %s)." % [t, pd, d])
				elif dt_after_end < cooldown_sec - 0.005:
					errors.append("Invariant 2 violated: dir switch %s->%s gap %.3fs < cooldown %.3fs." % [pd, d, dt_after_end, cooldown_sec])
				if not _has_valid_telegraph(telegraphs, d, t):
					errors.append("Invariant 4 violated: missing telegraph for %s before %.3fs." % [d, t])
			elif dt < 0.05:
				if lane == plane:
					errors.append("Duplicate simultaneous note at %.3fs dir=%s lane=%d." % [t, d, lane])
				var chord_count: int = _count_notes_near(notes, t)
				if chord_count > 2:
					errors.append("Invariant 5 violated: chord of size %d (>2) at %.3fs." % [chord_count, t])
			else:
				if p_dur > 0.0 and dt_after_end < min_gap - 0.005:
					errors.append("Hold note %d overlaps next note (gap after tail %.3fs < %.3fs)." % [i - 1, dt_after_end, min_gap])
				elif dt < min_gap - 0.005:
					errors.append("Invariant 5 violated: inter-note gap %.3fs < %.3fs at %.3fs." % [dt, min_gap, t])

	for pid_k in pair_counts.keys():
		if int(pair_counts[pid_k]) != 2:
			errors.append("Double pairId %d has %d notes (expected 2)." % [int(pid_k), int(pair_counts[pid_k])])

	return errors


static func _has_valid_telegraph(telegraphs: Array, to_dir: String, note_time: float) -> bool:
	for item in telegraphs:
		var td: Dictionary = item as Dictionary
		if str(td.get("toDir", "")) == to_dir:
			var tt: float = float(td.get("time", -10.0))
			if tt >= note_time - 1.60 and tt <= note_time - 0.45:
				return true
	return false


static func _count_notes_near(notes: Array, target_time: float) -> int:
	var c: int = 0
	for item in notes:
		var nd: Dictionary = item as Dictionary
		if absf(float(nd.get("time", -99.0)) - target_time) < 0.05:
			c += 1
	return c


static func adapt_chart_for_dual_shield(chart: Dictionary) -> Dictionary:
	var meta_src: Dictionary = chart.get("meta", {}) as Dictionary
	var diff: String = str(meta_src.get("difficulty", "normal")).to_lower()
	var color_gap: float = 0.55 if diff == "easy" else (0.36 if diff == "normal" else 0.22)

	var src_notes: Array = chart.get("notes", []) as Array
	var out_notes: Array = []
	var last_time_by_color: Dictionary = {"blue": -10.0, "red": -10.0}
	var last_dir_by_color: Dictionary = {"blue": "UP", "red": "RIGHT"}
	var used_pairs: Dictionary = {}

	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 9001 + str(meta_src.get("title", "")).hash() + diff.hash()

	for i in range(src_notes.size()):
		var nd: Dictionary = src_notes[i] as Dictionary
		var t: float = float(nd.get("time", 0.0))
		var d: String = str(nd.get("dir", "UP"))
		var lane: int = int(nd.get("lane", 1))
		var n_type: String = str(nd.get("type", "tap"))
		var pid: int = int(nd.get("pairId", 0))

		if n_type == "double" and pid > 0:
			if used_pairs.has(pid):
				continue
			used_pairs[pid] = true
			if diff == "easy":
				# Easy Dual Shield stays single-bar at a time (no simultaneous two-direction pairs)
				var single_col: String = "blue" if lane <= 2 else "red"
				if t - float(last_time_by_color[single_col]) >= color_gap:
					out_notes.append({
						"id": out_notes.size() + 1,
						"time": t,
						"dir": d,
						"color": single_col,
					})
					last_time_by_color[single_col] = t
					last_dir_by_color[single_col] = d
				continue
			# Turn double pairs into simultaneous Blue + Red bars from TWO different directions
			var blue_d: String = d
			var red_d: String = DIRS[(DIRS.find(d) + 1) % 4]
			if t - float(last_time_by_color["blue"]) >= color_gap and t - float(last_time_by_color["red"]) >= color_gap:
				out_notes.append({
					"id": out_notes.size() + 1,
					"time": t,
					"dir": blue_d,
					"color": "blue",
				})
				out_notes.append({
					"id": out_notes.size() + 1,
					"time": t,
					"dir": red_d,
					"color": "red",
				})
				last_time_by_color["blue"] = t
				last_time_by_color["red"] = t
				last_dir_by_color["blue"] = blue_d
				last_dir_by_color["red"] = red_d
			continue

		var color_name: String = "blue" if lane <= 2 else "red"
		# Avoid starving one bar if the source chart leans heavily on one side
		if t - float(last_time_by_color[color_name]) < color_gap:
			var other_col: String = "red" if color_name == "blue" else "blue"
			if t - float(last_time_by_color[other_col]) >= color_gap:
				color_name = other_col
			else:
				continue

		var target_dir: String = d
		if str(last_dir_by_color[color_name]) != target_dir and t - float(last_time_by_color[color_name]) < color_gap * 1.15:
			target_dir = str(last_dir_by_color[color_name])

		out_notes.append({
			"id": out_notes.size() + 1,
			"time": t,
			"dir": target_dir,
			"color": color_name,
		})
		last_time_by_color[color_name] = t
		last_dir_by_color[color_name] = target_dir

	# Guarantee both colors appear even on unusual short charts
	var has_blue: bool = false
	var has_red: bool = false
	for item in out_notes:
		var c: String = str((item as Dictionary).get("color", "blue"))
		if c == "blue":
			has_blue = true
		else:
			has_red = true
	if not has_red and out_notes.size() >= 2:
		(out_notes[1] as Dictionary)["color"] = "red"
	if not has_blue and out_notes.size() >= 1:
		(out_notes[0] as Dictionary)["color"] = "blue"

	return {
		"version": 1,
		"meta": meta_src.duplicate(true),
		"sections": (chart.get("sections", []) as Array).duplicate(true),
		"telegraphs": [],
		"notes": out_notes,
	}
