class_name ArenaRenderer
extends Node2D

const COLOR_BG: Color = Color("#05060D")
const COLOR_GRID: Color = Color("#0B1026")
const COLOR_ACTIVE_BORDER: Color = Color("#E8FFFF")
const COLOR_DAMAGE: Color = Color("#FF1744")

const LANE_COLORS: Array[Color] = [
	Color("#00F0FF"), # Lane 1: Cyan (Bass)
	Color("#FF2A85"), # Lane 2: Magenta (Mid)
	Color("#FFD60A"), # Lane 3: Volt Amber (High-Mid)
	Color("#B026FF"), # Lane 4: Hyper Violet (Treble)
]

const DIR_ORDER: Array[String] = ["UP", "RIGHT", "DOWN", "LEFT"]

const LANE_WIDTH: float = 28.0
const HALF_ARM_WIDTH: float = LANE_WIDTH * 2.0 # 56px -> total arm width 112px
const CORE_HALF: float = 40.0
const STRIKE_DIST: float = 78.0
const ARM_OUTER_DIST: float = 310.0

# Dual Shield Mode geometry & palette
const SHIELD_BOX_HALF: float = 76.0
const SHIELD_OUTER_DIST: float = 282.0
const SHIELD_BAR_LEN: float = 148.0
const COLOR_SHIELD_BLUE: Color = Color("#00C8FF")
const COLOR_SHIELD_RED: Color = Color("#FF2A55")

var game_mode: String = "shooter" # "shooter" | "dual_shield"
var facing_dir: String = "UP"
var lane_key_labels: Array[String] = ["1", "2", "3", "4"]
var aim_key_labels: Dictionary = {"UP": "W/↑", "RIGHT": "D/→", "DOWN": "S/↓", "LEFT": "A/←"}
var blue_dir: String = "UP"
var red_dir: String = "RIGHT"
var shield_notes: Array = [] # Array of Dictionary: {id, time, dir, color, state}
var bass_energy: float = 0.0
var hp_ratio: float = 1.0
var streak_combo: int = 0
var reduced_motion: bool = false
var show_lyrics: bool = true
var lyrics_active: bool = false
var lyric_lines: Array = []
var song_time: float = 0.0
var approach_time: float = 1.7
var visible_notes: Array = [] # Array of Dictionary: {dir, lane, time, state, type, duration, pairId}
var active_telegraphs: Array = [] # Array of Dictionary: {toDir, time, duration}
var active_hold_beams: Array = [] # Array of Dictionary: {dir, lane, end_pos}

var _turret_angle: float = 0.0
var _target_angle: float = 0.0
var _recoil_amount: float = 0.0
var _damage_flash: float = 0.0
var _grid_scroll: float = 0.0

var _lasers: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _fire_particles: Array[Dictionary] = []
var _fire_spawn_accum: float = 0.0
var _fire_intensity: float = 0.0
var _fire_clock: float = 0.0
var _judgements: Array[Dictionary] = []
var _floating_lyrics: Array[Dictionary] = []
var _last_lyric_idx: int = -1
var _last_lyric_song_time: float = -1.0
var _lyric_clock: float = 0.0
var _quadrant_cursor: int = 0
var _ui_font: Font = null
var _lyric_font: Font = null


func _ready() -> void:
	_ui_font = ThemeDB.fallback_font
	var sf: SystemFont = SystemFont.new()
	sf.font_names = PackedStringArray(["Segoe UI", "Arial", "Noto Sans", "DejaVu Sans"])
	sf.font_weight = 700
	sf.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
	_lyric_font = sf
	_target_angle = _dir_to_angle(facing_dir)
	_turret_angle = _target_angle


func set_lyrics(lines: Array) -> void:
	lyric_lines = lines.duplicate(true)
	_floating_lyrics.clear()
	_last_lyric_idx = -1
	_last_lyric_song_time = -1.0
	_quadrant_cursor = 0


func set_facing_dir(dir_name: String) -> void:
	if facing_dir == dir_name:
		return
	facing_dir = dir_name
	_target_angle = _dir_to_angle(dir_name)


func trigger_recoil() -> void:
	_recoil_amount = 1.0


func trigger_damage_flash() -> void:
	_damage_flash = 1.0


func spawn_laser(dir_name: String, lane: int, end_pos: Vector2, is_hit: bool) -> void:
	var start_pos: Vector2 = _get_muzzle_pos(dir_name, lane)
	var col: Color = LANE_COLORS[clampi(lane - 1, 0, 3)]
	_lasers.append({
		"start": start_pos,
		"end": end_pos,
		"color": col,
		"life": 0.11 if is_hit else 0.08,
		"max_life": 0.11 if is_hit else 0.08,
		"width": 7.0 if is_hit else 3.0,
	})


func get_streak_tier() -> int:
	if streak_combo >= 50:
		return 3
	if streak_combo >= 25:
		return 2
	if streak_combo >= 10:
		return 1
	return 0


func spawn_streak_ignition(tier: int) -> void:
	if reduced_motion or tier <= 0:
		return
	var vp: Vector2 = get_viewport_rect().size
	var count: int = 18 + tier * 10
	for i in range(count):
		var x: float = lerpf(36.0, maxf(72.0, vp.x - 36.0), float(i) / float(maxi(1, count - 1)))
		var col: Color = Color("#FFD60A") if tier == 1 else (Color("#FF6B1A") if tier == 2 else (Color("#FF2A85") if i % 2 == 0 else Color("#00F0FF")))
		if _fire_particles.size() < 140:
			_fire_particles.append({
				"pos": Vector2(x + randf_range(-16.0, 16.0), vp.y + 4.0),
				"vel": Vector2(randf_range(-35.0, 35.0), -randf_range(140.0, 240.0 + float(tier) * 55.0)),
				"size": randf_range(6.5, 12.5 + float(tier) * 2.0),
				"life": randf_range(0.40, 0.72),
				"max_life": 0.72,
				"phase": randf_range(0.0, TAU),
				"tier": tier,
				"color": col,
			})


func spawn_shatter(world_pos: Vector2, lane: int, count: int = 9) -> void:
	var col: Color = LANE_COLORS[clampi(lane - 1, 0, 3)]
	var tier: int = get_streak_tier()
	for i in range(count):
		var ang: float = (TAU * float(i) / float(count)) + randf_range(-0.3, 0.3)
		var spd: float = randf_range(95.0, 260.0)
		_particles.append({
			"pos": world_pos,
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"color": col if i % 3 != 0 else Color("#E8FFFF"),
			"size": randf_range(4.0, 8.5),
			"rot": randf_range(0.0, TAU),
			"rot_spd": randf_range(-10.0, 10.0),
			"life": randf_range(0.22, 0.42),
			"max_life": 0.42,
		})
	if tier >= 1 and not reduced_motion:
		var ember_cnt: int = 2 + tier * 2
		for e in range(ember_cnt):
			if _fire_particles.size() >= 140:
				break
			_fire_particles.append({
				"pos": world_pos + Vector2(randf_range(-8.0, 8.0), randf_range(-6.0, 6.0)),
				"vel": Vector2(randf_range(-55.0, 55.0), randf_range(-130.0, -55.0)),
				"size": randf_range(4.5, 8.5 + float(tier)),
				"life": randf_range(0.28, 0.50),
				"max_life": 0.50,
				"phase": randf_range(0.0, TAU),
				"tier": tier,
				"color": Color("#FFD60A") if e % 2 == 0 else Color("#FF5A1F"),
			})


func spawn_judgement(world_pos: Vector2, text: String, color: Color) -> void:
	_judgements.append({
		"pos": world_pos,
		"text": text,
		"color": color,
		"life": 0.52,
		"max_life": 0.52,
	})


