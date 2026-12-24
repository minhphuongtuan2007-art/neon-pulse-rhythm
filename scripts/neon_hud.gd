class_name NeonHUD
extends CanvasLayer

signal play_requested()
signal song_select_requested()
signal main_menu_returned()
signal load_mp3_requested()
signal track_selected(track_id: String)
signal track_delete_requested(track_id: String)
signal mode_changed(mode: String)
signal difficulty_changed(difficulty: String)
signal bpm_changed(bpm: float)
signal music_volume_changed(linear: float)
signal sfx_volume_changed(linear: float)
signal note_volume_changed(linear: float)
signal mute_toggled()
signal reduced_motion_changed(enabled: bool)
signal show_lyrics_changed(enabled: bool)
signal no_fail_changed(enabled: bool)
signal relax_empty_changed(enabled: bool)
signal speed_scale_changed(scale: float)
signal offset_step_requested(delta_sec: float)
signal resume_requested()
signal restart_requested()
signal title_requested()
signal quit_requested()
signal keybind_changed(action: String, keycode: int)
signal keybinds_preset_requested(preset_name: String)
signal keybinds_reset_requested()
signal desktop_shortcut_requested()

const COL_PINK: Color = NeonTheme.COL_PINK
const COL_CYAN: Color = NeonTheme.COL_CYAN
const COL_MAGENTA: Color = NeonTheme.COL_PINK
const COL_AMBER: Color = NeonTheme.COL_AMBER
const COL_VIOLET: Color = NeonTheme.COL_VIOLET
const COL_EMERALD: Color = NeonTheme.COL_EMERALD
const COL_MINT: Color = NeonTheme.COL_EMERALD
const COL_CRIMSON: Color = NeonTheme.COL_CRIMSON
const COL_WHITE: Color = NeonTheme.COL_WHITE
const COL_MUTED: Color = NeonTheme.COL_TEXT_MUTED

# Root & Screen Stack
var _ui_root: Control
var _backdrop: ColorRect
var _safe_margin: MarginContainer
var _main_menu_screen: Control
var _song_select_screen: Control
var _gameplay_hud: Control
var _pause_panel: Control
var _results_panel: Control
var _settings_panel: Control
var _countdown_label: Label

var _screen_stack: Array[Control] = []
var _focus_history: Array[Control] = []
var _screen_default_focus: Dictionary = {}

# State mirrors
var _current_mode: String = "shooter"
var _current_difficulty: String = "easy"
var _reduced_motion: bool = false
var _no_fail: bool = false
var _relax_empty: bool = false
var _speed_scale: float = 1.0
var _track_entries: Array = []
var _selected_track_id: String = "demo"
var _last_binds: Dictionary = {}
var _active_keybind_tab: String = "shooter"
var _listening_action: String = ""
var _tap_times: Array[float] = []
var _last_combo_seen: int = 0
var _combo_tween: Tween = null
var _offset_toast_timer: float = 0.0
var _ticker_accum: float = 0.0

# Screen 1 — Main Menu widgets
var _ticker_track_lbl: Label
var _ticker_clock_lbl: Label
var _mute_btn: Button
var _main_emblem: OsuWidgets.BeatEmblemButton
var _menu_play_btn: Button

# Screen 2 — Song Select widgets
var _ss_title_lbl: Label
var _ss_source_badge: Label
var _mode_buttons: Dictionary = {}
var _bpm_spin: SpinBox
var _mod_nofail_btn: Button
var _mod_relax_btn: Button
var _mod_speed_btn: Button
var _badge_len: Label
var _badge_notes: Label
var _badge_nps: Label
var _badge_stars: Label
var _status_label: Label
var _lb_scope_badge: Label
var _lb_list: VBoxContainer
var _carousel_scroll: ScrollContainer
var _carousel_list: VBoxContainer
var _ss_play_emblem: OsuWidgets.BeatEmblemButton
var _ss_active_focus_btn: Control = null

# Screen 3 — Gameplay HUD widgets
var _hp_bar: ProgressBar
var _hp_label: Label
var _hp_crit_badge: Label
var _hud_context_lbl: Label
var _score_label: Label
var _acc_label: Label
var _rank_badge: Label
var _progress_ring: OsuWidgets.RadialProgressRing
var _offset_toast: Label
var _combo_box: HBoxContainer
var _combo_label: Label
var _mult_label: Label
var _streak_badge: Label
var _key_overlay: OsuWidgets.LiveKeyOverlay

# Screen 4 — Slide-Out Settings Drawer widgets
var _drawer_panel: PanelContainer
var _music_slider: HSlider
var _music_val_lbl: Label
var _sfx_slider: HSlider
var _sfx_val_lbl: Label
var _note_slider: HSlider
var _note_val_lbl: Label
var _settings_offset_lbl: Label
var _reduced_motion_check: CheckButton
var _show_lyrics_check: CheckButton
var _set_nofail_check: CheckButton
var _set_relax_check: CheckButton
var _speed_btns: Dictionary = {}
var _keybind_hint_label: Label
var _keybind_tab_shooter_btn: Button
var _keybind_tab_shield_btn: Button
var _keybind_preset_row: Control
var _keybind_grid_shooter: Control
var _keybind_grid_shield: Control
var _keybind_buttons: Dictionary = {}
var _desktop_shortcut_btn: Button
var _settings_back_btn: Button

# Screen 5 — Pause & Results widgets
var _pause_context_lbl: Label
var _pause_resume_btn: Button
var _res_title_lbl: Label
var _res_mode_badge: Label
var _res_outcome_badge: Label
var _res_score_val: Label
var _res_new_record_badge: Label
var _res_judgements: Dictionary = {}
var _res_combo_val: Label
var _res_fc_badge: Label
var _res_acc_val: Label
var _res_emblem: OsuWidgets.RankEmblem
var _res_back_btn: Button


func _ready() -> void:
	_build_ui()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area.call_deferred()
	show_title()


func _process(delta: float) -> void:
	if _offset_toast_timer > 0.0:
		_offset_toast_timer = maxf(0.0, _offset_toast_timer - delta)
		if _offset_toast != null:
			_offset_toast.visible = _offset_toast_timer > 0.0
			_offset_toast.modulate.a = clampf(_offset_toast_timer / 0.4, 0.0, 1.0)

	# Update ticker clock/FPS once per second while Main Menu is visible
	if _main_menu_screen != null and _main_menu_screen.visible and _ticker_clock_lbl != null:
		_ticker_accum += delta
		if _ticker_accum >= 0.5:
			_ticker_accum = 0.0
			var tm: Dictionary = Time.get_time_dict_from_system()
			_ticker_clock_lbl.text = "%02d:%02d  ·  %d FPS" % [int(tm["hour"]), int(tm["minute"]), Engine.get_frames_per_second()]


func _apply_safe_area() -> void:
	if _safe_margin == null or get_viewport() == null:
		return
	var pad_l: int = 12
	var pad_t: int = 10
	var pad_r: int = 12
	var pad_b: int = 10
	if OS.has_feature("mobile"):
		var win: Rect2 = Rect2(DisplayServer.window_get_position(), DisplayServer.window_get_size())
		var safe: Rect2 = Rect2(DisplayServer.get_display_safe_area())
		var ui_size: Vector2 = get_viewport().get_visible_rect().size
		if win.has_area() and ui_size.x > 0.0 and ui_size.y > 0.0:
			var inner: Rect2 = safe.intersection(win)
			if inner.has_area():
				var units: Vector2 = ui_size / win.size
				pad_l = maxi(pad_l, ceili((inner.position.x - win.position.x) * units.x))
				pad_t = maxi(pad_t, ceili((inner.position.y - win.position.y) * units.y))
				pad_r = maxi(pad_r, ceili((win.end.x - inner.end.x) * units.x))
				pad_b = maxi(pad_b, ceili((win.end.y - inner.end.y) * units.y))
	_safe_margin.add_theme_constant_override("margin_left", pad_l)
	_safe_margin.add_theme_constant_override("margin_top", pad_t)
	_safe_margin.add_theme_constant_override("margin_right", pad_r)
	_safe_margin.add_theme_constant_override("margin_bottom", pad_b)


# ------------------------------------------------------------------
# SCREEN STACK & MODAL FOCUS MANAGEMENT
# ------------------------------------------------------------------

func _set_screen_interactive(screen: Control, interactive: bool) -> void:
	if screen == null:
		return
	screen.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if interactive else Control.FOCUS_BEHAVIOR_DISABLED
	screen.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_INHERITED if interactive else Control.MOUSE_BEHAVIOR_DISABLED


func _focus_control(ctrl: Control) -> void:
	if ctrl != null and is_instance_valid(ctrl) and ctrl.is_visible_in_tree():
		ctrl.grab_focus()


func _update_backdrop() -> void:
	if _backdrop == null:
		return
	var dim: bool = false
	for s in _screen_stack:
		if s != _gameplay_hud:
			dim = true
			break
	_backdrop.visible = dim


func _animate_in(screen: Control) -> void:
	if screen == null or _reduced_motion:
		if screen != null:
			screen.modulate.a = 1.0
		return
	screen.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(screen, "modulate:a", 1.0, 0.14)


func replace_screen(screen: Control, focus_target: Control = null) -> void:
	_cancel_listening()
	for s in [_main_menu_screen, _song_select_screen, _gameplay_hud, _pause_panel, _results_panel, _settings_panel]:
		if s != null:
			s.visible = false
			_set_screen_interactive(s, false)
	_screen_stack.clear()
	_focus_history.clear()

	if screen != null:
		screen.visible = true
		_set_screen_interactive(screen, true)
		_screen_stack.append(screen)
		_animate_in(screen)
		var target: Control = focus_target if focus_target != null else (_screen_default_focus.get(screen, null) as Control)
		if target != null:
			_focus_control.call_deferred(target)
		elif get_viewport() != null:
			get_viewport().gui_release_focus()
	_update_backdrop()


func push_screen(screen: Control, focus_target: Control = null) -> void:
	_cancel_listening()
	if not _screen_stack.is_empty():
		var top: Control = _screen_stack[_screen_stack.size() - 1]
		var prev_focus: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
		_focus_history.append(prev_focus)
		_set_screen_interactive(top, false)
		if top != _gameplay_hud:
			top.visible = true # keep dimly visible behind modal drawer/pause
	screen.visible = true
	_set_screen_interactive(screen, true)
	_screen_stack.append(screen)
	_animate_in(screen)
	var target: Control = focus_target if focus_target != null else (_screen_default_focus.get(screen, null) as Control)
	if target != null:
		_focus_control.call_deferred(target)
	_update_backdrop()


func pop_screen() -> void:
	_cancel_listening()
	if _screen_stack.size() <= 1:
		return
	var closing: Control = _screen_stack.pop_back() as Control
	closing.visible = false
	_set_screen_interactive(closing, false)

	var prev_focus: Control = _focus_history.pop_back() as Control if not _focus_history.is_empty() else null
	var revealed: Control = _screen_stack[_screen_stack.size() - 1]
	revealed.visible = true
	_set_screen_interactive(revealed, true)
	if prev_focus != null and is_instance_valid(prev_focus) and prev_focus.is_inside_tree() and prev_focus.is_visible_in_tree():
		_focus_control.call_deferred(prev_focus)
	else:
		var def_t: Control = _screen_default_focus.get(revealed, null) as Control
		if def_t != null:
			_focus_control.call_deferred(def_t)
	_update_backdrop()


