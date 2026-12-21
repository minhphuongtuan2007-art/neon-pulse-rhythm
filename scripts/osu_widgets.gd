class_name OsuWidgets
extends RefCounted


class BeatEmblemButton extends Button:
	var accent_color: Color = Color("#FF66AA")
	var secondary_color: Color = Color("#00F0FF")
	var title_text: String = "NEON\nPULSE"
	var sub_text: String = "4×4"
	var pulse_amount: float = 0.0
	var reduced_motion: bool = false
	var _orbit_phase: float = 0.0
	var _hovered: bool = false

	func _ready() -> void:
		flat = true
		text = ""
		focus_mode = Control.FOCUS_ALL
		var empty_sb: StyleBoxEmpty = StyleBoxEmpty.new()
		for st in ["normal", "hover", "pressed", "focus", "disabled"]:
			add_theme_stylebox_override(st, empty_sb)
		mouse_entered.connect(func() -> void:
			_hovered = true
			queue_redraw()
		)
		mouse_exited.connect(func() -> void:
			_hovered = false
			queue_redraw()
		)
		focus_entered.connect(queue_redraw)
		focus_exited.connect(queue_redraw)

	func set_pulse(val: float) -> void:
		var clamped: float = clampf(val, 0.0, 1.0)
		if absf(clamped - pulse_amount) > 0.01:
			pulse_amount = clamped
			queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		if not reduced_motion:
			_orbit_phase = fmod(_orbit_phase + delta * (0.45 + pulse_amount * 0.9), TAU)
			queue_redraw()

	func _draw() -> void:
		var sz: Vector2 = size
		var c: Vector2 = sz * 0.5
		var base_r: float = minf(sz.x, sz.y) * 0.44
		var p_boost: float = 0.0 if reduced_motion else (pulse_amount * 6.0)
		var hover_boost: float = 4.0 if (_hovered or has_focus()) else 0.0
		var r: float = minf(minf(sz.x, sz.y) * 0.48, base_r + p_boost + hover_boost)

		# Outer ambient glow ring
		var glow_col: Color = accent_color
		glow_col.a = 0.22 + pulse_amount * 0.25 + (0.14 if has_focus() else 0.0)
		draw_circle(c, r + 5.0, glow_col)

		# Deep obsidian fill
		draw_circle(c, r, Color("#0E1328"))

		# Focus ring (distinct high-contrast cyan+white)
		if has_focus():
			draw_arc(c, r + 3.0, 0.0, TAU, 64, Color("#00F0FF"), 3.5, true)
			draw_arc(c, r + 1.0, 0.0, TAU, 64, Color("#FFFFFF"), 1.2, true)
		else:
			draw_arc(c, r, 0.0, TAU, 64, accent_color, 4.0, true)

		# Inner rotating orbital arc segments
		var inner_r: float = r * 0.84
		for i in range(3):
			var a0: float = _orbit_phase + float(i) * (TAU / 3.0)
			var arc_col: Color = secondary_color if i % 2 == 0 else accent_color
			arc_col.a = 0.78
			draw_arc(c, inner_r, a0, a0 + 1.25, 24, arc_col, 3.0, true)

		# Center crisp label
		var font: Font = ThemeDB.fallback_font
		if font == null:
			return
		var lines: PackedStringArray = title_text.split("\n")
		var main_fs: int = maxi(14, int(roundf(r * 0.24)))
		var line_h: float = float(main_fs) * 1.15
		var start_y: float = c.y - (float(lines.size() - 1) * line_h * 0.5) + float(main_fs) * 0.25
		if sub_text != "":
			start_y -= float(main_fs) * 0.22
		for idx in range(lines.size()):
			var ln: String = lines[idx]
			var tw: float = font.get_string_size(ln, HORIZONTAL_ALIGNMENT_LEFT, -1, main_fs).x
			draw_string(font, Vector2(c.x - tw * 0.5, start_y + float(idx) * line_h), ln, HORIZONTAL_ALIGNMENT_LEFT, -1, main_fs, Color("#F5F7FF"))
		if sub_text != "":
			var sub_fs: int = maxi(11, int(roundf(r * 0.14)))
			var sw: float = font.get_string_size(sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x
			draw_string(font, Vector2(c.x - sw * 0.5, start_y + float(lines.size()) * line_h + 2.0), sub_text, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs, secondary_color)


class RadialProgressRing extends Control:
	var ratio: float = 0.0

	func _ready() -> void:
		custom_minimum_size = Vector2(44.0, 44.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_ratio(new_ratio: float) -> void:
		var clamped: float = clampf(new_ratio, 0.0, 1.0)
		if absf(clamped - ratio) >= 0.002 or (clamped == 0.0 and ratio != 0.0) or (clamped == 1.0 and ratio != 1.0):
			ratio = clamped
			queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.42
		draw_circle(c, r, Color(0.06, 0.08, 0.18, 0.85))
		draw_arc(c, r, 0.0, TAU, 40, Color("#1E2642"), 4.5, true)
		if ratio > 0.001:
			var end_ang: float = -PI * 0.5 + TAU * ratio
			var arc_col: Color = Color("#FF66AA").lerp(Color("#00F0FF"), ratio)
			draw_arc(c, r, -PI * 0.5, end_ang, 40, arc_col, 4.5, true)
		draw_circle(c, 3.5, Color("#F5F7FF"))


class RankEmblem extends Control:
	var rank_letter: String = "S"
	var subtitle: String = "CLEAR"
	var accent_color: Color = Color("#00F0FF")

	func _ready() -> void:
		custom_minimum_size = Vector2(248.0, 248.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_rank(letter: String, sub: String) -> void:
		rank_letter = letter
		subtitle = sub
		match letter:
			"SS":
				accent_color = Color("#FFD60A")
			"S":
				accent_color = Color("#00F0FF")
			"A":
				accent_color = Color("#00F5A0")
			"B":
				accent_color = Color("#B026FF")
			"C":
				accent_color = Color("#FF66AA")
			"D":
				accent_color = Color("#FF9F1C")
			_:
				accent_color = Color("#FF2E63")
		queue_redraw()

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var r: float = minf(size.x, size.y) * 0.44
		var halo: Color = accent_color
		halo.a = 0.24
		draw_circle(c, r + 8.0, halo)
		draw_circle(c, r, Color("#0D1328"))
		draw_arc(c, r, 0.0, TAU, 64, accent_color, 6.0, true)
		draw_arc(c, r * 0.85, 0.0, TAU, 64, Color(accent_color.r, accent_color.g, accent_color.b, 0.45), 2.0, true)

		var font: Font = ThemeDB.fallback_font
		if font == null:
			return
		var fs: int = 86 if rank_letter.length() == 1 else 68
		var lw: float = font.get_string_size(rank_letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, Vector2(c.x - lw * 0.5, c.y + float(fs) * 0.24), rank_letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, accent_color)
		var sub_fs: int = 13
		var sw: float = font.get_string_size(subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs).x
		draw_string(font, Vector2(c.x - sw * 0.5, c.y + r * 0.56), subtitle, HORIZONTAL_ALIGNMENT_LEFT, -1, sub_fs, Color("#F5F7FF"))


class LiveKeyOverlay extends VBoxContainer:
	var _mode: String = "shooter"
	var _shooter_tiles: Array[Dictionary] = []
	var _shield_blue_card: Dictionary = {}
	var _shield_red_card: Dictionary = {}
	var _counts: Dictionary = {
		"k1": 0, "k2": 0, "k3": 0, "k4": 0,
		"blue": 0, "red": 0,
	}

	func _init() -> void:
		add_theme_constant_override("separation", 8)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_build_tiles()

	func _make_tile(key_txt: String, accent: Color) -> Dictionary:
		var panel: PanelContainer = PanelContainer.new()
		panel.custom_minimum_size = Vector2(60.0, 48.0)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel", _tile_style(accent, false))
		var vb: VBoxContainer = VBoxContainer.new()
		vb.add_theme_constant_override("separation", 0)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(vb)

		var k_lbl: Label = Label.new()
		k_lbl.text = key_txt
		k_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		k_lbl.add_theme_font_size_override("font_size", 14)
		k_lbl.add_theme_color_override("font_color", accent)
		vb.add_child(k_lbl)

		var c_lbl: Label = Label.new()
		c_lbl.text = "0"
		c_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c_lbl.add_theme_font_size_override("font_size", 11)
		c_lbl.add_theme_color_override("font_color", Color("#A7B4D6"))
		vb.add_child(c_lbl)

		return {"panel": panel, "key_lbl": k_lbl, "cnt_lbl": c_lbl, "accent": accent}

	func _tile_style(accent: Color, active: bool) -> StyleBoxFlat:
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.bg_color = accent if active else Color(0.06, 0.08, 0.17, 0.86)
		sb.border_color = Color("#FFFFFF") if active else Color(accent.r, accent.g, accent.b, 0.72)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(8)
		sb.content_margin_left = 4.0
		sb.content_margin_right = 4.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		return sb

	func _build_tiles() -> void:
		for c in get_children():
			c.queue_free()
		_shooter_tiles.clear()

		var accents: Array[Color] = [
			Color("#00F0FF"), Color("#00F0FF"),
			Color("#FF66AA"), Color("#FF66AA"),
		]
		for i in range(4):
			var tile: Dictionary = _make_tile(str(i + 1), accents[i])
			add_child(tile["panel"] as PanelContainer)
			_shooter_tiles.append(tile)

		_shield_blue_card = _make_tile("B • UP", Color("#00C8FF"))
		(_shield_blue_card["panel"] as PanelContainer).custom_minimum_size = Vector2(68.0, 62.0)
		add_child(_shield_blue_card["panel"] as PanelContainer)

		_shield_red_card = _make_tile("R • RT", Color("#FF2E63"))
		(_shield_red_card["panel"] as PanelContainer).custom_minimum_size = Vector2(68.0, 62.0)
		add_child(_shield_red_card["panel"] as PanelContainer)

		set_mode(_mode)

	func set_mode(mode: String) -> void:
		_mode = "dual_shield" if mode == "dual_shield" else "shooter"
		var is_s: bool = (_mode == "shooter")
		for t in _shooter_tiles:
			(t["panel"] as PanelContainer).visible = is_s
		(_shield_blue_card["panel"] as PanelContainer).visible = not is_s
		(_shield_red_card["panel"] as PanelContainer).visible = not is_s

	func set_key_labels(labels: Array[String]) -> void:
		for i in range(mini(4, labels.size())):
			var lbl: Label = _shooter_tiles[i]["key_lbl"] as Label
			lbl.text = labels[i].substr(0, 3)

	func set_lane_state(lane: int, active: bool, count_hit: bool = false) -> void:
		var idx: int = clampi(lane - 1, 0, 3)
		var tile: Dictionary = _shooter_tiles[idx]
		var accent: Color = tile["accent"] as Color
		(tile["panel"] as PanelContainer).add_theme_stylebox_override("panel", _tile_style(accent, active))
		(tile["key_lbl"] as Label).add_theme_color_override("font_color", Color("#0A0D1A") if active else accent)
		(tile["cnt_lbl"] as Label).add_theme_color_override("font_color", Color("#0A0D1A") if active else Color("#A7B4D6"))
		if count_hit:
			var ck: String = "k" + str(lane)
			_counts[ck] = int(_counts.get(ck, 0)) + 1
			(tile["cnt_lbl"] as Label).text = str(_counts[ck])

	func set_shield_state(is_red: bool, dir_name: String, count_move: bool = false) -> void:
		var card: Dictionary = _shield_red_card if is_red else _shield_blue_card
		var short_d: String = "UP" if dir_name == "UP" else ("DN" if dir_name == "DOWN" else ("LT" if dir_name == "LEFT" else "RT"))
		(card["key_lbl"] as Label).text = ("%s·%s" % ["R" if is_red else "B", short_d])
		if count_move:
			var ck: String = "red" if is_red else "blue"
			_counts[ck] = int(_counts.get(ck, 0)) + 1
			(card["cnt_lbl"] as Label).text = str(_counts[ck])

	func reset_counts() -> void:
		_counts = {"k1": 0, "k2": 0, "k3": 0, "k4": 0, "blue": 0, "red": 0}
		for i in range(4):
			set_lane_state(i + 1, false, false)
			(_shooter_tiles[i]["cnt_lbl"] as Label).text = "0"
		(_shield_blue_card["cnt_lbl"] as Label).text = "0"
		(_shield_red_card["cnt_lbl"] as Label).text = "0"
		set_shield_state(false, "UP", false)
		set_shield_state(true, "RIGHT", false)