func clear_effects() -> void:
	_lasers.clear()
	_particles.clear()
	_fire_particles.clear()
	_judgements.clear()
	_floating_lyrics.clear()
	_last_lyric_idx = -1
	_last_lyric_song_time = -1.0
	active_hold_beams = []
	_recoil_amount = 0.0
	_damage_flash = 0.0
	_fire_spawn_accum = 0.0
	_fire_intensity = 0.0
	streak_combo = 0


func get_shield_note_pos(dir_name: String, progress: float) -> Vector2:
	var center: Vector2 = get_arena_center()
	var dist: float = lerpf(SHIELD_OUTER_DIST, SHIELD_BOX_HALF + 10.0, progress)
	return center + _dir_to_vec(dir_name) * dist


func spawn_shield_burst(world_pos: Vector2, is_red: bool, count: int = 12) -> void:
	var col: Color = COLOR_SHIELD_RED if is_red else COLOR_SHIELD_BLUE
	var tier: int = get_streak_tier()
	for i in range(count):
		var ang: float = (TAU * float(i) / float(count)) + randf_range(-0.25, 0.25)
		var spd: float = randf_range(100.0, 270.0)
		_particles.append({
			"pos": world_pos,
			"vel": Vector2(cos(ang), sin(ang)) * spd,
			"color": col if i % 3 != 0 else Color("#E8FFFF"),
			"size": randf_range(4.0, 8.5),
			"rot": randf_range(0.0, TAU),
			"rot_spd": randf_range(-10.0, 10.0),
			"life": randf_range(0.24, 0.44),
			"max_life": 0.44,
		})
	if tier >= 1 and not reduced_motion:
		for e in range(2 + tier * 2):
			if _fire_particles.size() >= 140:
				break
			_fire_particles.append({
				"pos": world_pos + Vector2(randf_range(-14.0, 14.0), randf_range(-8.0, 8.0)),
				"vel": Vector2(randf_range(-60.0, 60.0), randf_range(-140.0, -60.0)),
				"size": randf_range(5.0, 9.5 + float(tier)),
				"life": randf_range(0.30, 0.52),
				"max_life": 0.52,
				"phase": randf_range(0.0, TAU),
				"tier": tier,
				"color": Color("#FFD60A") if e % 2 == 0 else Color("#FF5A1F"),
			})


func get_arena_center() -> Vector2:
	return get_viewport_rect().size * 0.5


func get_note_world_pos(dir_name: String, lane: int, progress: float) -> Vector2:
	var center: Vector2 = get_arena_center()
	var dist: float = lerpf(ARM_OUTER_DIST, STRIKE_DIST, progress)
	var lane_off: float = (float(lane - 1) - 1.5) * LANE_WIDTH
	match dir_name:
		"UP":
			return center + Vector2(lane_off, -dist)
		"DOWN":
			return center + Vector2(lane_off, dist)
		"LEFT":
			return center + Vector2(-dist, lane_off)
		"RIGHT":
			return center + Vector2(dist, lane_off)
	return center + Vector2(lane_off, -dist)


func _get_muzzle_pos(dir_name: String, lane: int) -> Vector2:
	var center: Vector2 = get_arena_center()
	var lane_off: float = (float(lane - 1) - 1.5) * LANE_WIDTH
	var muzzle_dist: float = CORE_HALF + 6.0
	match dir_name:
		"UP":
			return center + Vector2(lane_off, -muzzle_dist)
		"DOWN":
			return center + Vector2(lane_off, muzzle_dist)
		"LEFT":
			return center + Vector2(-muzzle_dist, lane_off)
		"RIGHT":
			return center + Vector2(muzzle_dist, lane_off)
	return center


func get_outer_gate_pos(dir_name: String, lane: int) -> Vector2:
	return get_note_world_pos(dir_name, lane, 0.0)


func _dir_to_angle(dir_name: String) -> float:
	match dir_name:
		"UP":
			return 0.0
		"RIGHT":
			return PI * 0.5
		"DOWN":
			return PI
		"LEFT":
			return -PI * 0.5
	return 0.0


func _dir_to_vec(dir_name: String) -> Vector2:
	match dir_name:
		"UP":
			return Vector2(0.0, -1.0)
		"RIGHT":
			return Vector2(1.0, 0.0)
		"DOWN":
			return Vector2(0.0, 1.0)
		"LEFT":
			return Vector2(-1.0, 0.0)
	return Vector2(0.0, -1.0)


func _process(delta: float) -> void:
	# Smooth ~70ms ease-out turret rotation using shortest angular delta
	var angle_diff: float = wrapf(_target_angle - _turret_angle, -PI, PI)
	_turret_angle += angle_diff * minf(1.0, delta * 26.0)

	_recoil_amount = maxf(0.0, _recoil_amount - delta * 9.5)
	_damage_flash = maxf(0.0, _damage_flash - delta * 3.8)
	_grid_scroll = fmod(_grid_scroll + delta * (24.0 + bass_energy * 48.0), 64.0)

	# Update lasers
	for i in range(_lasers.size() - 1, -1, -1):
		var l: Dictionary = _lasers[i]
		var nl: float = float(l["life"]) - delta
		if nl <= 0.0:
			_lasers.remove_at(i)
		else:
			l["life"] = nl

	# Update particles
	for i in range(_particles.size() - 1, -1, -1):
		var p: Dictionary = _particles[i]
		var pl: float = float(p["life"]) - delta
		if pl <= 0.0:
			_particles.remove_at(i)
		else:
			p["life"] = pl
			var ppos: Vector2 = p["pos"] as Vector2
			var pvel: Vector2 = p["vel"] as Vector2
			p["pos"] = ppos + pvel * delta
			p["vel"] = pvel * maxf(0.0, 1.0 - delta * 3.2)
			p["rot"] = float(p["rot"]) + float(p["rot_spd"]) * delta

	# Update judgements
	for i in range(_judgements.size() - 1, -1, -1):
		var j: Dictionary = _judgements[i]
		var jl: float = float(j["life"]) - delta
		if jl <= 0.0:
			_judgements.remove_at(i)
		else:
			j["life"] = jl
			var jpos: Vector2 = j["pos"] as Vector2
			j["pos"] = jpos + Vector2(0.0, -42.0 * delta)

	# Update streak fire intensity & rising flame/ember particles
	_fire_clock += delta
	var tier: int = get_streak_tier()
	var target_fire: float = 0.0 if tier == 0 else (0.42 if tier == 1 else (0.74 if tier == 2 else 1.0))
	_fire_intensity = lerpf(_fire_intensity, target_fire, minf(1.0, delta * 5.0))

	if _fire_intensity > 0.05 and not reduced_motion:
		var spawn_rate: float = 14.0 + _fire_intensity * 36.0
		_fire_spawn_accum += delta * spawn_rate
		var vp: Vector2 = get_viewport_rect().size
		while _fire_spawn_accum >= 1.0:
			_fire_spawn_accum -= 1.0
			if _fire_particles.size() >= 140:
				break
			var spawn_pos: Vector2 = Vector2(randf_range(24.0, maxf(48.0, vp.x - 24.0)), vp.y + 6.0)
			var rise_spd: float = randf_range(85.0, 185.0 + _fire_intensity * 65.0)
			if tier >= 2 and randf() < 0.25:
				# Outer left/right side embers (never over the center shoot block)
				var left_side: bool = randf() < 0.5
				spawn_pos = Vector2(randf_range(12.0, 88.0) if left_side else randf_range(maxf(100.0, vp.x - 88.0), maxf(112.0, vp.x - 12.0)), randf_range(vp.y * 0.45, vp.y))
				rise_spd = randf_range(90.0, 195.0)
			var base_col: Color = Color("#FFD60A") if tier == 1 else (Color("#FF6B1A") if tier == 2 else (Color("#FF2A85") if randf() < 0.55 else Color("#00F0FF")))
			_fire_particles.append({
				"pos": spawn_pos,
				"vel": Vector2(randf_range(-20.0, 20.0), -rise_spd),
				"size": randf_range(5.0, 10.5 + _fire_intensity * 4.5),
				"life": randf_range(0.36, 0.78),
				"max_life": 0.78,
				"phase": randf_range(0.0, TAU),
				"tier": tier,
				"color": base_col,
			})

	for i in range(_fire_particles.size() - 1, -1, -1):
		var fp: Dictionary = _fire_particles[i]
		var fl: float = float(fp["life"]) - delta
		if fl <= 0.0:
			_fire_particles.remove_at(i)
		else:
			fp["life"] = fl
			var fpos: Vector2 = fp["pos"] as Vector2
			var fvel: Vector2 = fp["vel"] as Vector2
			var sway: float = sin(_fire_clock * 9.0 + float(fp["phase"])) * 28.0
			fp["pos"] = fpos + (fvel + Vector2(sway, 0.0)) * delta
			fp["vel"] = Vector2(fvel.x * maxf(0.0, 1.0 - delta * 2.5), fvel.y - delta * 18.0)

	_update_floating_lyrics(delta)
	queue_redraw()