# ------------------------------------------------------------------
# UI BUILD
# ------------------------------------------------------------------

func _make_badge_lbl(text: String, accent: Color, font_sz: int = 11) -> Label:
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", COL_WHITE)
	lbl.add_theme_stylebox_override("normal", NeonTheme.make_badge_style(accent, 0.24))
	return lbl


func _build_ui() -> void:
	_ui_root = Control.new()
	_ui_root.name = "UIRoot"
	_ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.theme = NeonTheme.build_theme()
	add_child(_ui_root)

	_backdrop = ColorRect.new()
	_backdrop.name = "BackdropScrim"
	_backdrop.color = Color(0.02, 0.03, 0.08, 0.68)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_backdrop)

	_safe_margin = MarginContainer.new()
	_safe_margin.name = "SafeMargin"
	_safe_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_safe_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_root.add_child(_safe_margin)

	var host: Control = Control.new()
	host.name = "ScreenHost"
	host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_safe_margin.add_child(host)

	_build_main_menu(host)
	_build_song_select(host)
	_build_gameplay_hud(host)
	_build_countdown(host)
	_build_pause_panel(host)
	_build_results_panel(host)
	_build_settings_drawer(host)


# ==================================================================
# SCREEN 1 — osu! MAIN MENU (LANDING)
# ==================================================================

func _build_main_menu(parent: Control) -> void:
	_main_menu_screen = Control.new()
	_main_menu_screen.name = "MainMenuScreen"
	_main_menu_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_main_menu_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_main_menu_screen)

	# Top Ticker Bar (44px)
	var ticker: PanelContainer = PanelContainer.new()
	ticker.set_anchors_preset(Control.PRESET_TOP_WIDE)
	ticker.custom_minimum_size = Vector2(0.0, 44.0)
	ticker.add_theme_stylebox_override("panel", NeonTheme.make_card_style(Color(COL_PINK.r, COL_PINK.g, COL_PINK.b, 0.55), 0.90, 14.0, 5.0))
	_main_menu_screen.add_child(ticker)

	var th: HBoxContainer = HBoxContainer.new()
	th.add_theme_constant_override("separation", 12)
	ticker.add_child(th)

	_ticker_track_lbl = Label.new()
	_ticker_track_lbl.text = "♪  NOW PLAYING: Neon Drive (Demo) — 128 BPM"
	_ticker_track_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ticker_track_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_ticker_track_lbl.add_theme_font_size_override("font_size", 13)
	_ticker_track_lbl.add_theme_color_override("font_color", COL_CYAN)
	th.add_child(_ticker_track_lbl)

	_ticker_clock_lbl = Label.new()
	_ticker_clock_lbl.text = "12:00  ·  60 FPS"
	_ticker_clock_lbl.add_theme_font_size_override("font_size", 12)
	_ticker_clock_lbl.add_theme_color_override("font_color", COL_MUTED)
	th.add_child(_ticker_clock_lbl)

	_mute_btn = Button.new()
	_mute_btn.text = "♪ ON"
	_mute_btn.custom_minimum_size = Vector2(68.0, 28.0)
	NeonTheme.style_accent_button(_mute_btn, COL_CYAN, false, 6)
	_mute_btn.pressed.connect(func() -> void: mute_toggled.emit())
	th.add_child(_mute_btn)

	var top_set_btn: Button = Button.new()
	top_set_btn.text = "⚙"
	top_set_btn.custom_minimum_size = Vector2(36.0, 28.0)
	NeonTheme.style_accent_button(top_set_btn, COL_VIOLET, false, 6)
	top_set_btn.pressed.connect(func() -> void: open_keybinds())
	th.add_child(top_set_btn)

	# Center Stage: Pulsing Emblem + Docked Pill Stack
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 48.0
	center.offset_bottom = -32.0
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_main_menu_screen.add_child(center)

	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 34)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_child(row)

	_main_emblem = OsuWidgets.BeatEmblemButton.new()
	_main_emblem.name = "MainEmblem"
	_main_emblem.custom_minimum_size = Vector2(260.0, 260.0)
	_main_emblem.accent_color = COL_PINK
	_main_emblem.secondary_color = COL_CYAN
	_main_emblem.title_text = "PULSE\nBREAK"
	_main_emblem.sub_text = "4  ·  CLICK TO PLAY"
	_main_emblem.pressed.connect(func() -> void:
		show_song_select()
		song_select_requested.emit()
	)
	row.add_child(_main_emblem)

	var pills: VBoxContainer = VBoxContainer.new()
	pills.custom_minimum_size = Vector2(310.0, 0.0)
	pills.alignment = BoxContainer.ALIGNMENT_CENTER
	pills.add_theme_constant_override("separation", 12)
	row.add_child(pills)

	_menu_play_btn = Button.new()
	_menu_play_btn.name = "MenuPlayButton"
	_menu_play_btn.text = "▶   PLAY"
	_menu_play_btn.custom_minimum_size = Vector2(310.0, 58.0)
	_menu_play_btn.add_theme_font_size_override("font_size", 22)
	NeonTheme.style_accent_button(_menu_play_btn, COL_PINK, true, 14)
	_menu_play_btn.pressed.connect(func() -> void:
		show_song_select()
		song_select_requested.emit()
	)
	pills.add_child(_menu_play_btn)

	var load_btn: Button = Button.new()
	load_btn.text = "＋   LOAD .MP3"
	load_btn.custom_minimum_size = Vector2(310.0, 50.0)
	load_btn.add_theme_font_size_override("font_size", 17)
	NeonTheme.style_accent_button(load_btn, COL_CYAN, false, 14)
	load_btn.pressed.connect(func() -> void: load_mp3_requested.emit())
	pills.add_child(load_btn)

	var set_btn: Button = Button.new()
	set_btn.text = "⚙   SETTINGS & KEYS"
	set_btn.custom_minimum_size = Vector2(310.0, 50.0)
	set_btn.add_theme_font_size_override("font_size", 16)
	NeonTheme.style_accent_button(set_btn, COL_VIOLET, false, 14)
	set_btn.pressed.connect(func() -> void: open_keybinds())
	pills.add_child(set_btn)

	var quit_btn: Button = Button.new()
	quit_btn.text = "✕   QUIT"
	quit_btn.custom_minimum_size = Vector2(310.0, 44.0)
	quit_btn.add_theme_font_size_override("font_size", 15)
	NeonTheme.style_accent_button(quit_btn, COL_CRIMSON, false, 14)
	quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	pills.add_child(quit_btn)

	# Bottom hint bar
	var hint: Label = Label.new()
	hint.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.custom_minimum_size = Vector2(0.0, 26.0)
	hint.text = "DRAG & DROP .MP3 ANYWHERE   ·   ENTER TO PLAY   ·   ESC SETTINGS"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", COL_MUTED)
	_main_menu_screen.add_child(hint)

	_screen_default_focus[_main_menu_screen] = _menu_play_btn


# ==================================================================
# SCREEN 2 — osu! SONG SELECT CAROUSEL
# ==================================================================

func _build_song_select(parent: Control) -> void:
	_song_select_screen = Control.new()
	_song_select_screen.name = "SongSelectScreen"
	_song_select_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_song_select_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_song_select_screen)

	# Main split body above 64px footer
	var body: HBoxContainer = HBoxContainer.new()
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.offset_bottom = -70.0
	body.add_theme_constant_override("separation", 18)
	_song_select_screen.add_child(body)

	# Left Column: Info Banner + Personal Best Leaderboard
	var left_col: VBoxContainer = VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.size_flags_stretch_ratio = 0.44
	left_col.add_theme_constant_override("separation", 12)
	body.add_child(left_col)

	var info_card: PanelContainer = PanelContainer.new()
	info_card.add_theme_stylebox_override("panel", NeonTheme.make_osu_banner_style(COL_PINK, 0.94, 16.0, 12.0))
	left_col.add_child(info_card)

	var iv: VBoxContainer = VBoxContainer.new()
	iv.add_theme_constant_override("separation", 8)
	info_card.add_child(iv)

	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	iv.add_child(title_row)

	_ss_title_lbl = Label.new()
	_ss_title_lbl.text = "NEON DRIVE (DEMO)"
	_ss_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ss_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_ss_title_lbl.add_theme_font_size_override("font_size", 22)
	_ss_title_lbl.add_theme_color_override("font_color", COL_WHITE)
	title_row.add_child(_ss_title_lbl)

	_ss_source_badge = _make_badge_lbl("DEMO", COL_EMERALD)
	title_row.add_child(_ss_source_badge)

	# Mode switcher
	var mode_row: HBoxContainer = HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 8)
	iv.add_child(mode_row)
	for m_item in [["shooter", "◎ 4×4 SHOOTER", COL_CYAN], ["dual_shield", "⛨ DUAL SHIELD", COL_PINK]]:
		var ma: Array = m_item as Array
		var m_id: String = str(ma[0])
		var mbtn: Button = Button.new()
		mbtn.text = str(ma[1])
		mbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mbtn.custom_minimum_size = Vector2(0.0, 34.0)
		var cap_m: String = m_id
		mbtn.pressed.connect(func() -> void:
			set_selected_mode(cap_m)
			mode_changed.emit(cap_m)
		)
		mode_row.add_child(mbtn)
		_mode_buttons[m_id] = mbtn

	# BPM override + Tap BPM
	var bpm_row: HBoxContainer = HBoxContainer.new()
	bpm_row.add_theme_constant_override("separation", 8)
	iv.add_child(bpm_row)

	var b_lbl: Label = Label.new()
	b_lbl.text = "BPM:"
	b_lbl.add_theme_font_size_override("font_size", 12)
	b_lbl.add_theme_color_override("font_color", COL_MUTED)
	bpm_row.add_child(b_lbl)

	_bpm_spin = SpinBox.new()
	_bpm_spin.min_value = 60.0
	_bpm_spin.max_value = 220.0
	_bpm_spin.step = 1.0
	_bpm_spin.value = 128.0
	_bpm_spin.custom_minimum_size = Vector2(82.0, 30.0)
	_bpm_spin.value_changed.connect(func(v: float) -> void: bpm_changed.emit(v))
	bpm_row.add_child(_bpm_spin)

	var tap_btn: Button = Button.new()
	tap_btn.text = "TAP BPM"
	tap_btn.custom_minimum_size = Vector2(86.0, 30.0)
	NeonTheme.style_accent_button(tap_btn, COL_VIOLET, false, 7)
	tap_btn.pressed.connect(_on_tap_bpm)
	bpm_row.add_child(tap_btn)

	# Quick Assist / Mods row
	var mods_row: HBoxContainer = HBoxContainer.new()
	mods_row.add_theme_constant_override("separation", 6)
	iv.add_child(mods_row)

	_mod_nofail_btn = Button.new()
	_mod_nofail_btn.text = "NO-FAIL"
	_mod_nofail_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mod_nofail_btn.custom_minimum_size = Vector2(0.0, 28.0)
	_mod_nofail_btn.pressed.connect(func() -> void: no_fail_changed.emit(not _no_fail))
	mods_row.add_child(_mod_nofail_btn)

	_mod_relax_btn = Button.new()
	_mod_relax_btn.text = "NO EMPTY MISS"
	_mod_relax_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mod_relax_btn.custom_minimum_size = Vector2(0.0, 28.0)
	_mod_relax_btn.pressed.connect(func() -> void: relax_empty_changed.emit(not _relax_empty))
	mods_row.add_child(_mod_relax_btn)

	_mod_speed_btn = Button.new()
	_mod_speed_btn.text = "SPEED 1.0×"
	_mod_speed_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mod_speed_btn.custom_minimum_size = Vector2(0.0, 28.0)
	_mod_speed_btn.pressed.connect(func() -> void:
		var next_spd: float = 1.0
		if _speed_scale < 0.88:
			next_spd = 1.0
		elif _speed_scale < 1.12:
			next_spd = 1.25
		else:
			next_spd = 0.75
		speed_scale_changed.emit(next_spd)
	)
	mods_row.add_child(_mod_speed_btn)

	# Stat badges row
	var stats_row: HBoxContainer = HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 8)
	iv.add_child(stats_row)
	_badge_len = _make_badge_lbl("00:45", COL_WHITE)
	_badge_notes = _make_badge_lbl("80 NOTES", COL_CYAN)
	_badge_nps = _make_badge_lbl("1.78 NPS", COL_AMBER)
	_badge_stars = _make_badge_lbl("★★ 2.4★", COL_PINK)
	for b in [_badge_len, _badge_notes, _badge_nps, _badge_stars]:
		stats_row.add_child(b)

	_status_label = Label.new()
	_status_label.text = "Drag & drop any .mp3 file to chart and play!"
	_status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status_label.add_theme_font_size_override("font_size", 12)
	_status_label.add_theme_color_override("font_color", COL_MUTED)
	iv.add_child(_status_label)

	# Local Personal Best Leaderboard Card
	var lb_card: PanelContainer = PanelContainer.new()
	lb_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lb_card.add_theme_stylebox_override("panel", NeonTheme.make_card_style(NeonTheme.COL_BORDER_DIM, 0.90, 14.0, 12.0))
	left_col.add_child(lb_card)

	var lbv: VBoxContainer = VBoxContainer.new()
	lbv.add_theme_constant_override("separation", 8)
	lb_card.add_child(lbv)

	var lb_hdr: HBoxContainer = HBoxContainer.new()
	lbv.add_child(lb_hdr)
	var lb_t: Label = Label.new()
	lb_t.text = "PERSONAL BESTS"
	lb_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lb_t.add_theme_font_size_override("font_size", 13)
	lb_t.add_theme_color_override("font_color", COL_AMBER)
	lb_hdr.add_child(lb_t)
	_lb_scope_badge = _make_badge_lbl("SHOOTER · NORMAL", COL_CYAN)
	lb_hdr.add_child(_lb_scope_badge)

	lbv.add_child(HSeparator.new())

	var lb_scroll: ScrollContainer = ScrollContainer.new()
	lb_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lb_scroll.clip_contents = true
	lb_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lbv.add_child(lb_scroll)

	_lb_list = VBoxContainer.new()
	_lb_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lb_list.add_theme_constant_override("separation", 6)
	lb_scroll.add_child(_lb_list)

	# Right Column: osu!-style Beatmap & Difficulty Carousel
	_carousel_scroll = ScrollContainer.new()
	_carousel_scroll.name = "CarouselScroll"
	_carousel_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_carousel_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_carousel_scroll.size_flags_stretch_ratio = 0.56
	_carousel_scroll.clip_contents = true
	_carousel_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_carousel_scroll.follow_focus = true
	body.add_child(_carousel_scroll)

	_carousel_list = VBoxContainer.new()
	_carousel_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_carousel_list.add_theme_constant_override("separation", 10)
	_carousel_scroll.add_child(_carousel_list)

	# Bottom Footer Bar (62px)
	var footer: PanelContainer = PanelContainer.new()
	footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	footer.grow_vertical = Control.GROW_DIRECTION_BEGIN
	footer.custom_minimum_size = Vector2(0.0, 62.0)
	footer.add_theme_stylebox_override("panel", NeonTheme.make_card_style(COL_PINK, 0.94, 14.0, 8.0))
	_song_select_screen.add_child(footer)

	var fh: HBoxContainer = HBoxContainer.new()
	fh.add_theme_constant_override("separation", 10)
	footer.add_child(fh)

	var back_btn: Button = Button.new()
	back_btn.text = "← BACK"
	back_btn.custom_minimum_size = Vector2(104.0, 38.0)
	NeonTheme.style_accent_button(back_btn, COL_CRIMSON, false, 8)
	back_btn.pressed.connect(func() -> void: show_title())
	fh.add_child(back_btn)

	var mode_btn: Button = Button.new()
	mode_btn.text = "⇄ MODE"
	mode_btn.custom_minimum_size = Vector2(104.0, 38.0)
	NeonTheme.style_accent_button(mode_btn, COL_CYAN, false, 8)
	mode_btn.pressed.connect(func() -> void:
		var nxt: String = "dual_shield" if _current_mode == "shooter" else "shooter"
		set_selected_mode(nxt)
		mode_changed.emit(nxt)
	)
	fh.add_child(mode_btn)

	var f_load_btn: Button = Button.new()
	f_load_btn.text = "＋ LOAD .MP3"
	f_load_btn.tooltip_text = "Load .mp3 songs or .lrc synced lyrics"
	f_load_btn.custom_minimum_size = Vector2(126.0, 38.0)
	NeonTheme.style_accent_button(f_load_btn, COL_PINK, false, 8)
	f_load_btn.pressed.connect(func() -> void: load_mp3_requested.emit())
	fh.add_child(f_load_btn)

	var f_set_btn: Button = Button.new()
	f_set_btn.text = "⚙ SETTINGS"
	f_set_btn.custom_minimum_size = Vector2(120.0, 38.0)
	NeonTheme.style_accent_button(f_set_btn, COL_VIOLET, false, 8)
	f_set_btn.pressed.connect(func() -> void: open_keybinds())
	fh.add_child(f_set_btn)

	# Bottom-Right Giant Circular PLAY Emblem (strictly inside viewport bounds)
	_ss_play_emblem = OsuWidgets.BeatEmblemButton.new()
	_ss_play_emblem.name = "SongSelectPlayEmblem"
	_ss_play_emblem.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_ss_play_emblem.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_ss_play_emblem.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_ss_play_emblem.offset_left = -114.0
	_ss_play_emblem.offset_top = -110.0
	_ss_play_emblem.offset_right = -10.0
	_ss_play_emblem.offset_bottom = -6.0
	_ss_play_emblem.custom_minimum_size = Vector2(104.0, 104.0)
	_ss_play_emblem.accent_color = COL_PINK
	_ss_play_emblem.secondary_color = COL_CYAN
	_ss_play_emblem.title_text = "PLAY"
	_ss_play_emblem.sub_text = "▶"
	_ss_play_emblem.pressed.connect(func() -> void: play_requested.emit())
	_song_select_screen.add_child(_ss_play_emblem)

	_screen_default_focus[_song_select_screen] = _ss_play_emblem
	set_selected_mode("shooter")
	set_mods(false, false, 1.0)
	set_leaderboard_entries([])


func _rebuild_carousel() -> void:
	if _carousel_list == null:
		return
	for c in _carousel_list.get_children():
		c.queue_free()
	_ss_active_focus_btn = null

	for i in range(_track_entries.size()):
		var entry: Dictionary = _track_entries[i] as Dictionary
		var tid: String = str(entry.get("id", ""))
		var title: String = str(entry.get("label", tid))
		var best_rank: String = str(entry.get("best_rank", ""))
		var is_active: bool = (tid == _selected_track_id)

		var wrap: MarginContainer = MarginContainer.new()
		wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# Signature osu! indent-left pop strictly inside ScrollContainer bounds
		wrap.add_theme_constant_override("margin_left", 4 if is_active else 26)
		wrap.add_theme_constant_override("margin_right", 20 if is_active else 4)
		_carousel_list.add_child(wrap)

		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var accent: Color = COL_PINK if is_active else NeonTheme.COL_BORDER_DIM
		card.add_theme_stylebox_override("panel", NeonTheme.make_osu_banner_style(accent, 0.94 if is_active else 0.78, 14.0, 10.0))
		wrap.add_child(card)

		var cv: VBoxContainer = VBoxContainer.new()
		cv.add_theme_constant_override("separation", 8)
		card.add_child(cv)

		var hdr_btn: Button = Button.new()
		hdr_btn.text = title
		hdr_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		hdr_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr_btn.custom_minimum_size = Vector2(0.0, 42.0 if is_active else 52.0)
		hdr_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		NeonTheme.style_accent_button(hdr_btn, COL_CYAN if is_active else NeonTheme.COL_BORDER_DIM, is_active, 8)
		var cap_tid: String = tid
		hdr_btn.pressed.connect(func() -> void:
			_selected_track_id = cap_tid
			track_selected.emit(cap_tid)
			_rebuild_carousel()
		)
		var h_row: HBoxContainer = HBoxContainer.new()
		h_row.add_theme_constant_override("separation", 8)
		cv.add_child(h_row)
		h_row.add_child(hdr_btn)
		if best_rank != "":
			h_row.add_child(_make_badge_lbl(best_rank, COL_AMBER if best_rank == "SS" or best_rank == "S" else COL_CYAN))
		if bool(entry.get("saved", false)):
			var del_btn: Button = Button.new()
			del_btn.text = "✕"
			del_btn.tooltip_text = "Remove saved song"
			del_btn.custom_minimum_size = Vector2(34.0, 34.0)
			NeonTheme.style_accent_button(del_btn, COL_CRIMSON, false, 6)
			var del_tid: String = tid
			del_btn.pressed.connect(func() -> void: track_delete_requested.emit(del_tid))
			h_row.add_child(del_btn)

		if is_active:
			_ss_title_lbl.text = title.to_upper()
			var d_row: HBoxContainer = HBoxContainer.new()
			d_row.add_theme_constant_override("separation", 8)
			cv.add_child(d_row)
			var diff_ranks: Dictionary = entry.get("diff_ranks", {}) as Dictionary
			var diffs: Array = [
				["easy", "★ EASY", COL_EMERALD],
				["normal", "★★ NORMAL", COL_CYAN],
				["hard", "★★★ HARD", COL_PINK],
			]
			for d_item in diffs:
				var da: Array = d_item as Array
				var d_id: String = str(da[0])
				var d_rk: String = str(diff_ranks.get(d_id, ""))
				var dbtn: Button = Button.new()
				dbtn.text = ("%s · %s" % [str(da[1]), d_rk]) if d_rk != "" else str(da[1])
				dbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				dbtn.custom_minimum_size = Vector2(0.0, 34.0)
				NeonTheme.style_accent_button(dbtn, da[2] as Color, d_id == _current_difficulty, 8)
				var cap_d: String = d_id
				dbtn.pressed.connect(func() -> void:
					if _current_difficulty == cap_d:
						play_requested.emit()
					else:
						set_selected_difficulty(cap_d)
						difficulty_changed.emit(cap_d)
				)
				d_row.add_child(dbtn)
				if d_id == _current_difficulty:
					_ss_active_focus_btn = dbtn

	if _ss_active_focus_btn != null:
		_screen_default_focus[_song_select_screen] = _ss_active_focus_btn
	else:
		_screen_default_focus[_song_select_screen] = _ss_play_emblem