func _update_floating_lyrics(delta: float) -> void:
	_lyric_clock += delta
	var vp: Vector2 = get_viewport_rect().size
	if vp.x < 100.0 or vp.y < 100.0:
		vp = Vector2(1280.0, 720.0)

	if show_lyrics and lyrics_active and not lyric_lines.is_empty():
		# Detect seek / preview loop / retry jump backwards
		if _last_lyric_song_time >= 0.0 and song_time < _last_lyric_song_time - 0.5:
			_last_lyric_idx = -1
			_floating_lyrics.clear()
		_last_lyric_song_time = song_time

		var cur_idx: int = -1
		for i in range(lyric_lines.size()):
			var lt: float = float((lyric_lines[i] as Dictionary).get("time", 0.0))
			if lt <= song_time:
				cur_idx = i
			else:
				break

		if cur_idx >= 0 and cur_idx != _last_lyric_idx:
			_last_lyric_idx = cur_idx
			var ld: Dictionary = lyric_lines[cur_idx] as Dictionary
			var l_txt: String = str(ld.get("text", "")).strip_edges()
			if not l_txt.is_empty():
				var q: int = _quadrant_cursor % 4
				_quadrant_cursor += 1
				var is_left: bool = (q == 0 or q == 3)
				var is_top: bool = (q == 0 or q == 1)
				var ax: float = vp.x * (0.20 if is_left else 0.80) + randf_range(-vp.x * 0.03, vp.x * 0.03)
				var ay: float = vp.y * (0.31 if is_top else 0.75) + randf_range(-vp.y * 0.04, vp.y * 0.04)
				var drift_x: float = 0.0 if reduced_motion else randf_range(-10.0, 10.0)
				var drift_y: float = 0.0 if reduced_motion else -randf_range(16.0, 26.0)
				var tier: int = get_streak_tier()
				var col: Color = LANE_COLORS[q]
				if tier >= 3:
					col = Color("#FF2A85") if (q % 2 == 0) else Color("#00F0FF")
				elif tier == 2:
					col = Color("#FF6B1A") if (q % 2 == 0) else Color("#FFD60A")
				var l_dur: float = maxf(1.8, float(ld.get("end", song_time + 4.0)) - float(ld.get("time", song_time)))
				var life: float = clampf(l_dur + 2.2, 4.0, 7.5)
				if _floating_lyrics.size() >= 7:
					_floating_lyrics.pop_front()
				_floating_lyrics.append({
					"text": l_txt,
					"pos": Vector2(ax, ay),
					"vel": Vector2(drift_x, drift_y),
					"phase": randf_range(0.0, TAU),
					"color": col,
					"age": 0.0,
					"life": life,
					"font_sz": 22 + (q % 2) * 4,
					"is_left": is_left,
				})

	var fade_boost: float = 1.0 if (show_lyrics and lyrics_active) else 3.2
	for i in range(_floating_lyrics.size() - 1, -1, -1):
		var fl: Dictionary = _floating_lyrics[i]
		var age: float = float(fl["age"]) + delta * fade_boost
		if age >= float(fl["life"]):
			_floating_lyrics.remove_at(i)
		else:
			fl["age"] = age
			if not reduced_motion:
				var pos: Vector2 = fl["pos"] as Vector2
				var vel: Vector2 = fl["vel"] as Vector2
				var sway: float = sin(_lyric_clock * 1.15 + float(fl["phase"])) * 10.0
				fl["pos"] = pos + (vel + Vector2(sway, 0.0)) * delta


func _draw() -> void:
	var vp: Vector2 = get_viewport_rect().size
	var center: Vector2 = vp * 0.5

	# 1. Background + damage tint
	var bg: Color = COLOR_BG.lerp(Color("#25050F"), _damage_flash * 0.45)
	draw_rect(Rect2(Vector2.ZERO, vp), bg, true)

	# 2. Bass-reactive synth grid & radial rings
	_draw_background_grid(vp, center)

	# 2b. Streak fire atmospheric heat glow along bottom edge
	if _fire_intensity > 0.02:
		_draw_streak_fire_backdrop(vp)

	# 2c. Floating neon background lyrics (strictly behind arena & notes!)
	if show_lyrics and not _floating_lyrics.is_empty():
		_draw_floating_lyrics(vp)

	if game_mode == "dual_shield":
		_draw_dual_shield_arena(center)
		_draw_fire_particles()
		_draw_particles()
		_draw_judgements()
		return

	# 3. Draw 4 directional arms (inactive first, active on top for crisp border)
	for d in DIR_ORDER:
		if d != facing_dir:
			_draw_arm(center, d, false)
	_draw_arm(center, facing_dir, true)

	# 4. Direction telegraphs
	_draw_telegraphs(center)

	# 5. Incoming notes
	_draw_notes()

	# 6. Hitscan laser beams
	_draw_lasers()

	# 7. Central Core Turret (clean — no fire covering the shoot block)
	_draw_core_turret(center)

	# 8. Fire embers, shard particles & floating judgements
	_draw_fire_particles()
	_draw_particles()
	_draw_judgements()


func _draw_background_grid(vp: Vector2, center: Vector2) -> void:
	var boost: float = clampf(bass_energy, 0.0, 1.0)
	var line_col: Color = COLOR_GRID.lerp(Color("#1A2E66"), boost * 0.75)
	line_col.a = 0.75
	var spacing: float = 64.0

	var x: float = fmod(center.x + _grid_scroll * 0.5, spacing) - spacing
	while x < vp.x + spacing:
		draw_line(Vector2(x, 0.0), Vector2(x, vp.y), line_col, 1.0)
		x += spacing

	var y: float = fmod(center.y + _grid_scroll * 0.5, spacing) - spacing
	while y < vp.y + spacing:
		draw_line(Vector2(0.0, y), Vector2(vp.x, y), line_col, 1.0)
		y += spacing

	# Subtle concentric neon pulse rings around core
	var ring_col: Color = Color("#00F0FF")
	ring_col.a = 0.06 + boost * 0.14
	var r1: float = 128.0 + boost * 14.0
	var r2: float = 220.0 + boost * 22.0
	draw_arc(center, r1, 0.0, TAU, 64, ring_col, 1.5, true)
	ring_col.a = 0.04 + boost * 0.09
	draw_arc(center, r2, 0.0, TAU, 64, ring_col, 1.2, true)