# ==================================================================
# SCREEN 3 — osu! GAMEPLAY HUD
# ==================================================================

func _build_gameplay_hud(parent: Control) -> void:
	_gameplay_hud = Control.new()
	_gameplay_hud.name = "GameplayHUD"
	_gameplay_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_gameplay_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(_gameplay_hud)

	# 1. Top-Left: osu! HP / Shield Bar
	var tl: VBoxContainer = VBoxContainer.new()
	tl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	tl.offset_left = 4.0
	tl.offset_top = 4.0
	tl.custom_minimum_size = Vector2(300.0, 0.0)
	tl.add_theme_constant_override("separation", 4)
	tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameplay_hud.add_child(tl)

	var hp_row: HBoxContainer = HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 8)
	hp_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tl.add_child(hp_row)

	_hp_bar = ProgressBar.new()
	_hp_bar.min_value = 0.0
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(204.0, 18.0)
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_row.add_child(_hp_bar)

	_hp_label = Label.new()
	_hp_label.text = "100%"
	_hp_label.add_theme_font_size_override("font_size", 15)
	_hp_label.add_theme_color_override("font_color", COL_CYAN)
	hp_row.add_child(_hp_label)

	_hp_crit_badge = _make_badge_lbl("⚠ LOW!", COL_CRIMSON)
	_hp_crit_badge.visible = false
	hp_row.add_child(_hp_crit_badge)

	_hud_context_lbl = Label.new()
	_hud_context_lbl.text = "NEON DRIVE  ·  NORMAL"
	_hud_context_lbl.add_theme_font_size_override("font_size", 11)
	_hud_context_lbl.add_theme_color_override("font_color", COL_MUTED)
	tl.add_child(_hud_context_lbl)

	# 2. Top-Right: Score + Acc + Rank + Circular Progress Ring + Offset Toast
	var tr: VBoxContainer = VBoxContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr.offset_right = -4.0
	tr.offset_top = 4.0
	tr.add_theme_constant_override("separation", 2)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameplay_hud.add_child(tr)

	_score_label = Label.new()
	_score_label.text = "000,000"
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_score_label.add_theme_font_size_override("font_size", 32)
	_score_label.add_theme_color_override("font_color", COL_WHITE)
	tr.add_child(_score_label)

	var acc_row: HBoxContainer = HBoxContainer.new()
	acc_row.alignment = BoxContainer.ALIGNMENT_END
	acc_row.add_theme_constant_override("separation", 10)
	acc_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.add_child(acc_row)

	_acc_label = Label.new()
	_acc_label.text = "100.00%"
	_acc_label.add_theme_font_size_override("font_size", 16)
	_acc_label.add_theme_color_override("font_color", COL_WHITE)
	acc_row.add_child(_acc_label)

	_rank_badge = _make_badge_lbl("S", COL_CYAN, 13)
	acc_row.add_child(_rank_badge)

	_progress_ring = OsuWidgets.RadialProgressRing.new()
	acc_row.add_child(_progress_ring)

	_offset_toast = _make_badge_lbl("OFFSET: 0 ms", COL_AMBER, 11)
	_offset_toast.visible = false
	tr.add_child(_offset_toast)

	# 3. Bottom-Left: Bold osu! Combo Counter & Multiplier
	_combo_box = HBoxContainer.new()
	_combo_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_combo_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_combo_box.offset_left = 10.0
	_combo_box.offset_bottom = -8.0
	_combo_box.add_theme_constant_override("separation", 10)
	_combo_box.offset_transform_enabled = true
	_combo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gameplay_hud.add_child(_combo_box)

	_combo_label = Label.new()
	_combo_label.text = "0x"
	_combo_label.add_theme_font_size_override("font_size", 46)
	_combo_label.add_theme_color_override("font_color", COL_WHITE)
	_combo_box.add_child(_combo_label)

	_mult_label = _make_badge_lbl("×1", COL_AMBER, 14)
	_mult_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_combo_box.add_child(_mult_label)

	_streak_badge = _make_badge_lbl("ON FIRE", COL_AMBER, 12)
	_streak_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_streak_badge.visible = false
	_combo_box.add_child(_streak_badge)

	# 4. Right-Center Edge: Live Key Overlay
	_key_overlay = OsuWidgets.LiveKeyOverlay.new()
	_key_overlay.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_key_overlay.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_key_overlay.grow_vertical = Control.GROW_DIRECTION_BOTH
	_key_overlay.offset_right = -4.0
	_gameplay_hud.add_child(_key_overlay)


func _build_countdown(parent: Control) -> void:
	_countdown_label = Label.new()
	_countdown_label.set_anchors_preset(Control.PRESET_CENTER)
	_countdown_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_countdown_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_label.add_theme_font_size_override("font_size", 86)
	_countdown_label.add_theme_color_override("font_color", COL_PINK)
	_countdown_label.visible = false
	parent.add_child(_countdown_label)


# ==================================================================
# SCREEN 4 — osu! SLIDE-OUT SETTINGS DRAWER
# ==================================================================

func _build_settings_drawer(parent: Control) -> void:
	_settings_panel = Control.new()
	_settings_panel.name = "SettingsDrawer"
	_settings_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_panel.visible = false
	parent.add_child(_settings_panel)

	var scrim: Button = Button.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.flat = true
	scrim.focus_mode = Control.FOCUS_NONE
	var scrim_sb: StyleBoxFlat = StyleBoxFlat.new()
	scrim_sb.bg_color = Color(0.02, 0.03, 0.07, 0.56)
	for st in ["normal", "hover", "pressed", "focus"]:
		scrim.add_theme_stylebox_override(st, scrim_sb)
	scrim.pressed.connect(close_keybinds)
	_settings_panel.add_child(scrim)

	_drawer_panel = PanelContainer.new()
	_drawer_panel.name = "DrawerPanel"
	_drawer_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_drawer_panel.offset_right = 468.0
	_drawer_panel.add_theme_stylebox_override("panel", NeonTheme.make_panel_style(COL_CYAN, 2, 0.96, 18.0, 14.0))
	_settings_panel.add_child(_drawer_panel)

	var dv: VBoxContainer = VBoxContainer.new()
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 10)
	_drawer_panel.add_child(dv)

	# Sticky Header
	var hdr: HBoxContainer = HBoxContainer.new()
	dv.add_child(hdr)
	var h_lbl: Label = Label.new()
	h_lbl.text = "⚙  SETTINGS & KEYS"
	h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h_lbl.add_theme_font_size_override("font_size", 22)
	h_lbl.add_theme_color_override("font_color", COL_CYAN)
	hdr.add_child(h_lbl)
	var close_btn: Button = Button.new()
	close_btn.text = "✕ CLOSE"
	close_btn.custom_minimum_size = Vector2(92.0, 34.0)
	NeonTheme.style_accent_button(close_btn, COL_CRIMSON, false, 8)
	close_btn.pressed.connect(close_keybinds)
	hdr.add_child(close_btn)

	dv.add_child(HSeparator.new())

	# Scrollable Body
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.clip_contents = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	dv.add_child(scroll)

	var body_v: VBoxContainer = VBoxContainer.new()
	body_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_v.add_theme_constant_override("separation", 10)
	scroll.add_child(body_v)

	# Audio & Timing
	var a_hdr: Label = Label.new()
	a_hdr.text = "AUDIO & TIMING"
	a_hdr.add_theme_font_size_override("font_size", 12)
	a_hdr.add_theme_color_override("font_color", COL_PINK)
	body_v.add_child(a_hdr)

	# Music Slider
	var m_row: HBoxContainer = HBoxContainer.new()
	body_v.add_child(m_row)
	var ml: Label = Label.new()
	ml.text = "Music Vol"
	ml.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m_row.add_child(ml)
	_music_val_lbl = Label.new()
	_music_val_lbl.text = "100%"
	m_row.add_child(_music_val_lbl)
	_music_slider = HSlider.new()
	_music_slider.min_value = 0.0
	_music_slider.max_value = 100.0
	_music_slider.step = 5.0
	_music_slider.value = 100.0
	_music_slider.focus_mode = Control.FOCUS_ALL
	_music_slider.value_changed.connect(func(v: float) -> void:
		_music_val_lbl.text = "%d%%" % int(roundf(v))
		music_volume_changed.emit(v / 100.0)
	)
	body_v.add_child(_music_slider)

	# SFX Slider
	var s_row: HBoxContainer = HBoxContainer.new()
	body_v.add_child(s_row)
	var sl: Label = Label.new()
	sl.text = "SFX Vol"
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_row.add_child(sl)
	_sfx_val_lbl = Label.new()
	_sfx_val_lbl.text = "75%"
	s_row.add_child(_sfx_val_lbl)
	_sfx_slider = HSlider.new()
	_sfx_slider.min_value = 0.0
	_sfx_slider.max_value = 100.0
	_sfx_slider.step = 5.0
	_sfx_slider.value = 75.0
	_sfx_slider.focus_mode = Control.FOCUS_ALL
	_sfx_slider.value_changed.connect(func(v: float) -> void:
		_sfx_val_lbl.text = "%d%%" % int(roundf(v))
		sfx_volume_changed.emit(v / 100.0)
	)
	body_v.add_child(_sfx_slider)

	# Note Hit / Shoot Volume Slider
	var n_row: HBoxContainer = HBoxContainer.new()
	body_v.add_child(n_row)
	var nl: Label = Label.new()
	nl.text = "Note Vol"
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n_row.add_child(nl)
	_note_val_lbl = Label.new()
	_note_val_lbl.text = "90%"
	n_row.add_child(_note_val_lbl)
	_note_slider = HSlider.new()
	_note_slider.min_value = 0.0
	_note_slider.max_value = 100.0
	_note_slider.step = 5.0
	_note_slider.value = 90.0
	_note_slider.focus_mode = Control.FOCUS_ALL
	_note_slider.value_changed.connect(func(v: float) -> void:
		_note_val_lbl.text = "%d%%" % int(roundf(v))
		note_volume_changed.emit(v / 100.0)
	)
	body_v.add_child(_note_slider)

	# Sync Offset
	var off_row: HBoxContainer = HBoxContainer.new()
	off_row.add_theme_constant_override("separation", 8)
	body_v.add_child(off_row)
	var ol: Label = Label.new()
	ol.text = "Sync Offset"
	ol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	off_row.add_child(ol)
	var o_minus: Button = Button.new()
	o_minus.text = "-5"
	o_minus.custom_minimum_size = Vector2(44.0, 28.0)
	NeonTheme.style_accent_button(o_minus, COL_AMBER, false, 6)
	o_minus.pressed.connect(func() -> void: offset_step_requested.emit(-0.005))
	off_row.add_child(o_minus)
	_settings_offset_lbl = Label.new()
	_settings_offset_lbl.text = "0 ms"
	_settings_offset_lbl.custom_minimum_size = Vector2(64.0, 0.0)
	_settings_offset_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	off_row.add_child(_settings_offset_lbl)
	var o_plus: Button = Button.new()
	o_plus.text = "+5"
	o_plus.custom_minimum_size = Vector2(44.0, 28.0)
	NeonTheme.style_accent_button(o_plus, COL_AMBER, false, 6)
	o_plus.pressed.connect(func() -> void: offset_step_requested.emit(0.005))
	off_row.add_child(o_plus)

	# Reduced Motion Toggle
	_reduced_motion_check = CheckButton.new()
	_reduced_motion_check.text = "Reduced Motion (Accessible)"
	_reduced_motion_check.focus_mode = Control.FOCUS_ALL
	_reduced_motion_check.toggled.connect(func(on: bool) -> void:
		set_reduced_motion(on)
		reduced_motion_changed.emit(on)
	)
	body_v.add_child(_reduced_motion_check)

	_show_lyrics_check = CheckButton.new()
	_show_lyrics_check.text = "Floating Background Lyrics"
	_show_lyrics_check.button_pressed = true
	_show_lyrics_check.focus_mode = Control.FOCUS_ALL
	_show_lyrics_check.toggled.connect(func(on: bool) -> void:
		set_show_lyrics(on)
		show_lyrics_changed.emit(on)
	)
	body_v.add_child(_show_lyrics_check)

	body_v.add_child(HSeparator.new())

	# Assist & Difficulty Mods
	var m_hdr: Label = Label.new()
	m_hdr.text = "ASSIST & DIFFICULTY"
	m_hdr.add_theme_font_size_override("font_size", 12)
	m_hdr.add_theme_color_override("font_color", COL_EMERALD)
	body_v.add_child(m_hdr)

	_set_nofail_check = CheckButton.new()
	_set_nofail_check.text = "No-Fail (Never Game Over)"
	_set_nofail_check.focus_mode = Control.FOCUS_ALL
	_set_nofail_check.toggled.connect(func(on: bool) -> void: no_fail_changed.emit(on))
	body_v.add_child(_set_nofail_check)

	_set_relax_check = CheckButton.new()
	_set_relax_check.text = "Relax (No Empty-Shot Miss)"
	_set_relax_check.focus_mode = Control.FOCUS_ALL
	_set_relax_check.toggled.connect(func(on: bool) -> void: relax_empty_changed.emit(on))
	body_v.add_child(_set_relax_check)

	var spd_row: HBoxContainer = HBoxContainer.new()
	spd_row.add_theme_constant_override("separation", 6)
	body_v.add_child(spd_row)
	var spd_lbl: Label = Label.new()
	spd_lbl.text = "Song Speed"
	spd_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spd_row.add_child(spd_lbl)
	for sp_item in [["0.75×", 0.75], ["1.0×", 1.0], ["1.25×", 1.25]]:
		var spa: Array = sp_item as Array
		var sbtn: Button = Button.new()
		var sv: float = float(spa[1])
		sbtn.text = str(spa[0])
		sbtn.custom_minimum_size = Vector2(64.0, 28.0)
		sbtn.pressed.connect(func() -> void: speed_scale_changed.emit(sv))
		spd_row.add_child(sbtn)
		_speed_btns[sv] = sbtn

	_desktop_shortcut_btn = Button.new()
	_desktop_shortcut_btn.text = "CREATE DESKTOP SHORTCUT"
	_desktop_shortcut_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_desktop_shortcut_btn.custom_minimum_size = Vector2(0.0, 32.0)
	NeonTheme.style_accent_button(_desktop_shortcut_btn, COL_CYAN, false, 8)
	_desktop_shortcut_btn.pressed.connect(func() -> void: desktop_shortcut_requested.emit())
	_desktop_shortcut_btn.visible = OS.has_feature("windows") and not OS.get_executable_path().replace("\\", "/").to_lower().contains("/windowsapps/")
	body_v.add_child(_desktop_shortcut_btn)

	body_v.add_child(HSeparator.new())

	# Controls section
	var c_hdr: Label = Label.new()
	c_hdr.text = "CONTROLS"
	c_hdr.add_theme_font_size_override("font_size", 12)
	c_hdr.add_theme_color_override("font_color", COL_CYAN)
	body_v.add_child(c_hdr)

	var tab_row: HBoxContainer = HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	body_v.add_child(tab_row)
	_keybind_tab_shooter_btn = Button.new()
	_keybind_tab_shooter_btn.text = "4×4 SHOOTER"
	_keybind_tab_shooter_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_keybind_tab_shooter_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_keybind_tab_shooter_btn.pressed.connect(func() -> void: set_keybind_tab("shooter"))
	tab_row.add_child(_keybind_tab_shooter_btn)
	_keybind_tab_shield_btn = Button.new()
	_keybind_tab_shield_btn.text = "DUAL SHIELD"
	_keybind_tab_shield_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_keybind_tab_shield_btn.custom_minimum_size = Vector2(0.0, 32.0)
	_keybind_tab_shield_btn.pressed.connect(func() -> void: set_keybind_tab("dual_shield"))
	tab_row.add_child(_keybind_tab_shield_btn)

	_keybind_hint_label = Label.new()
	_keybind_hint_label.text = "Click an action, then press any key (Esc cancels)"
	_keybind_hint_label.add_theme_font_size_override("font_size", 11)
	_keybind_hint_label.add_theme_color_override("font_color", COL_AMBER)
	body_v.add_child(_keybind_hint_label)

	var preset_row: HBoxContainer = HBoxContainer.new()
	_keybind_preset_row = preset_row
	preset_row.add_theme_constant_override("separation", 6)
	body_v.add_child(preset_row)
	for p_item in [["WASD+1234", "wasd_1234", COL_CYAN], ["ARR+ZXCV", "arrows_zxcv", COL_PINK], ["WASD+JKL;", "wasd_jkl", COL_VIOLET]]:
		var pa: Array = p_item as Array
		var pbtn: Button = Button.new()
		pbtn.text = str(pa[0])
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.custom_minimum_size = Vector2(0.0, 28.0)
		var p_id: String = str(pa[1])
		NeonTheme.style_accent_button(pbtn, pa[2] as Color, false, 6)
		pbtn.pressed.connect(func() -> void:
			_cancel_listening()
			keybinds_preset_requested.emit(p_id)
		)
		preset_row.add_child(pbtn)

	# Shooter Keybind Rows
	var sg: VBoxContainer = VBoxContainer.new()
	_keybind_grid_shooter = sg
	sg.add_theme_constant_override("separation", 6)
	body_v.add_child(sg)
	for d_item in [
		["aim_up", "Aim UP", COL_WHITE],
		["aim_right", "Aim RIGHT", COL_WHITE],
		["aim_down", "Aim DOWN", COL_WHITE],
		["aim_left", "Aim LEFT", COL_WHITE],
		["shoot_1", "Shoot Lane 1", COL_CYAN],
		["shoot_2", "Shoot Lane 2", COL_PINK],
		["shoot_3", "Shoot Lane 3", COL_AMBER],
		["shoot_4", "Shoot Lane 4", COL_VIOLET],
		["pause", "Pause", COL_VIOLET],
		["restart", "Restart", COL_AMBER],
	]:
		var da: Array = d_item as Array
		_add_keybind_row(sg, str(da[0]), str(da[1]), da[2] as Color)

	# Dual Shield Keybind Rows
	var dsg: VBoxContainer = VBoxContainer.new()
	_keybind_grid_shield = dsg
	dsg.add_theme_constant_override("separation", 6)
	body_v.add_child(dsg)
	for d_item in [
		["aim_up", "Blue Bar [B] UP", Color("#00C8FF")],
		["aim_right", "Blue Bar [B] RIGHT", Color("#00C8FF")],
		["aim_down", "Blue Bar [B] DOWN", Color("#00C8FF")],
		["aim_left", "Blue Bar [B] LEFT", Color("#00C8FF")],
		["red_up", "Red Bar [R] UP", COL_CRIMSON],
		["red_right", "Red Bar [R] RIGHT", COL_CRIMSON],
		["red_down", "Red Bar [R] DOWN", COL_CRIMSON],
		["red_left", "Red Bar [R] LEFT", COL_CRIMSON],
		["pause", "Pause", COL_VIOLET],
		["restart", "Restart", COL_AMBER],
	]:
		var da: Array = d_item as Array
		_add_keybind_row(dsg, str(da[0]), str(da[1]), da[2] as Color)

	# Sticky Footer
	dv.add_child(HSeparator.new())
	var ftr: HBoxContainer = HBoxContainer.new()
	ftr.add_theme_constant_override("separation", 12)
	dv.add_child(ftr)
	var reset_btn: Button = Button.new()
	reset_btn.text = "↺ RESET"
	reset_btn.custom_minimum_size = Vector2(120.0, 38.0)
	NeonTheme.style_accent_button(reset_btn, COL_CRIMSON, false, 8)
	reset_btn.pressed.connect(func() -> void:
		_cancel_listening()
		keybinds_reset_requested.emit()
	)
	ftr.add_child(reset_btn)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ftr.add_child(spacer)
	_settings_back_btn = Button.new()
	_settings_back_btn.text = "✓ DONE"
	_settings_back_btn.custom_minimum_size = Vector2(140.0, 38.0)
	NeonTheme.style_accent_button(_settings_back_btn, COL_CYAN, true, 8)
	_settings_back_btn.pressed.connect(close_keybinds)
	ftr.add_child(_settings_back_btn)

	_screen_default_focus[_settings_panel] = _settings_back_btn
	set_keybind_tab("shooter")


func _add_keybind_row(parent_col: VBoxContainer, action: String, label_text: String, accent: Color) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent_col.add_child(row)
	var lbl: Label = Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", accent)
	row.add_child(lbl)
	var btn: Button = Button.new()
	btn.custom_minimum_size = Vector2(106.0, 28.0)
	btn.text = "?"
	NeonTheme.style_accent_button(btn, accent, false, 6)
	btn.pressed.connect(func() -> void: _start_listening(action))
	row.add_child(btn)
	if not _keybind_buttons.has(action):
		_keybind_buttons[action] = []
	(_keybind_buttons[action] as Array).append(btn)


# ==================================================================
# SCREEN 5 — PAUSE OVERLAY & osu! RESULTS RANKING SCREEN
# ==================================================================