func _draw_floating_lyrics(vp: Vector2) -> void:
	var font: Font = _lyric_font if _lyric_font != null else _ui_font
	if font == null:
		return
	var max_quad_w: float = maxf(200.0, vp.x * 0.34)
	var boost: float = clampf(bass_energy, 0.0, 1.0)
	var active_txt: String = ""
	if lyrics_active and _last_lyric_idx >= 0 and _last_lyric_idx < lyric_lines.size():
		active_txt = str((lyric_lines[_last_lyric_idx] as Dictionary).get("text", ""))
	for fl in _floating_lyrics:
		var age: float = float(fl["age"])
		var life: float = maxf(0.5, float(fl["life"]))
		var fade_in: float = clampf(age / 0.35, 0.0, 1.0)
		var fade_out: float = clampf((life - age) / 1.25, 0.0, 1.0)
		var alpha: float = fade_in * fade_out
		if alpha <= 0.01:
			continue
		var txt: String = str(fl["text"])
		if txt == active_txt and age < 1.2:
			continue
		var sz: int = int(fl["font_sz"])
		var str_w: float = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		if str_w > max_quad_w and str_w > 0.0:
			sz = maxi(14, int(floorf(float(sz) * (max_quad_w / str_w))))
			str_w = font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
		var pos: Vector2 = fl["pos"] as Vector2
		var draw_x: float = clampf(pos.x - str_w * 0.5, 24.0, maxf(24.0, vp.x - str_w - 24.0))
		var draw_y: float = clampf(pos.y, 84.0, maxf(84.0, vp.y - 36.0))
		var base_col: Color = fl["color"] as Color
		var glow_col: Color = base_col
		glow_col.a = alpha * (0.09 + boost * 0.06)
		var core_col: Color = base_col.lerp(Color("#E8FFFF"), 0.32)
		core_col.a = alpha * (0.24 + boost * 0.07)
		var dp: Vector2 = Vector2(draw_x, draw_y)
		# Soft multi-offset neon halo behind core lyric text
		draw_string(font, dp + Vector2(-2.0, 0.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, glow_col)
		draw_string(font, dp + Vector2(2.0, 0.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, glow_col)
		draw_string(font, dp + Vector2(0.0, -2.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, glow_col)
		draw_string(font, dp + Vector2(0.0, 2.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, glow_col)
		draw_string(font, dp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, core_col)

	# Soft wide center whisper for the most recently triggered lyric line
	if lyrics_active and _last_lyric_idx >= 0 and _last_lyric_idx < lyric_lines.size():
		var cur_l: Dictionary = lyric_lines[_last_lyric_idx] as Dictionary
		var ct: float = float(cur_l.get("time", 0.0))
		var ce: float = float(cur_l.get("end", ct + 4.0))
		if song_time >= ct and song_time <= ce + 0.3:
			var w_in: float = clampf((song_time - ct) / 0.28, 0.0, 1.0)
			var w_out: float = clampf((ce + 0.3 - song_time) / 0.70, 0.0, 1.0)
			var wa: float = w_in * w_out
			if wa > 0.01:
				var wtxt: String = str(cur_l.get("text", ""))
				var wsz: int = 34 + int(roundf(boost * 4.0))
				var max_w: float = maxf(300.0, vp.x * 0.86)
				var wlen: float = font.get_string_size(wtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, wsz).x
				if wlen > max_w and wlen > 0.0:
					wsz = maxi(18, int(floorf(float(wsz) * (max_w / wlen))))
					wlen = font.get_string_size(wtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, wsz).x
				var wp: Vector2 = Vector2((vp.x - wlen) * 0.5, vp.y * 0.145)
				var wg: Color = Color("#00F0FF")
				wg.a = wa * (0.08 + boost * 0.05)
				var wc: Color = Color("#E8FFFF")
				wc.a = wa * (0.26 + boost * 0.06)
				draw_string(font, wp + Vector2(-2.0, 2.0), wtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, wsz, wg)
				draw_string(font, wp + Vector2(2.0, -2.0), wtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, wsz, wg)
				draw_string(font, wp, wtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, wsz, wc)


func _draw_arm(center: Vector2, dir_name: String, is_active: bool) -> void:
	var alpha: float = 1.0 if is_active else 0.30
	var dv: Vector2 = _dir_to_vec(dir_name)
	var perp: Vector2 = Vector2(-dv.y, dv.x)
	var inner: float = CORE_HALF + 16.0
	var outer: float = ARM_OUTER_DIST

	var p0: Vector2 = center + dv * inner - perp * HALF_ARM_WIDTH
	var p1: Vector2 = center + dv * outer - perp * HALF_ARM_WIDTH
	var p2: Vector2 = center + dv * outer + perp * HALF_ARM_WIDTH
	var p3: Vector2 = center + dv * inner + perp * HALF_ARM_WIDTH

	# Dark translucent lane backing
	var bg_col: Color = Color(0.03, 0.05, 0.14, 0.88 if is_active else 0.52)
	draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3]), bg_col)

	# Individual faint lane strips
	for lane in range(1, 5):
		var lc: Color = LANE_COLORS[lane - 1]
		var lane_off: float = (float(lane - 1) - 1.5) * LANE_WIDTH
		var s0: Vector2 = center + dv * inner + perp * lane_off
		var s1: Vector2 = center + dv * outer + perp * lane_off
		var strip_col: Color = lc
		strip_col.a = (0.08 if is_active else 0.025) + bass_energy * (0.06 if is_active else 0.01)
		draw_line(s0, s1, strip_col, LANE_WIDTH - 4.0)

		# Subtle lane center guide line
		var guide_col: Color = lc
		guide_col.a = 0.25 if is_active else 0.10
		draw_line(s0, s1, guide_col, 1.2)

	# Internal lane dividers (3 inner walls matching user sketch)
	var div_col: Color = COLOR_ACTIVE_BORDER if is_active else Color("#3A4F7A")
	div_col.a = 0.45 if is_active else 0.22
	for k in range(-1, 2):
		var off: float = float(k) * LANE_WIDTH
		draw_line(center + dv * inner + perp * off, center + dv * outer + perp * off, div_col, 1.6)

	# Outer arm frame border (matches the thick black U-walls in layout-reference.png)
	var border_col: Color = COLOR_ACTIVE_BORDER if is_active else Color("#4C6699")
	border_col.a = alpha
	var border_w: float = 3.2 if is_active else 1.8
	if is_active:
		var glow_col: Color = Color("#00F0FF")
		glow_col.a = 0.28 + bass_energy * 0.20
		draw_polyline(PackedVector2Array([p0, p1, p2, p3]), glow_col, 9.0, true)
	draw_polyline(PackedVector2Array([p0, p1, p2, p3]), border_col, border_w, true)

	# Strike Zone receptor bar & lane pads
	var sz_a: Vector2 = center + dv * STRIKE_DIST - perp * (HALF_ARM_WIDTH + 3.0)
	var sz_b: Vector2 = center + dv * STRIKE_DIST + perp * (HALF_ARM_WIDTH + 3.0)
	if is_active:
		var sz_glow: Color = Color("#E8FFFF")
		sz_glow.a = 0.22 + bass_energy * 0.15
		draw_line(sz_a, sz_b, sz_glow, 12.0)
	draw_line(sz_a, sz_b, border_col, 2.6 if is_active else 1.4)

	for lane in range(1, 5):
		var receptor_pos: Vector2 = get_note_world_pos(dir_name, lane, 1.0)
		var lc: Color = LANE_COLORS[lane - 1]
		lc.a = 0.85 if is_active else 0.25
		var half_box: Vector2 = Vector2(9.0, 4.5) if (dir_name == "UP" or dir_name == "DOWN") else Vector2(4.5, 9.0)
		draw_rect(Rect2(receptor_pos - half_box, half_box * 2.0), lc, false, 2.0 if is_active else 1.2)

	# Glowing holographic lane muzzle labels on the ACTIVE arm only
	if is_active and _ui_font != null:
		var label_dist: float = STRIKE_DIST - 16.0
		for lane in range(1, 5):
			var lpos: Vector2 = _get_lane_label_pos(center, dir_name, lane, label_dist)
			var col: Color = LANE_COLORS[lane - 1]
			col.a = 0.95
			var lbl: String = lane_key_labels[lane - 1] if (lane - 1) < lane_key_labels.size() else str(lane)
			var approx_w: float = float(lbl.length()) * 4.5
			draw_string(_ui_font, lpos + Vector2(-approx_w, 5.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)


func _get_lane_label_pos(center: Vector2, dir_name: String, lane: int, dist: float) -> Vector2:
	var lane_off: float = (float(lane - 1) - 1.5) * LANE_WIDTH
	match dir_name:
		"UP":
			return center + Vector2(lane_off, -dist)
		"DOWN":
			return center + Vector2(lane_off, dist)
		"LEFT":
			return center + Vector2(-dist, lane_off)
		"RIGHT":
			return center + Vector2(dist, lane_off)
	return center


func _draw_telegraphs(center: Vector2) -> void:
	for t_item in active_telegraphs:
		var td: Dictionary = t_item as Dictionary
		var t_start: float = float(td.get("time", 0.0))
		var t_dur: float = maxf(0.1, float(td.get("duration", 0.7)))
		var to_dir: String = str(td.get("toDir", "UP"))
		var u: float = clampf((song_time - t_start) / t_dur, 0.0, 1.0)
		var dv: Vector2 = _dir_to_vec(to_dir)
		var perp: Vector2 = Vector2(-dv.y, dv.x)
		var pulse: float = 0.45 + 0.55 * absf(sin(u * PI * 5.0))

		# Edge bloom on upcoming arm
		var outer: float = ARM_OUTER_DIST
		var inner: float = CORE_HALF + 16.0
		var edge_col: Color = Color("#FFD60A")
		edge_col.a = pulse * 0.85
		var a0: Vector2 = center + dv * inner - perp * (HALF_ARM_WIDTH + 4.0)
		var a1: Vector2 = center + dv * outer - perp * (HALF_ARM_WIDTH + 4.0)
		var b0: Vector2 = center + dv * inner + perp * (HALF_ARM_WIDTH + 4.0)
		var b1: Vector2 = center + dv * outer + perp * (HALF_ARM_WIDTH + 4.0)
		draw_line(a0, a1, edge_col, 5.5)
		draw_line(b0, b1, edge_col, 5.5)

		# Animated chevrons traveling inward (3 high-visibility waves)
		for k in range(3):
			var cu: float = fmod(u * 2.0 + float(k) / 3.0, 1.0)
			var cdist: float = lerpf(outer - 18.0, STRIKE_DIST + 16.0, cu)
			var tip: Vector2 = center + dv * (cdist - 16.0)
			var wing_l: Vector2 = center + dv * cdist - perp * 30.0
			var wing_r: Vector2 = center + dv * cdist + perp * 30.0
			var c_col: Color = Color("#FFD60A")
			c_col.a = (1.0 - cu * 0.45) * pulse * 0.95
			draw_polyline(PackedVector2Array([wing_l, tip, wing_r]), c_col, 4.5, true)

		# Directional warning pill with bound aim key near outer gate
		if _ui_font != null:
			var arrow_glyph: String = "▲"
			if to_dir == "RIGHT":
				arrow_glyph = "▶"
			elif to_dir == "DOWN":
				arrow_glyph = "▼"
			elif to_dir == "LEFT":
				arrow_glyph = "◀"
			var key_txt: String = str(aim_key_labels.get(to_dir, to_dir))
			var pill_txt: String = "%s %s [%s]" % [arrow_glyph, to_dir, key_txt]
			var pill_pos: Vector2 = center + dv * (outer - 34.0)
			var pill_w: float = maxf(76.0, float(pill_txt.length()) * 7.2 + 12.0)
			var pill_rect: Rect2 = Rect2(pill_pos - Vector2(pill_w * 0.5, 11.0), Vector2(pill_w, 22.0))
			draw_rect(pill_rect, Color(0.06, 0.04, 0.01, 0.88), true)
			draw_rect(pill_rect, edge_col, false, 1.8)
			draw_string(_ui_font, pill_pos + Vector2(-float(pill_txt.length()) * 3.5, 4.5), pill_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#FFE875"))


func _draw_notes() -> void:
	var safe_approach: float = maxf(0.4, approach_time)
	var double_pairs: Dictionary = {}

	# Pass 1: Long hold bodies & collect visible double-note pairs
	for n_item in visible_notes:
		var nd: Dictionary = n_item as Dictionary
		var st: String = str(nd.get("state", "pending"))
		if st == "hit" or st == "miss":
			continue
		var n_type: String = str(nd.get("type", "tap"))
		var n_time: float = float(nd.get("time", 0.0))
		var dir_name: String = str(nd.get("dir", "UP"))
		var lane: int = int(nd.get("lane", 1))
		var col: Color = LANE_COLORS[clampi(lane - 1, 0, 3)]
		var is_active_dir: bool = (dir_name == facing_dir)
		var alpha: float = 1.0 if is_active_dir else 0.90

		if n_type == "hold":
			var n_dur: float = maxf(0.25, float(nd.get("duration", 0.6)))
			var tail_time: float = n_time + n_dur
			var head_dt: float = n_time - song_time
			var tail_dt: float = tail_time - song_time
			if head_dt > safe_approach or tail_dt < -0.15:
				continue
			var p_head: float = clampf(1.0 - (head_dt / safe_approach), 0.0, 1.0)
			if st == "holding":
				var burn_ratio: float = clampf(float(nd.get("hold_elapsed", 0.0)) / n_dur, 0.0, 1.0)
				p_head = clampf(lerpf(p_head, 1.0, 0.0), 0.0, 1.0)
				var raw_head_p: float = 1.0 - (head_dt / safe_approach)
				var raw_tail_p: float = 1.0 - (tail_dt / safe_approach)
				p_head = clampf(lerpf(raw_head_p, raw_tail_p, burn_ratio), 0.0, 1.0)
			var p_tail: float = clampf(1.0 - (tail_dt / safe_approach), 0.0, 1.0)
			var head_pos: Vector2 = get_note_world_pos(dir_name, lane, p_head)
			var tail_pos: Vector2 = get_note_world_pos(dir_name, lane, p_tail)

			var body_glow: Color = _brighten(col, 1.35, (0.56 if st == "holding" else 0.42) * alpha)
			draw_line(tail_pos, head_pos, body_glow, 22.0)

			var body_mid: Color = _brighten(col, 1.35, (1.0 if st == "holding" else 0.88) * alpha)
			draw_line(tail_pos, head_pos, body_mid, 12.0)

			var pulse: float = 0.84 + 0.16 * sin(song_time * 18.0)
			var rail_col: Color = Color(1.45, 1.50, 1.50, pulse * alpha)
			draw_line(tail_pos, head_pos, rail_col, 4.5)

			# Diamond tail cap
			_draw_diamond(tail_pos, 7.5, _brighten(col, 1.35, 1.0), Color(1.4, 1.45, 1.45, 1.0), alpha)
			# Bold head prism + bound key badge
			_draw_note_prism(dir_name, head_pos, col, alpha, 1.28 if st == "holding" else 1.18)
			_draw_note_key_badge(head_pos, lane, alpha)
		else:
			var dt: float = n_time - song_time
			if dt > safe_approach or dt < -0.15:
				continue
			var progress: float = 1.0 - (dt / safe_approach)
			var pos: Vector2 = get_note_world_pos(dir_name, lane, progress)
			if n_type == "double":
				var pid: int = int(nd.get("pairId", 0))
				if pid > 0:
					if not double_pairs.has(pid):
						double_pairs[pid] = []
					(double_pairs[pid] as Array).append({"pos": pos, "state": st, "dir": dir_name, "alpha": alpha})

	# Pass 2: Draw glowing electric connector bars linking each Double Note pair
	for pid_k in double_pairs.keys():
		var pair_arr: Array = double_pairs[pid_k] as Array
		if pair_arr.size() >= 2:
			var pa: Dictionary = pair_arr[0] as Dictionary
			var pb: Dictionary = pair_arr[1] as Dictionary
			var pos_a: Vector2 = pa["pos"] as Vector2
			var pos_b: Vector2 = pb["pos"] as Vector2
			var is_primed: bool = (str(pa["state"]) == "primed" or str(pb["state"]) == "primed")
			var alpha_d: float = float(pa["alpha"])
			var bar_col: Color = Color(1.45, 1.50, 1.50, 1.0) if is_primed else _brighten(Color("#FFD60A"), 1.35, 1.0)
			var bar_glow: Color = bar_col
			bar_glow.a = (0.68 if is_primed else 0.46) * alpha_d
			draw_line(pos_a, pos_b, bar_glow, 14.0)
			bar_col.a = alpha_d
			draw_line(pos_a, pos_b, bar_col, 4.0)
			if _ui_font != null:
				var mid: Vector2 = (pos_a + pos_b) * 0.5
				draw_string(_ui_font, mid + Vector2(-8.0, 4.0), "2×", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, bar_col)

	# Pass 3: Draw tap and double note heads on top
	for n_item in visible_notes:
		var nd: Dictionary = n_item as Dictionary
		var st: String = str(nd.get("state", "pending"))
		if st == "hit" or st == "miss":
			continue
		var n_type: String = str(nd.get("type", "tap"))
		if n_type == "hold":
			continue
		var n_time: float = float(nd.get("time", 0.0))
		var dt: float = n_time - song_time
		if dt > safe_approach or dt < -0.15:
			continue
		var progress: float = 1.0 - (dt / safe_approach)
		var dir_name: String = str(nd.get("dir", "UP"))
		var lane: int = int(nd.get("lane", 1))
		var pos: Vector2 = get_note_world_pos(dir_name, lane, progress)
		var col: Color = LANE_COLORS[clampi(lane - 1, 0, 3)]
		var alpha: float = 1.0 if (dir_name == facing_dir) else 0.90
		if n_type == "double":
			var rim: Color = Color(1.45, 1.50, 1.50, 1.0) if st == "primed" else _brighten(Color("#FFD60A"), 1.40, 1.0)
			_draw_diamond(pos, 12.0, _brighten(col, 1.35, 1.0), rim, alpha)
			_draw_note_prism(dir_name, pos, col, alpha, 1.15)
			_draw_note_key_badge(pos, lane, alpha)
		else:
			_draw_note_prism(dir_name, pos, col, alpha, 1.0)
			_draw_note_key_badge(pos, lane, alpha)


func _draw_note_key_badge(pos: Vector2, lane: int, alpha: float) -> void:
	if _ui_font == null:
		return
	var idx: int = clampi(lane - 1, 0, lane_key_labels.size() - 1)
	var lbl: String = lane_key_labels[idx] if idx >= 0 and idx < lane_key_labels.size() else str(lane)
	if lbl.length() > 3:
		lbl = lbl.substr(0, 3)
	var bw: float = maxf(16.0, float(lbl.length()) * 7.0 + 6.0)
	var bh: float = 15.0
	var rect: Rect2 = Rect2(pos - Vector2(bw * 0.5, bh * 0.5), Vector2(bw, bh))
	var bg_c: Color = Color(0.02, 0.03, 0.08, 0.88 * alpha)
	var rim_c: Color = LANE_COLORS[clampi(lane - 1, 0, 3)]
	rim_c.a = 0.90 * alpha
	var txt_c: Color = Color(0.95, 1.0, 1.0, alpha)
	draw_rect(rect, bg_c, true)
	draw_rect(rect, rim_c, false, 1.3)
	draw_string(_ui_font, pos + Vector2(-float(lbl.length()) * 3.3, 4.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, txt_c)


func _brighten(col: Color, mult: float, alpha: float) -> Color:
	return Color(col.r * mult, col.g * mult, col.b * mult, alpha)


func _draw_note_prism(dir_name: String, pos: Vector2, col: Color, alpha: float, scale_f: float) -> void:
	var vertical_arm: bool = (dir_name == "UP" or dir_name == "DOWN")
	var outer_sz: Vector2 = (Vector2(26.0, 15.0) if vertical_arm else Vector2(15.0, 26.0)) * scale_f
	var inner_sz: Vector2 = (Vector2(19.0, 10.0) if vertical_arm else Vector2(10.0, 19.0)) * scale_f
	var hot_sz: Vector2 = (Vector2(13.0, 5.0) if vertical_arm else Vector2(5.0, 13.0)) * scale_f
	var glow_col: Color = _brighten(col, 1.35, alpha * 0.50)
	var core_col: Color = _brighten(col, 1.45, alpha)
	var white_col: Color = Color(1.45, 1.50, 1.50, alpha)
	draw_rect(Rect2(pos - outer_sz * 0.5, outer_sz), glow_col, true)
	draw_rect(Rect2(pos - inner_sz * 0.5, inner_sz), core_col, true)
	draw_rect(Rect2(pos - hot_sz * 0.5, hot_sz), white_col, true)


func _draw_diamond(pos: Vector2, radius: float, fill_col: Color, rim_col: Color, alpha: float) -> void:
	var pts: PackedVector2Array = PackedVector2Array([
		pos + Vector2(0.0, -radius),
		pos + Vector2(radius, 0.0),
		pos + Vector2(0.0, radius),
		pos + Vector2(-radius, 0.0),
	])
	var fc: Color = fill_col
	fc.a = alpha * 0.85
	var rc: Color = rim_col
	rc.a = alpha
	draw_colored_polygon(pts, fc)
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), rc, 2.0, true)


func _draw_core_turret(center: Vector2) -> void:
	var dir_vec: Vector2 = Vector2(sin(_turret_angle), -cos(_turret_angle))
	var recoil_offset: Vector2 = -dir_vec * (_recoil_amount * 6.0)
	var c: Vector2 = center + recoil_offset

	var scale_pulse: float = 1.0 + bass_energy * 0.09
	var outer_r: float = CORE_HALF * scale_pulse

	# Outer reactor halo
	var halo_col: Color = COLOR_DAMAGE if _damage_flash > 0.25 else Color("#00F0FF")
	halo_col.a = 0.20 + bass_energy * 0.22 + _damage_flash * 0.45
	draw_rect(Rect2(c - Vector2(outer_r + 6.0, outer_r + 6.0), Vector2((outer_r + 6.0) * 2.0, (outer_r + 6.0) * 2.0)), halo_col, false, 6.0)

	# Main square chassis (matches middle block in layout-reference.png)
	draw_rect(Rect2(c - Vector2(CORE_HALF, CORE_HALF), Vector2(CORE_HALF * 2.0, CORE_HALF * 2.0)), Color("#080D1F"), true)
	var frame_col: Color = COLOR_DAMAGE.lerp(COLOR_ACTIVE_BORDER, 1.0 - _damage_flash)
	draw_rect(Rect2(c - Vector2(CORE_HALF, CORE_HALF), Vector2(CORE_HALF * 2.0, CORE_HALF * 2.0)), frame_col, false, 3.5)

	# Shield HP perimeter arc inside core
	var hp_col: Color = Color("#00F0FF") if hp_ratio > 0.35 else COLOR_DAMAGE
	draw_arc(c, CORE_HALF - 10.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(hp_ratio, 0.0, 1.0), 40, hp_col, 3.0, true)

	# Rotating inner turret visor & 4 barrel emitters pointing along _turret_angle
	var perp: Vector2 = Vector2(-dir_vec.y, dir_vec.x)
	var d_pts: PackedVector2Array = PackedVector2Array([
		c + dir_vec * 20.0,
		c + perp * 16.0,
		c - dir_vec * 14.0,
		c - perp * 16.0,
	])
	draw_colored_polygon(d_pts, Color("#00F0FF") if _damage_flash < 0.2 else COLOR_DAMAGE)
	draw_polyline(PackedVector2Array([d_pts[0], d_pts[1], d_pts[2], d_pts[3], d_pts[0]]), Color("#E8FFFF"), 2.0, true)

	# Front directional muzzle bar with 4 color-coded lane pips
	for lane in range(1, 5):
		var off: float = (float(lane - 1) - 1.5) * 14.0
		var pip_pos: Vector2 = c + dir_vec * (CORE_HALF - 1.0) + perp * off
		draw_circle(pip_pos, 4.0, LANE_COLORS[lane - 1])
		draw_circle(pip_pos, 1.8, Color("#E8FFFF"))


func _draw_lasers() -> void:
	# Continuous burning laser beams for active Long (Hold) notes
	for hb in active_hold_beams:
		var hd: Dictionary = hb as Dictionary
		var h_dir: String = str(hd.get("dir", "UP"))
		var h_lane: int = int(hd.get("lane", 1))
		var hs: Vector2 = _get_muzzle_pos(h_dir, h_lane)
		var he: Vector2 = hd.get("end_pos", hs) as Vector2
		var h_col: Color = LANE_COLORS[clampi(h_lane - 1, 0, 3)]
		var flicker: float = 0.85 + 0.15 * sin(song_time * 42.0)
		var h_glow: Color = h_col
		h_glow.a = 0.48 * flicker
		draw_line(hs, he, h_glow, 18.0 * flicker)
		var h_beam: Color = h_col
		h_beam.a = 0.95
		draw_line(hs, he, h_beam, 7.5)
		draw_line(hs, he, Color("#E8FFFF"), 2.8)
		draw_circle(he, 6.0 * flicker, h_col)
		draw_circle(he, 2.8, Color("#E8FFFF"))

	for l in _lasers:
		var ratio: float = clampf(float(l["life"]) / float(l["max_life"]), 0.0, 1.0)
		var col: Color = l["color"] as Color
		var s: Vector2 = l["start"] as Vector2
		var e: Vector2 = l["end"] as Vector2
		var w: float = float(l["width"])

		var glow: Color = col
		glow.a = ratio * 0.45
		draw_line(s, e, glow, w * 2.8)
		var beam: Color = col
		beam.a = ratio * 0.95
		draw_line(s, e, beam, w)
		var white_core: Color = Color("#E8FFFF")
		white_core.a = ratio
		draw_line(s, e, white_core, maxf(1.5, w * 0.35))


func _draw_fire_particles() -> void:
	for fp in _fire_particles:
		var ratio: float = clampf(float(fp["life"]) / maxf(0.01, float(fp["max_life"])), 0.0, 1.0)
		var pos: Vector2 = fp["pos"] as Vector2
		var base_sz: float = float(fp["size"]) * (0.28 + 0.72 * ratio)
		var tier: int = int(fp.get("tier", 1))
		var edge_col: Color = fp["color"] as Color
		if tier < 3 and ratio < 0.55:
			edge_col = Color("#FF2A14").lerp(edge_col, ratio / 0.55)
		var outer_col: Color = edge_col
		outer_col.a = ratio * 0.42
		var mid_col: Color = edge_col.lerp(Color("#FFD60A"), ratio * 0.55)
		mid_col.a = ratio * 0.82
		var hot_col: Color = Color("#FFFCE6")
		hot_col.a = ratio * 0.90
		draw_circle(pos, base_sz * 1.45, outer_col)
		# Teardrop flame tongue pointing upward
		var pts: PackedVector2Array = PackedVector2Array([
			pos + Vector2(0.0, -base_sz * 1.85),
			pos + Vector2(base_sz * 0.72, 0.0),
			pos + Vector2(0.0, base_sz * 0.78),
			pos + Vector2(-base_sz * 0.72, 0.0),
		])
		draw_colored_polygon(pts, mid_col)
		draw_circle(pos + Vector2(0.0, base_sz * 0.1), base_sz * 0.42, hot_col)


func _draw_streak_fire_backdrop(vp: Vector2) -> void:
	var tier: int = get_streak_tier()
	var flick: float = 1.0 if reduced_motion else (0.86 + 0.14 * sin(_fire_clock * 14.0))
	var glow_h: float = (92.0 + _fire_intensity * 90.0) * flick
	var base_c: Color = Color("#FF5A14") if tier <= 2 else Color("#FF2A85")
	var steps: int = 5
	for s in range(steps):
		var frac: float = float(s) / float(steps)
		var band_h: float = glow_h / float(steps)
		var band_y: float = vp.y - band_h * float(s + 1)
		var col: Color = base_c
		if tier == 1:
			col = Color("#FFB703").lerp(Color("#FF4D1A"), frac)
		elif tier >= 3:
			col = Color("#FF2A85").lerp(Color("#00F0FF"), frac * 0.5)
		col.a = (1.0 - frac) * _fire_intensity * 0.16
		draw_rect(Rect2(Vector2(0.0, band_y), Vector2(vp.x, band_h + 1.0)), col, true)


func _draw_core_fire_aura(center: Vector2, half_size: float) -> void:
	var tier: int = get_streak_tier()
	var outer_c: Color = Color("#FF4D00") if tier <= 2 else Color("#FF2A85")
	var mid_c: Color = Color("#FFD60A") if tier <= 2 else Color("#00F0FF")
	var hot_c: Color = Color("#FFF9DB")
	var flick: float = 1.0 if reduced_motion else (0.82 + 0.18 * sin(_fire_clock * 19.0))
	var aura_col: Color = outer_c
	aura_col.a = (0.24 + _fire_intensity * 0.28) * flick
	var pad: float = 10.0 + _fire_intensity * 10.0
	draw_rect(Rect2(center - Vector2(half_size + pad, half_size + pad), Vector2((half_size + pad) * 2.0, (half_size + pad) * 2.0)), aura_col, false, 10.0 + _fire_intensity * 6.0)

	# Static subtle rim for Reduced Motion; animated flame tongues otherwise
	if reduced_motion:
		return
	var num_tongues: int = 10 + tier * 4
	for i in range(num_tongues):
		var frac: float = float(i) / float(maxi(1, num_tongues - 1))
		var x_off: float = lerpf(-half_size * 0.92, half_size * 0.92, frac)
		var wave: float = sin(_fire_clock * (12.0 + float(i % 4) * 2.7) + float(i) * 1.6)
		var h: float = (18.0 + _fire_intensity * 30.0) * (0.68 + 0.32 * wave)
		var w: float = 8.0 + _fire_intensity * 6.0
		var base_pt: Vector2 = center + Vector2(x_off, -half_size + 4.0)
		var tip_pt: Vector2 = base_pt + Vector2(wave * 7.0, -h)
		var pts_o: PackedVector2Array = PackedVector2Array([
			base_pt + Vector2(-w, 4.0),
			tip_pt,
			base_pt + Vector2(w, 4.0),
		])
		var oc: Color = outer_c
		oc.a = 0.58 * _fire_intensity
		draw_colored_polygon(pts_o, oc)
		var pts_m: PackedVector2Array = PackedVector2Array([
			base_pt + Vector2(-w * 0.58, 3.0),
			base_pt + Vector2(wave * 4.5, -h * 0.68),
			base_pt + Vector2(w * 0.58, 3.0),
		])
		var mc: Color = mid_c
		mc.a = 0.78 * _fire_intensity
		draw_colored_polygon(pts_m, mc)
		var hc: Color = hot_c
		hc.a = 0.85 * _fire_intensity
		draw_circle(base_pt + Vector2(0.0, -h * 0.16), w * 0.28, hc)


func _draw_particles() -> void:
	for p in _particles:
		var ratio: float = clampf(float(p["life"]) / float(p["max_life"]), 0.0, 1.0)
		var col: Color = p["color"] as Color
		col.a = ratio
		var pos: Vector2 = p["pos"] as Vector2
		var sz: float = float(p["size"]) * (0.4 + 0.6 * ratio)
		var rot: float = float(p["rot"])
		var fwd: Vector2 = Vector2(cos(rot), sin(rot)) * sz
		var side: Vector2 = Vector2(-sin(rot), cos(rot)) * (sz * 0.55)
		var poly: PackedVector2Array = PackedVector2Array([
			pos + fwd,
			pos + side,
			pos - fwd,
			pos - side,
		])
		draw_colored_polygon(poly, col)


func _draw_judgements() -> void:
	if _ui_font == null:
		return
	for j in _judgements:
		var ratio: float = clampf(float(j["life"]) / float(j["max_life"]), 0.0, 1.0)
		var col: Color = j["color"] as Color
		col.a = ratio
		var pos: Vector2 = j["pos"] as Vector2
		var txt: String = str(j["text"])
		var approx_w: float = float(txt.length()) * 9.0
		draw_string(_ui_font, pos + Vector2(-approx_w * 0.5, 0.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)


# ------------------------------------------------------------------
# DUAL SHIELD GAMEMODE RENDERING
# ------------------------------------------------------------------

func _draw_dual_shield_arena(center: Vector2) -> void:
	var outer_half: float = SHIELD_OUTER_DIST + 10.0
	var boost: float = clampf(bass_energy, 0.0, 1.0)

	# Subtle 4-direction approach corridors
	for d in DIR_ORDER:
		var dv: Vector2 = _dir_to_vec(d)
		var perp: Vector2 = Vector2(-dv.y, dv.x)
		var p0: Vector2 = center + dv * SHIELD_BOX_HALF - perp * (SHIELD_BAR_LEN * 0.5)
		var p1: Vector2 = center + dv * SHIELD_OUTER_DIST - perp * (SHIELD_BAR_LEN * 0.5)
		var p2: Vector2 = center + dv * SHIELD_OUTER_DIST + perp * (SHIELD_BAR_LEN * 0.5)
		var p3: Vector2 = center + dv * SHIELD_BOX_HALF + perp * (SHIELD_BAR_LEN * 0.5)
		draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3]), Color(0.03, 0.05, 0.14, 0.42))
		var guide_col: Color = Color("#243A6B")
		guide_col.a = 0.42
		draw_line(p0, p1, guide_col, 1.2)
		draw_line(p3, p2, guide_col, 1.2)

	# Outer square arena boundary (mirrors user's uploaded sketch)
	var outer_rect: Rect2 = Rect2(center - Vector2(outer_half, outer_half), Vector2(outer_half * 2.0, outer_half * 2.0))
	var ob_glow: Color = Color("#00C8FF")
	ob_glow.a = 0.18 + boost * 0.14
	draw_rect(outer_rect, ob_glow, false, 8.0)
	draw_rect(outer_rect, Color("#3A588E"), false, 2.8)

	# Incoming Blue & Red note bars
	var safe_app: float = maxf(0.4, approach_time)
	for n_item in shield_notes:
		var nd: Dictionary = n_item as Dictionary
		if str(nd.get("state", "pending")) != "pending":
			continue
		var dt: float = float(nd.get("time", 0.0)) - song_time
		if dt > safe_app or dt < -0.10:
			continue
		var progress: float = clampf(1.0 - (dt / safe_app), 0.0, 1.0)
		var d_name: String = str(nd.get("dir", "UP"))
		var is_red: bool = (str(nd.get("color", "blue")) == "red")
		var col: Color = COLOR_SHIELD_RED if is_red else COLOR_SHIELD_BLUE
		var dv: Vector2 = _dir_to_vec(d_name)
		var perp: Vector2 = Vector2(-dv.y, dv.x)
		var pos: Vector2 = get_shield_note_pos(d_name, progress)
		var half_len: float = SHIELD_BAR_LEN * 0.48
		var a: Vector2 = pos - perp * half_len
		var b: Vector2 = pos + perp * half_len

		var n_glow: Color = _brighten(col, 1.35, 0.52 + progress * 0.22)
		draw_line(a, b, n_glow, 22.0)
		draw_line(a, b, _brighten(col, 1.40, 1.0), 11.0)
		draw_line(a, b, Color(1.45, 1.50, 1.50, 1.0), 3.5)

		# Color-blind friendly shape signifiers: diamond for Blue, double pips for Red
		if is_red:
			draw_circle(pos - perp * 16.0, 3.6, Color("#E8FFFF"))
			draw_circle(pos + perp * 16.0, 3.6, Color("#E8FFFF"))
		else:
			_draw_diamond(pos, 6.0, col, Color("#E8FFFF"), 1.0)

	# Central square Core Box (mirrors inner square in user's sketch — clean, no fire covering box)
	var box_rect: Rect2 = Rect2(center - Vector2(SHIELD_BOX_HALF, SHIELD_BOX_HALF), Vector2(SHIELD_BOX_HALF * 2.0, SHIELD_BOX_HALF * 2.0))
	draw_rect(box_rect, Color("#080D1F"), true)
	var frame_col: Color = COLOR_DAMAGE.lerp(COLOR_ACTIVE_BORDER, 1.0 - _damage_flash)
	draw_rect(box_rect, frame_col, false, 4.0)

	# Inner bass-reactive HP perimeter arc
	var hp_col: Color = Color("#00F0FF") if hp_ratio > 0.35 else COLOR_DAMAGE
	var arc_r: float = (SHIELD_BOX_HALF - 20.0) * (1.0 + boost * 0.06)
	draw_arc(center, arc_r, -PI * 0.5, -PI * 0.5 + TAU * clampf(hp_ratio, 0.0, 1.0), 48, hp_col, 3.2, true)
	var core_glow: Color = Color("#00C8FF").lerp(COLOR_SHIELD_RED, _damage_flash)
	core_glow.a = 0.16 + boost * 0.22
	draw_circle(center, 18.0 + boost * 5.0, core_glow)
	draw_circle(center, 7.0, Color("#E8FFFF"))

	# Draw the two player-controlled Shield Bars (Blue & Red)
	_draw_shield_bar(center, blue_dir, COLOR_SHIELD_BLUE, false)
	_draw_shield_bar(center, red_dir, COLOR_SHIELD_RED, true)


func _draw_shield_bar(center: Vector2, dir_name: String, col: Color, is_red: bool) -> void:
	var dv: Vector2 = _dir_to_vec(dir_name)
	var perp: Vector2 = Vector2(-dv.y, dv.x)
	var bar_dist: float = SHIELD_BOX_HALF + 2.0
	var half_len: float = SHIELD_BAR_LEN * 0.5
	var pos: Vector2 = center + dv * bar_dist
	var a: Vector2 = pos - perp * half_len
	var b: Vector2 = pos + perp * half_len

	var halo: Color = col
	halo.a = 0.44 + bass_energy * 0.20
	draw_line(a, b, halo, 22.0)
	draw_line(a, b, col, 11.0)
	draw_line(a, b, Color("#E8FFFF"), 3.2)

	# White end-cap pips matching user sketch's white corner anchors
	draw_rect(Rect2(a - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), Color("#E8FFFF"), true)
	draw_rect(Rect2(b - Vector2(3.5, 3.5), Vector2(7.0, 7.0)), Color("#E8FFFF"), true)

	if _ui_font != null:
		var lbl: String = "R" if is_red else "B"
		draw_string(_ui_font, pos + dv * (-14.0) + Vector2(-4.0, 5.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