func _build_pause_panel(parent: Control) -> void:
	_pause_panel = Control.new()
	_pause_panel.name = "PauseOverlay"
	_pause_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_panel.visible = false
	parent.add_child(_pause_panel)

	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_panel.add_child(center)

	var card: PanelContainer = PanelContainer.new()
	card.custom_minimum_size = Vector2(360.0, 0.0)
	card.add_theme_stylebox_override("panel", NeonTheme.make_panel_style(COL_CYAN, 2, 0.95, 26.0, 22.0))
	center.add_child(card)

	var pv: VBoxContainer = VBoxContainer.new()
	pv.add_theme_constant_override("separation", 10)
	card.add_child(pv)

	var p_title: Label = Label.new()
	p_title.text = "PAUSED"
	p_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_title.add_theme_font_size_override("font_size", 30)
	p_title.add_theme_color_override("font_color", COL_CYAN)
	pv.add_child(p_title)

	_pause_context_lbl = Label.new()
	_pause_context_lbl.text = "NEON DRIVE  ·  NORMAL"
	_pause_context_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pause_context_lbl.add_theme_font_size_override("font_size", 12)
	_pause_context_lbl.add_theme_color_override("font_color", COL_MUTED)
	pv.add_child(_pause_context_lbl)

	pv.add_child(HSeparator.new())

	_pause_resume_btn = Button.new()
	_pause_resume_btn.text = "▶  CONTINUE"
	_pause_resume_btn.custom_minimum_size = Vector2(0.0, 46.0)
	NeonTheme.style_accent_button(_pause_resume_btn, COL_CYAN, true, 10)
	_pause_resume_btn.pressed.connect(func() -> void: resume_requested.emit())
	pv.add_child(_pause_resume_btn)

	var p_retry: Button = Button.new()
	p_retry.text = "↻  RETRY"
	p_retry.custom_minimum_size = Vector2(0.0, 42.0)
	NeonTheme.style_accent_button(p_retry, COL_AMBER, false, 10)
	p_retry.pressed.connect(func() -> void: restart_requested.emit())
	pv.add_child(p_retry)

	var p_set: Button = Button.new()
	p_set.text = "⚙  SETTINGS"
	p_set.custom_minimum_size = Vector2(0.0, 42.0)
	NeonTheme.style_accent_button(p_set, COL_VIOLET, false, 10)
	p_set.pressed.connect(func() -> void: open_keybinds())
	pv.add_child(p_set)

	var p_sel: Button = Button.new()
	p_sel.text = "←  SONG SELECT"
	p_sel.custom_minimum_size = Vector2(0.0, 42.0)
	NeonTheme.style_accent_button(p_sel, COL_PINK, false, 10)
	p_sel.pressed.connect(func() -> void: title_requested.emit())
	pv.add_child(p_sel)

	_screen_default_focus[_pause_panel] = _pause_resume_btn


func _build_results_panel(parent: Control) -> void:
	_results_panel = Control.new()
	_results_panel.name = "ResultsScreen"
	_results_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_results_panel.visible = false
	parent.add_child(_results_panel)

	# Top Outcome Banner
	var top_banner: PanelContainer = PanelContainer.new()
	top_banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_banner.custom_minimum_size = Vector2(0.0, 74.0)
	top_banner.add_theme_stylebox_override("panel", NeonTheme.make_osu_banner_style(COL_PINK, 0.94, 20.0, 10.0))
	_results_panel.add_child(top_banner)

	var tbh: HBoxContainer = HBoxContainer.new()
	tbh.add_theme_constant_override("separation", 12)
	top_banner.add_child(tbh)

	_res_title_lbl = Label.new()
	_res_title_lbl.text = "NEON DRIVE (DEMO)"
	_res_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_res_title_lbl.add_theme_font_size_override("font_size", 24)
	tbh.add_child(_res_title_lbl)

	_res_mode_badge = _make_badge_lbl("4×4 SHOOTER · NORMAL", COL_CYAN, 12)
	tbh.add_child(_res_mode_badge)

	_res_outcome_badge = _make_badge_lbl("✓ STAGE CLEAR", COL_EMERALD, 13)
	tbh.add_child(_res_outcome_badge)

	# Center Split Body
	var body: HBoxContainer = HBoxContainer.new()
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.offset_top = 86.0
	body.offset_bottom = -74.0
	body.offset_left = 18.0
	body.offset_right = -18.0
	body.add_theme_constant_override("separation", 28)
	_results_panel.add_child(body)

	var left_v: VBoxContainer = VBoxContainer.new()
	left_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_v.size_flags_stretch_ratio = 0.58
	left_v.alignment = BoxContainer.ALIGNMENT_CENTER
	left_v.add_theme_constant_override("separation", 12)
	body.add_child(left_v)

	# Score Header
	var score_card: PanelContainer = PanelContainer.new()
	score_card.add_theme_stylebox_override("panel", NeonTheme.make_osu_banner_style(COL_CYAN, 0.90, 18.0, 10.0))
	left_v.add_child(score_card)
	var sch: HBoxContainer = HBoxContainer.new()
	sch.add_theme_constant_override("separation", 12)
	score_card.add_child(sch)
	var sc_cap: Label = Label.new()
	sc_cap.text = "SCORE"
	sc_cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sc_cap.add_theme_font_size_override("font_size", 14)
	sc_cap.add_theme_color_override("font_color", COL_CYAN)
	sch.add_child(sc_cap)
	_res_score_val = Label.new()
	_res_score_val.text = "000,000"
	_res_score_val.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_res_score_val.add_theme_font_size_override("font_size", 38)
	sch.add_child(_res_score_val)
	_res_new_record_badge = _make_badge_lbl("★ NEW RECORD!", COL_AMBER, 12)
	_res_new_record_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_res_new_record_badge.visible = false
	sch.add_child(_res_new_record_badge)

	# 2x2 Glyph-Paired Judgement Grid
	var jgrid: GridContainer = GridContainer.new()
	jgrid.columns = 2
	jgrid.add_theme_constant_override("h_separation", 12)
	jgrid.add_theme_constant_override("v_separation", 10)
	left_v.add_child(jgrid)
	for j_item in [
		["perfect", "★ 300 PERFECT", COL_CYAN],
		["great", "◆ 250 GREAT", COL_EMERALD],
		["hit", "● 200 HIT", COL_AMBER],
		["miss", "✕ MISS", COL_CRIMSON],
	]:
		var ja: Array = j_item as Array
		var key: String = str(ja[0])
		var col: Color = ja[2] as Color
		var jcard: PanelContainer = PanelContainer.new()
		jcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		jcard.custom_minimum_size = Vector2(0.0, 82.0)
		jcard.add_theme_stylebox_override("panel", NeonTheme.make_osu_banner_style(col, 0.88, 14.0, 8.0))
		jgrid.add_child(jcard)
		var jv: VBoxContainer = VBoxContainer.new()
		jv.add_theme_constant_override("separation", 2)
		jcard.add_child(jv)
		var jl: Label = Label.new()
		jl.text = str(ja[1])
		jl.add_theme_font_size_override("font_size", 12)
		jl.add_theme_color_override("font_color", col)
		jv.add_child(jl)
		var jval: Label = Label.new()
		jval.text = "0"
		jval.add_theme_font_size_override("font_size", 30)
		jv.add_child(jval)
		_res_judgements[key] = jval

	# Max Combo & Accuracy cards
	var bot_m: HBoxContainer = HBoxContainer.new()
	bot_m.add_theme_constant_override("separation", 12)
	left_v.add_child(bot_m)

	var mc_card: PanelContainer = PanelContainer.new()
	mc_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mc_card.add_theme_stylebox_override("panel", NeonTheme.make_card_style(COL_AMBER, 0.86, 14.0, 8.0))
	bot_m.add_child(mc_card)
	var mcv: VBoxContainer = VBoxContainer.new()
	mc_card.add_child(mcv)
	var mch: HBoxContainer = HBoxContainer.new()
	mcv.add_child(mch)
	var mcl: Label = Label.new()
	mcl.text = "MAX COMBO"
	mcl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mcl.add_theme_font_size_override("font_size", 11)
	mcl.add_theme_color_override("font_color", COL_AMBER)
	mch.add_child(mcl)
	_res_fc_badge = _make_badge_lbl("FC", COL_AMBER, 10)
	_res_fc_badge.visible = false
	mch.add_child(_res_fc_badge)
	_res_combo_val = Label.new()
	_res_combo_val.text = "0x"
	_res_combo_val.add_theme_font_size_override("font_size", 26)
	mcv.add_child(_res_combo_val)

	var ac_card: PanelContainer = PanelContainer.new()
	ac_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ac_card.add_theme_stylebox_override("panel", NeonTheme.make_card_style(COL_EMERALD, 0.86, 14.0, 8.0))
	bot_m.add_child(ac_card)
	var acv: VBoxContainer = VBoxContainer.new()
	ac_card.add_child(acv)
	var acl: Label = Label.new()
	acl.text = "ACCURACY"
	acl.add_theme_font_size_override("font_size", 11)
	acl.add_theme_color_override("font_color", COL_EMERALD)
	acv.add_child(acl)
	_res_acc_val = Label.new()
	_res_acc_val.text = "100.00%"
	_res_acc_val.add_theme_font_size_override("font_size", 26)
	acv.add_child(_res_acc_val)

	# Right: Giant Circular Rank Emblem
	var right_c: CenterContainer = CenterContainer.new()
	right_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_c.size_flags_stretch_ratio = 0.42
	body.add_child(right_c)
	_res_emblem = OsuWidgets.RankEmblem.new()
	right_c.add_child(_res_emblem)

	# Bottom Action Bar
	var action_bar: PanelContainer = PanelContainer.new()
	action_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	action_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	action_bar.custom_minimum_size = Vector2(0.0, 64.0)
	action_bar.add_theme_stylebox_override("panel", NeonTheme.make_card_style(NeonTheme.COL_BORDER_DIM, 0.94, 20.0, 10.0))
	_results_panel.add_child(action_bar)

	var abh: HBoxContainer = HBoxContainer.new()
	action_bar.add_child(abh)
	var sp_l: Control = Control.new()
	sp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	abh.add_child(sp_l)
	_res_back_btn = Button.new()
	_res_back_btn.text = "←  SONG SELECT"
	_res_back_btn.custom_minimum_size = Vector2(240.0, 42.0)
	NeonTheme.style_accent_button(_res_back_btn, COL_CYAN, true, 10)
	_res_back_btn.pressed.connect(func() -> void: title_requested.emit())
	abh.add_child(_res_back_btn)
	var sp_r: Control = Control.new()
	sp_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	abh.add_child(sp_r)

	_screen_default_focus[_results_panel] = _res_back_btn


# ------------------------------------------------------------------
# INPUT CAPTURE & HELPERS
# ------------------------------------------------------------------

func _start_listening(action: String) -> void:
	_listening_action = action
	_refresh_keybind_buttons()
	_keybind_hint_label.text = "Press a new key for '%s' (Esc cancels)..." % action.replace("_", " ").to_upper()
	_keybind_hint_label.add_theme_color_override("font_color", COL_CYAN)


func _cancel_listening() -> void:
	_listening_action = ""
	_refresh_keybind_buttons()
	if _keybind_hint_label != null:
		_keybind_hint_label.text = "Click an action, then press any key (Esc cancels)"
		_keybind_hint_label.add_theme_color_override("font_color", COL_AMBER)


func _input(event: InputEvent) -> void:
	if _listening_action == "":
		return
	if not (event is InputEventKey):
		return
	var ke: InputEventKey = event as InputEventKey
	get_viewport().set_input_as_handled()
	if not ke.pressed or ke.echo:
		return
	var code: int = ke.keycode
	if code == KEY_ESCAPE:
		_cancel_listening()
		return
	if code == KEY_SHIFT or code == KEY_CTRL or code == KEY_ALT or code == KEY_META:
		return
	var action: String = _listening_action
	_listening_action = ""
	_keybind_hint_label.text = "Bound %s → %s" % [action.replace("_", " ").to_upper(), format_key_short(code)]
	_keybind_hint_label.add_theme_color_override("font_color", COL_EMERALD)
	keybind_changed.emit(action, code)


static func format_key_short(keycode: int) -> String:
	match keycode:
		KEY_UP:
			return "UP"
		KEY_DOWN:
			return "DN"
		KEY_LEFT:
			return "LT"
		KEY_RIGHT:
			return "RT"
		KEY_SEMICOLON:
			return ";"
		KEY_SPACE:
			return "SPC"
		KEY_BRACKETLEFT:
			return "["
		KEY_BRACKETRIGHT:
			return "]"
	var s: String = OS.get_keycode_string(keycode as Key)
	return s if s != "" else "?"


static func _format_time(sec: float) -> String:
	var s: int = maxi(0, int(floorf(sec)))
	return "%02d:%02d" % [s / 60, s % 60]


static func _format_score(val: int) -> String:
	var raw: String = "%06d" % maxi(0, val)
	if raw.length() == 6:
		return raw.substr(0, 3) + "," + raw.substr(3, 3)
	return raw


func _refresh_keybind_buttons() -> void:
	for k in _keybind_buttons.keys():
		var action: String = str(k)
		var arr: Array = _keybind_buttons[k] as Array
		var txt: String = "?"
		if action == _listening_action:
			txt = "[ ... ]"
		elif _last_binds.has(action):
			txt = format_key_short(int(_last_binds[action]))
		for b_item in arr:
			(b_item as Button).text = txt


func _on_tap_bpm() -> void:
	var now: float = float(Time.get_ticks_msec()) * 0.001
	if not _tap_times.is_empty() and now - _tap_times[_tap_times.size() - 1] > 2.2:
		_tap_times.clear()
	_tap_times.append(now)
	if _tap_times.size() > 8:
		_tap_times.pop_front()
	if _tap_times.size() >= 2:
		var total: float = _tap_times[_tap_times.size() - 1] - _tap_times[0]
		var avg_gap: float = total / float(_tap_times.size() - 1)
		if avg_gap > 0.25:
			var est_bpm: float = clampf(roundf(60.0 / avg_gap), 60.0, 220.0)
			_bpm_spin.value = est_bpm
			set_status("Tap BPM set to %d" % int(est_bpm))


# ------------------------------------------------------------------
# PUBLIC API (BACKWARDS COMPATIBLE + NEW OSU! FEATURES)
# ------------------------------------------------------------------

func set_desktop_shortcut_status(created: bool) -> void:
	if _desktop_shortcut_btn == null:
		return
	if created:
		_desktop_shortcut_btn.text = "✓ SHORTCUT ON DESKTOP (RECREATE)"
		NeonTheme.style_accent_button(_desktop_shortcut_btn, COL_EMERALD, false, 8)
	else:
		_desktop_shortcut_btn.text = "CREATE DESKTOP SHORTCUT"
		NeonTheme.style_accent_button(_desktop_shortcut_btn, COL_CYAN, false, 8)


func set_keybind_tab(tab_name: String) -> void:
	_cancel_listening()
	_active_keybind_tab = "dual_shield" if tab_name == "dual_shield" else "shooter"
	var is_s: bool = (_active_keybind_tab == "shooter")
	if _keybind_grid_shooter != null:
		_keybind_grid_shooter.visible = is_s
	if _keybind_preset_row != null:
		_keybind_preset_row.visible = is_s
	if _keybind_grid_shield != null:
		_keybind_grid_shield.visible = not is_s
	if _keybind_tab_shooter_btn != null:
		NeonTheme.style_accent_button(_keybind_tab_shooter_btn, COL_CYAN, is_s, 6)
	if _keybind_tab_shield_btn != null:
		NeonTheme.style_accent_button(_keybind_tab_shield_btn, COL_PINK, not is_s, 6)


func set_selected_mode(mode: String) -> void:
	_current_mode = "dual_shield" if mode == "dual_shield" else "shooter"
	for k in _mode_buttons.keys():
		var key: String = str(k)
		var btn: Button = _mode_buttons[k] as Button
		NeonTheme.style_accent_button(btn, COL_CYAN if key == "shooter" else COL_PINK, key == _current_mode, 8)
	if _key_overlay != null:
		_key_overlay.set_mode(_current_mode)
	set_keybind_tab(_current_mode)
	_update_lb_scope()


func set_selected_difficulty(diff: String) -> void:
	_current_difficulty = diff.to_lower()
	_update_lb_scope()
	_rebuild_carousel()


func _update_lb_scope() -> void:
	if _lb_scope_badge != null:
		var m_lbl: String = "DUAL SHIELD" if _current_mode == "dual_shield" else "SHOOTER"
		_lb_scope_badge.text = "%s · %s" % [m_lbl, _current_difficulty.to_upper()]


func update_keybinds_display(binds: Dictionary) -> void:
	_last_binds = binds.duplicate()
	_refresh_keybind_buttons()
	if _key_overlay != null:
		_key_overlay.set_key_labels([
			format_key_short(int(binds.get("shoot_1", KEY_1))),
			format_key_short(int(binds.get("shoot_2", KEY_2))),
			format_key_short(int(binds.get("shoot_3", KEY_3))),
			format_key_short(int(binds.get("shoot_4", KEY_4))),
		])


func set_audio_volumes(music_linear: float, sfx_linear: float, note_linear: float = -1.0) -> void:
	if _music_slider != null:
		var mv: float = clampf(music_linear * 100.0, 0.0, 100.0)
		_music_slider.set_value_no_signal(mv)
		_music_val_lbl.text = "%d%%" % int(roundf(mv))
	if _sfx_slider != null:
		var sv: float = clampf(sfx_linear * 100.0, 0.0, 100.0)
		_sfx_slider.set_value_no_signal(sv)
		_sfx_val_lbl.text = "%d%%" % int(roundf(sv))
	if note_linear >= 0.0 and _note_slider != null:
		var nv: float = clampf(note_linear * 100.0, 0.0, 100.0)
		_note_slider.set_value_no_signal(nv)
		_note_val_lbl.text = "%d%%" % int(roundf(nv))
	if _mute_btn != null:
		var muted: bool = (music_linear <= 0.001)
		_mute_btn.text = "♪ OFF" if muted else "♪ ON"
		NeonTheme.style_accent_button(_mute_btn, COL_CRIMSON if muted else COL_CYAN, false, 6)


func set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled
	if _reduced_motion_check != null:
		_reduced_motion_check.set_pressed_no_signal(enabled)
	if _main_emblem != null:
		_main_emblem.reduced_motion = enabled
	if _ss_play_emblem != null:
		_ss_play_emblem.reduced_motion = enabled


func set_show_lyrics(enabled: bool) -> void:
	if _show_lyrics_check != null:
		_show_lyrics_check.set_pressed_no_signal(enabled)


func set_mods(no_fail: bool, relax_empty: bool, speed_scale: float) -> void:
	_no_fail = no_fail
	_relax_empty = relax_empty
	_speed_scale = 0.75 if speed_scale < 0.88 else (1.25 if speed_scale > 1.12 else 1.0)
	if _mod_nofail_btn != null:
		_mod_nofail_btn.text = "NO-FAIL: ON" if _no_fail else "NO-FAIL"
		NeonTheme.style_accent_button(_mod_nofail_btn, COL_EMERALD if _no_fail else NeonTheme.COL_BORDER_DIM, _no_fail, 6)
	if _mod_relax_btn != null:
		_mod_relax_btn.text = "NO EMPTY: ON" if _relax_empty else "NO EMPTY MISS"
		NeonTheme.style_accent_button(_mod_relax_btn, COL_CYAN if _relax_empty else NeonTheme.COL_BORDER_DIM, _relax_empty, 6)
	if _mod_speed_btn != null:
		var sp_txt: String = "0.75×" if _speed_scale < 0.88 else ("1.25×" if _speed_scale > 1.12 else "1.0×")
		_mod_speed_btn.text = "SPEED %s" % sp_txt
		NeonTheme.style_accent_button(_mod_speed_btn, COL_AMBER if _speed_scale != 1.0 else NeonTheme.COL_BORDER_DIM, _speed_scale != 1.0, 6)
	if _set_nofail_check != null:
		_set_nofail_check.set_pressed_no_signal(_no_fail)
	if _set_relax_check != null:
		_set_relax_check.set_pressed_no_signal(_relax_empty)
	for k in _speed_btns.keys():
		var sv: float = float(k)
		var btn: Button = _speed_btns[k] as Button
		NeonTheme.style_accent_button(btn, COL_AMBER, absf(sv - _speed_scale) < 0.05, 6)


func set_track_list(entries: Array, selected_id: String) -> void:
	_track_entries = entries.duplicate(true)
	_selected_track_id = selected_id
	_rebuild_carousel()


func set_track_telemetry(bpm: float, duration: float, notes: int, nps: float, source_tag: String, source_color: Color) -> void:
	_bpm_spin.set_value_no_signal(clampf(bpm, 60.0, 220.0))
	_badge_len.text = _format_time(duration)
	_badge_notes.text = "%d NOTES" % notes
	_badge_nps.text = "%.2f NPS" % nps
	var stars: float = clampf(nps * 1.15, 0.8, 7.5)
	_badge_stars.text = "★ %.1f" % stars
	_ss_source_badge.text = source_tag
	_ss_source_badge.add_theme_stylebox_override("normal", NeonTheme.make_badge_style(source_color, 0.24))
	if _ticker_track_lbl != null:
		_ticker_track_lbl.text = "♪  NOW PLAYING: %s — %d BPM" % [_ss_title_lbl.text, int(roundf(bpm))]


func set_leaderboard_entries(entries: Array) -> void:
	if _lb_list == null:
		return
	for c in _lb_list.get_children():
		c.queue_free()
	if entries.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "NO LOCAL RECORDS YET\nPLAY TO SET #1!"
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", 13)
		empty_lbl.add_theme_color_override("font_color", COL_MUTED)
		_lb_list.add_child(empty_lbl)
		return
	for i in range(mini(5, entries.size())):
		var e: Dictionary = entries[i] as Dictionary
		var row_card: PanelContainer = PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", NeonTheme.make_card_style(COL_PINK if i == 0 else NeonTheme.COL_BORDER_DIM, 0.82, 10.0, 6.0))
		_lb_list.add_child(row_card)
		var rh: HBoxContainer = HBoxContainer.new()
		rh.add_theme_constant_override("separation", 10)
		row_card.add_child(rh)
		var idx_lbl: Label = Label.new()
		idx_lbl.text = "#%d" % (i + 1)
		idx_lbl.custom_minimum_size = Vector2(26.0, 0.0)
		idx_lbl.add_theme_color_override("font_color", COL_AMBER if i == 0 else COL_MUTED)
		rh.add_child(idx_lbl)
		var rk: String = str(e.get("rank", "D"))
		rh.add_child(_make_badge_lbl(rk, COL_AMBER if rk == "SS" else (COL_CYAN if rk == "S" else COL_EMERALD)))
		var sc_l: Label = Label.new()
		sc_l.text = _format_score(int(e.get("score", 0)))
		sc_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rh.add_child(sc_l)
		var ac_l: Label = Label.new()
		ac_l.text = "%.1f%%" % float(e.get("accuracy", 0.0))
		ac_l.add_theme_color_override("font_color", COL_MUTED)
		rh.add_child(ac_l)
		var cb_l: Label = Label.new()
		cb_l.text = "%dx" % int(e.get("max_combo", 0))
		cb_l.add_theme_color_override("font_color", COL_CYAN)
		rh.add_child(cb_l)


func set_status(text: String, is_error: bool = false) -> void:
	if _status_label == null:
		return
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", COL_CRIMSON if is_error else COL_MUTED)


func update_menu_pulse(energy: float) -> void:
	if _main_emblem != null and _main_menu_screen.visible:
		_main_emblem.set_pulse(energy)
	if _ss_play_emblem != null and _song_select_screen.visible:
		_ss_play_emblem.set_pulse(energy)


func update_live_key(lane_or_red: int, active: bool, is_shield: bool = false, shield_dir: String = "", count_event: bool = false) -> void:
	if _key_overlay == null:
		return
	if is_shield:
		_key_overlay.set_shield_state(lane_or_red == 1, shield_dir, count_event)
	else:
		_key_overlay.set_lane_state(lane_or_red, active, count_event)


func show_title() -> void:
	var leaving_ss: bool = (_song_select_screen != null and _song_select_screen.visible)
	replace_screen(_main_menu_screen, _menu_play_btn)
	_countdown_label.visible = false
	if leaving_ss:
		main_menu_returned.emit()


func show_song_select() -> void:
	_rebuild_carousel()
	replace_screen(_song_select_screen, _ss_active_focus_btn if _ss_active_focus_btn != null else _ss_play_emblem)
	_countdown_label.visible = false


func show_gameplay(track_name: String, difficulty: String = "normal", mode: String = "") -> void:
	if mode != "":
		set_selected_mode(mode)
	var m_txt: String = "DUAL SHIELD" if _current_mode == "dual_shield" else "4×4 SHOOTER"
	var mod_tags: Array[String] = []
	if _no_fail:
		mod_tags.append("NO-FAIL")
	if _relax_empty:
		mod_tags.append("RELAX")
	if _speed_scale < 0.88:
		mod_tags.append("0.75×")
	elif _speed_scale > 1.12:
		mod_tags.append("1.25×")
	var suffix: String = ("  ·  " + " ".join(mod_tags)) if not mod_tags.is_empty() else ""
	_hud_context_lbl.text = "%s  ·  %s  ·  %s%s" % [track_name.to_upper(), m_txt, difficulty.to_upper(), suffix]
	_pause_context_lbl.text = _hud_context_lbl.text
	_res_title_lbl.text = track_name.to_upper()
	_res_mode_badge.text = "%s · %s" % [m_txt, difficulty.to_upper()]
	_last_combo_seen = 0
	if _combo_label != null:
		_combo_label.add_theme_color_override("font_color", COL_WHITE)
	if _streak_badge != null:
		_streak_badge.visible = false
	if _key_overlay != null:
		_key_overlay.reset_counts()
	replace_screen(_gameplay_hud, null)


func show_countdown(text: String) -> void:
	_countdown_label.visible = text != ""
	_countdown_label.text = text


func show_pause(is_paused: bool) -> void:
	if is_paused:
		if not _screen_stack.has(_pause_panel):
			push_screen(_pause_panel, _pause_resume_btn)
	else:
		if _screen_stack.has(_settings_panel):
			pop_screen()
		if _screen_stack.has(_pause_panel):
			pop_screen()


func open_keybinds(_return_to: String = "") -> void:
	if _screen_stack.has(_settings_panel):
		return
	push_screen(_settings_panel, _music_slider)


func close_keybinds() -> void:
	if _screen_stack.has(_settings_panel):
		pop_screen()


func is_keybinds_open() -> bool:
	return _settings_panel != null and _settings_panel.visible


func is_song_select_open() -> bool:
	return _song_select_screen != null and _song_select_screen.visible


func is_main_menu_open() -> bool:
	return _main_menu_screen != null and _main_menu_screen.visible


# ------------------------------------------------------------------
# EVENT-DRIVEN HUD SLOTS
# ------------------------------------------------------------------

func on_score_changed(score: int, combo: int, multiplier: int, accuracy: float, rank: String) -> void:
	_score_label.text = _format_score(score)
	_combo_label.text = "%dx" % combo
	_mult_label.text = "×%d" % multiplier
	var m_col: Color = COL_WHITE if multiplier == 1 else (COL_CYAN if multiplier == 2 else (COL_AMBER if multiplier == 4 else COL_PINK))
	_mult_label.add_theme_stylebox_override("normal", NeonTheme.make_badge_style(m_col, 0.25))
	_acc_label.text = "%.2f%%" % accuracy
	_rank_badge.text = rank
	var r_col: Color = COL_AMBER if rank == "SS" else (COL_CYAN if rank == "S" else (COL_EMERALD if rank == "A" else COL_PINK))
	_rank_badge.add_theme_stylebox_override("normal", NeonTheme.make_badge_style(r_col, 0.25))

	if _combo_label != null and _streak_badge != null:
		if combo >= 50:
			_combo_label.add_theme_color_override("font_color", COL_PINK)
			_streak_badge.text = "OVERDRIVE"
			_streak_badge.add_theme_stylebox_override("normal", NeonTheme.make_badge_style(COL_PINK, 0.34))
			_streak_badge.visible = true
		elif combo >= 25:
			var flame_c: Color = Color("#FF6B1A")
			_combo_label.add_theme_color_override("font_color", flame_c)
			_streak_badge.text = "BLAZING"
			_streak_badge.add_theme_stylebox_override("normal", NeonTheme.make_badge_style(flame_c, 0.32))
			_streak_badge.visible = true
		elif combo >= 10:
			_combo_label.add_theme_color_override("font_color", COL_AMBER)
			_streak_badge.text = "ON FIRE"
			_streak_badge.add_theme_stylebox_override("normal", NeonTheme.make_badge_style(COL_AMBER, 0.28))
			_streak_badge.visible = true
		else:
			_combo_label.add_theme_color_override("font_color", COL_WHITE)
			_streak_badge.visible = false

	if combo > _last_combo_seen and _combo_box != null and not _reduced_motion:
		if _combo_tween != null and _combo_tween.is_valid():
			_combo_tween.kill()
		_combo_box.offset_transform_scale = Vector2(1.16, 1.16)
		_combo_tween = create_tween()
		_combo_tween.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_combo_tween.tween_property(_combo_box, "offset_transform_scale", Vector2.ONE, 0.11)
	_last_combo_seen = combo


func on_hp_changed(hp: float, max_hp: float = 100.0) -> void:
	var ratio: float = clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	_hp_bar.ratio = ratio
	var is_low: bool = ratio <= 0.25
	_hp_label.text = "%d%%" % int(roundf(ratio * 100.0))
	_hp_crit_badge.visible = is_low
	var hp_col: Color = COL_CRIMSON if is_low else (COL_AMBER if ratio <= 0.50 else COL_CYAN)
	_hp_label.add_theme_color_override("font_color", hp_col)
	var fill_sb: StyleBoxFlat = NeonTheme.make_button_style(hp_col, hp_col, 0, 6)
	fill_sb.content_margin_top = 0.0
	fill_sb.content_margin_bottom = 0.0
	_hp_bar.add_theme_stylebox_override("fill", fill_sb)


func on_offset_changed(offset_ms: int) -> void:
	var sign_str: String = "+" if offset_ms > 0 else ""
	if _settings_offset_lbl != null:
		_settings_offset_lbl.text = "%s%d ms" % [sign_str, offset_ms]
	if _offset_toast != null:
		_offset_toast.text = "SYNC OFFSET: %s%d ms" % [sign_str, offset_ms]
		_offset_toast.visible = true
		_offset_toast.modulate.a = 1.0
		_offset_toast_timer = 1.8


func on_progress_changed(elapsed: float, total: float) -> void:
	if _progress_ring != null:
		_progress_ring.set_ratio(elapsed / maxf(total, 1.0))


func show_results(
	is_game_over: bool,
	rank: String,
	score: int,
	max_combo: int,
	accuracy: float,
	perfect: int,
	great: int,
	hit: int,
	miss: int,
	difficulty: String = "normal",
	is_new_record: bool = false
) -> void:
	var effective_rank: String = "F" if is_game_over else rank
	_res_outcome_badge.text = "✕ STAGE FAILED" if is_game_over else "✓ STAGE CLEAR"
	_res_outcome_badge.add_theme_stylebox_override("normal", NeonTheme.make_badge_style(COL_CRIMSON if is_game_over else COL_EMERALD, 0.25))
	_res_mode_badge.text = "%s · %s" % [("DUAL SHIELD" if _current_mode == "dual_shield" else "4×4 SHOOTER"), difficulty.to_upper()]
	_res_score_val.text = _format_score(score)
	if is_new_record:
		_res_new_record_badge.text = "★ NEW RECORD!"
		_res_new_record_badge.add_theme_stylebox_override("normal", NeonTheme.make_badge_style(COL_AMBER, 0.30))
		_res_new_record_badge.visible = true
	elif score > 0 or not is_game_over:
		_res_new_record_badge.text = "✓ RECORD SAVED"
		_res_new_record_badge.add_theme_stylebox_override("normal", NeonTheme.make_badge_style(COL_EMERALD, 0.28))
		_res_new_record_badge.visible = true
	else:
		_res_new_record_badge.visible = false
	_res_combo_val.text = "%dx" % max_combo
	_res_fc_badge.visible = (miss == 0 and not is_game_over)
	_res_acc_val.text = "%.2f%%" % accuracy

	(_res_judgements["perfect"] as Label).text = str(perfect)
	(_res_judgements["great"] as Label).text = str(great)
	(_res_judgements["hit"] as Label).text = str(hit)
	(_res_judgements["miss"] as Label).text = str(miss)

	var sub: String = "FAILED" if is_game_over else ("FULL COMBO" if miss == 0 else "STAGE CLEAR")
	_res_emblem.set_rank(effective_rank, sub)

	replace_screen(_results_panel, _res_back_btn)
	_countdown_label.visible = false
