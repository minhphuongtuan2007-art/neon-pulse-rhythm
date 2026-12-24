extends Node2D

signal score_changed(score: int, combo: int, multiplier: int, accuracy: float, rank: String)
signal hp_changed(hp: float, max_hp: float)
signal offset_changed(offset_ms: int)
signal progress_changed(elapsed: float, total: float)

enum GameState {
	TITLE,
	COUNTDOWN,
	PLAYING,
	PAUSED,
	RESULTS,
}

const PERFECT_WINDOW: float = 0.110
const GREAT_WINDOW: float = 0.260
const MISS_WINDOW: float = 0.180
const DOUBLE_SYNC_WINDOW: float = 0.320
const EMPTY_SHOT_GRACE: float = 0.100
const SHIELD_LATE_GRACE: float = 0.130
const SETTINGS_PATH: String = "user://settings.cfg"
const USER_SONGS_DIR: String = "user://songs"

const DEFAULT_KEYBINDS: Dictionary = {
	"aim_up": KEY_W,
	"aim_right": KEY_D,
	"aim_down": KEY_S,
	"aim_left": KEY_A,
	"red_up": KEY_UP,
	"red_right": KEY_RIGHT,
	"red_down": KEY_DOWN,
	"red_left": KEY_LEFT,
	"shoot_1": KEY_1,
	"shoot_2": KEY_2,
	"shoot_3": KEY_3,
	"shoot_4": KEY_4,
	"pause": KEY_P,
	"restart": KEY_R,
}

const ALT_KEYBINDS: Dictionary = {
	"aim_up": KEY_UP,
	"aim_right": KEY_RIGHT,
	"aim_down": KEY_DOWN,
	"aim_left": KEY_LEFT,
	"shoot_1": KEY_KP_1,
	"shoot_2": KEY_KP_2,
	"shoot_3": KEY_KP_3,
	"shoot_4": KEY_KP_4,
	"pause": KEY_ESCAPE,
}

@onready var arena: ArenaRenderer = $Arena
@onready var hud: NeonHUD = $HUDLayer
@onready var camera: Camera2D = $Camera2D
@onready var music_player: AudioStreamPlayer = $MusicPlayer
@onready var sfx_shoot: AudioStreamPlayer = $SfxShoot
@onready var sfx_hit: AudioStreamPlayer = $SfxHit
@onready var sfx_miss: AudioStreamPlayer = $SfxMiss
@onready var sfx_ui: AudioStreamPlayer = $SfxUi
@onready var file_dialog: FileDialog = $Mp3FileDialog

var _state: GameState = GameState.TITLE
var _game_mode: String = "shooter" # "shooter" | "dual_shield"
var _difficulty: String = "easy"
var _custom_mp3_path: String = ""
var _custom_mp3_stream: AudioStreamMP3 = null
var _custom_bpm: float = 128.0
var _user_overrode_bpm: bool = false
var _mp3_analysis_cache: Dictionary = {}
var _saved_track_bpms: Dictionary = {}
var _demo_stream: AudioStreamWAV = null
var _chart: Dictionary = {}
var _runtime_notes: Array = []
var _shield_notes: Array = []
var _telegraphs: Array = []
var _held_lanes: Dictionary = {1: false, 2: false, 3: false, 4: false}
var _blue_dir: String = "UP"
var _red_dir: String = "RIGHT"

var _offset_sec: float = 0.0
var _music_vol: float = 1.0
var _saved_music_vol: float = 1.0
var _sfx_vol: float = 0.75
var _note_vol: float = 0.90
var _reduced_motion: bool = false
var _show_lyrics: bool = true
var _active_lyrics_source: String = "none"
var _no_fail: bool = false
var _relax_empty: bool = false
var _speed_scale: float = 1.0
var _desktop_shortcut_created: bool = false
var _last_hit_time_by_lane: Dictionary = {1: -10.0, 2: -10.0, 3: -10.0, 4: -10.0}
var _score_store: ScoreStore = null
var _last_hud_time: float = -1.0
var _library_tracks: Array = []
var _selected_track_id: String = "demo"
var _keybinds: Dictionary = {}
var _song_time: float = 0.0
var _max_song_time: float = 0.0
var _duration: float = 45.0
var _approach_time: float = 1.7
var _bpm: float = 128.0

var _countdown_timer: float = 0.0
var _last_countdown_int: int = 3
var _resuming_from_pause: bool = false
var _paused_song_time: float = 0.0
var _shake_strength: float = 0.0
var _is_previewing: bool = false
var _preview_start_sec: float = 0.0
var _preview_end_sec: float = 0.0
var _preview_fade: float = 0.0

var _score: int = 0
var _combo: int = 0
var _max_combo: int = 0
var _streak_heal_counter: int = 0
var _hp: float = 100.0
var _perfect: int = 0
var _great: int = 0
var _good: int = 0
var _miss: int = 0

var _spectrum: AudioEffectSpectrumAnalyzerInstance = null
var _sfx_beep_low: AudioStreamWAV = null
var _sfx_beep_high: AudioStreamWAV = null


func _ready() -> void:
	_score_store = ScoreStore.new()
	_load_settings()

	# Synthesize built-in neon SFX & 128 BPM demo synthwave track
	_demo_stream = SynthAudio.build_demo_track()
	sfx_shoot.stream = SynthAudio.build_sfx_shoot()
	sfx_hit.stream = SynthAudio.build_sfx_hit()
	sfx_miss.stream = SynthAudio.build_sfx_miss()
	_sfx_beep_low = SynthAudio.build_sfx_countdown(false)
	_sfx_beep_high = SynthAudio.build_sfx_countdown(true)
	sfx_ui.stream = _sfx_beep_low

	var music_bus_idx: int = AudioServer.get_bus_index("Music")
	if music_bus_idx >= 0 and AudioServer.get_bus_effect_count(music_bus_idx) > 0:
		_spectrum = AudioServer.get_bus_effect_instance(music_bus_idx, 0) as AudioEffectSpectrumAnalyzerInstance

	# Connect event-driven HUD signals (game -> HUD)
	score_changed.connect(hud.on_score_changed)
	hp_changed.connect(hud.on_hp_changed)
	offset_changed.connect(hud.on_offset_changed)
	progress_changed.connect(hud.on_progress_changed)

	# Connect HUD interaction signals (HUD -> game)
	hud.play_requested.connect(start_game)
	hud.song_select_requested.connect(_on_song_select_opened)
	hud.main_menu_returned.connect(stop_song_preview)
	hud.load_mp3_requested.connect(func() -> void: file_dialog.popup())
	hud.track_selected.connect(_on_track_selected)
	hud.track_delete_requested.connect(remove_saved_track)
	hud.mode_changed.connect(set_game_mode)
	hud.difficulty_changed.connect(_on_difficulty_changed)
	hud.bpm_changed.connect(_on_bpm_changed)
	hud.music_volume_changed.connect(set_music_volume)
	hud.sfx_volume_changed.connect(set_sfx_volume)
	hud.note_volume_changed.connect(set_note_volume)
	hud.mute_toggled.connect(_toggle_mute)
	hud.reduced_motion_changed.connect(set_reduced_motion)
	hud.show_lyrics_changed.connect(set_show_lyrics)
	hud.no_fail_changed.connect(set_no_fail)
	hud.relax_empty_changed.connect(set_relax_empty)
	hud.speed_scale_changed.connect(set_speed_scale)
	hud.offset_step_requested.connect(_step_offset)
	hud.resume_requested.connect(_toggle_pause)
	hud.restart_requested.connect(_on_pause_retry_requested)
	hud.title_requested.connect(_return_to_song_select)
	hud.quit_requested.connect(func() -> void: get_tree().quit())
	hud.keybind_changed.connect(set_keybind)
	hud.keybinds_preset_requested.connect(apply_keybind_preset)
	hud.keybinds_reset_requested.connect(reset_keybinds)
	hud.desktop_shortcut_requested.connect(_on_desktop_shortcut_requested)

	# Native OS file picker & drag-and-drop MP3 support (multi-file enabled)
	file_dialog.use_native_dialog = true
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	var music_dir: String = OS.get_system_dir(OS.SYSTEM_DIR_MUSIC)
	if music_dir.is_empty() or not DirAccess.dir_exists_absolute(music_dir):
		music_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if not music_dir.is_empty():
		file_dialog.current_dir = music_dir
	file_dialog.file_selected.connect(_on_mp3_selected)
	file_dialog.files_selected.connect(_on_files_dropped)
	var win: Window = get_window()
	if win != null:
		win.files_dropped.connect(_on_files_dropped)

	_apply_audio_volumes()
	hud.set_reduced_motion(_reduced_motion)
	arena.reduced_motion = _reduced_motion
	hud.set_show_lyrics(_show_lyrics)
	arena.show_lyrics = _show_lyrics
	hud.set_mods(_no_fail, _relax_empty, _speed_scale)
	hud.set_desktop_shortcut_status(_desktop_shortcut_created)
	hud.set_selected_difficulty(_difficulty)
	_scan_song_library()
	_apply_keybinds_to_ui()
	offset_changed.emit(int(roundf(_offset_sec * 1000.0)))
	_rebuild_active_chart()
	_refresh_leaderboard_and_ranks()
	_center_camera()
	_sync_arena_idle()
	if OS.has_feature("windows") and not OS.has_feature("editor") and not is_store_packaged() and DisplayServer.get_name() != "headless" and not _desktop_shortcut_created:
		call_deferred("_auto_create_desktop_shortcut")
	print("NEON_PULSE_READY")


func _center_camera() -> void:
	if camera != null:
		camera.position = get_viewport_rect().size * 0.5


func _load_settings() -> void:
	_keybinds = DEFAULT_KEYBINDS.duplicate()
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(SETTINGS_PATH) == OK:
		_offset_sec = clampf(float(cfg.get_value("audio", "offset_sec", 0.0)), -0.25, 0.25)
		_music_vol = clampf(float(cfg.get_value("audio", "music_vol", 1.0)), 0.0, 1.0)
		_sfx_vol = clampf(float(cfg.get_value("audio", "sfx_vol", 0.75)), 0.0, 1.0)
		_note_vol = clampf(float(cfg.get_value("audio", "note_vol", 0.90)), 0.0, 1.0)
		_reduced_motion = bool(cfg.get_value("ui", "reduced_motion", false))
		_show_lyrics = bool(cfg.get_value("ui", "show_lyrics", true))
		_no_fail = bool(cfg.get_value("mods", "no_fail", false))
		_relax_empty = bool(cfg.get_value("mods", "relax_empty", false))
		_speed_scale = _snap_speed_scale(float(cfg.get_value("mods", "speed_scale", 1.0)))
		_desktop_shortcut_created = bool(cfg.get_value("app", "desktop_shortcut_created", false))
		for k in DEFAULT_KEYBINDS.keys():
			var action: String = str(k)
			var default_code: int = int(DEFAULT_KEYBINDS[k])
			_keybinds[action] = int(cfg.get_value("keybinds", action, default_code))
		if cfg.has_section("track_bpm"):
			for bk in cfg.get_section_keys("track_bpm"):
				_saved_track_bpms[str(bk)] = clampf(float(cfg.get_value("track_bpm", bk, 128.0)), 60.0, 220.0)


func _save_settings() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "offset_sec", _offset_sec)
	cfg.set_value("audio", "music_vol", _music_vol)
	cfg.set_value("audio", "sfx_vol", _sfx_vol)
	cfg.set_value("audio", "note_vol", _note_vol)
	cfg.set_value("ui", "reduced_motion", _reduced_motion)
	cfg.set_value("ui", "show_lyrics", _show_lyrics)
	cfg.set_value("mods", "no_fail", _no_fail)
	cfg.set_value("mods", "relax_empty", _relax_empty)
	cfg.set_value("mods", "speed_scale", _speed_scale)
	cfg.set_value("app", "desktop_shortcut_created", _desktop_shortcut_created)
	for k in _keybinds.keys():
		var action: String = str(k)
		cfg.set_value("keybinds", action, int(_keybinds[k]))
	for bk in _saved_track_bpms.keys():
		cfg.set_value("track_bpm", str(bk), float(_saved_track_bpms[bk]))
	cfg.save(SETTINGS_PATH)


func set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled
	if hud != null:
		hud.set_reduced_motion(enabled)
	if arena != null:
		arena.reduced_motion = enabled
	_save_settings()


func set_show_lyrics(enabled: bool) -> void:
	_show_lyrics = enabled
	if hud != null:
		hud.set_show_lyrics(enabled)
	if arena != null:
		arena.show_lyrics = enabled
		if not enabled:
			arena.lyrics_active = false
		elif _state == GameState.PLAYING or _is_previewing:
			arena.lyrics_active = true
	_save_settings()


func _load_lyrics_for_active_track() -> void:
	var res: Dictionary = LyricsLoader.load_for_track(_custom_mp3_path, _chart, _duration)
	_active_lyrics_source = str(res.get("source", "none"))
	if arena != null:
		arena.set_lyrics(res.get("lines", []) as Array)


func import_lrc_for_current_track(lrc_path: String) -> bool:
	if _custom_mp3_path.is_empty():
		if hud != null:
			hud.set_status("Select a custom .mp3 track first, then drop its .lrc lyrics file.", true)
		return false
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(lrc_path)
	if bytes.is_empty():
		if hud != null:
			hud.set_status("Failed to read .lrc file: " + lrc_path.get_file(), true)
		return false
	var dst_lrc: String = _custom_mp3_path.get_basename() + ".lrc"
	var wf: FileAccess = FileAccess.open(dst_lrc, FileAccess.WRITE)
	if wf == null:
		return false
	wf.store_buffer(bytes)
	wf.close()
	_load_lyrics_for_active_track()
	if hud != null:
		hud.set_status("Attached synced lyrics (%d lines) to %s!" % [arena.lyric_lines.size(), _custom_mp3_path.get_file()])
	return true


static func is_store_packaged() -> bool:
	return OS.get_executable_path().replace("\\", "/").to_lower().contains("/windowsapps/")


func _auto_create_desktop_shortcut() -> void:
	create_desktop_shortcut()


func _on_desktop_shortcut_requested() -> void:
	var ok: bool = create_desktop_shortcut()
	if ok and hud != null:
		hud.set_desktop_shortcut_status(true)


func create_desktop_shortcut() -> bool:
	if not OS.has_feature("windows") or is_store_packaged() or DisplayServer.get_name() == "headless":
		return false
	var exe_norm: String = ""
	if not OS.has_feature("editor"):
		exe_norm = OS.get_executable_path().replace("\\", "/")
	else:
		var cand: String = ProjectSettings.globalize_path("res://exports/windows/NeonPulse4x4.exe").replace("\\", "/")
		if not FileAccess.file_exists(cand):
			return false
		exe_norm = cand
	if exe_norm.is_empty():
		return false
	var exe_dir_norm: String = exe_norm.get_base_dir()
	var ico_norm: String = exe_dir_norm.path_join("NeonPulse4x4.ico")
	var exe_win: String = exe_norm.replace("/", "\\")
	var dir_win: String = exe_dir_norm.replace("/", "\\")
	var icon_win: String = ico_norm.replace("/", "\\") if FileAccess.file_exists(ico_norm) else (exe_win + ",0")
	var esc_exe: String = exe_win.replace("'", "''")
	var esc_dir: String = dir_win.replace("'", "''")
	var esc_icon: String = icon_win.replace("'", "''")
	var ps_script: String = (
		"$ErrorActionPreference = 'Stop'; "
		+ "$desk = [Environment]::GetFolderPath('Desktop'); "
		+ "$lnk = Join-Path $desk 'Pulse Break 4x4.lnk'; "
		+ "$ws = New-Object -ComObject WScript.Shell; "
		+ "$s = $ws.CreateShortcut($lnk); "
		+ "$s.TargetPath = '%s'; " % esc_exe
		+ "$s.WorkingDirectory = '%s'; " % esc_dir
		+ "$s.IconLocation = '%s'; " % esc_icon
		+ "$s.Description = 'Pulse Break 4 Rhythm Game'; "
		+ "$s.Save()"
	)
	var b64: String = Marshalls.raw_to_base64(ps_script.to_utf16_buffer())
	var out: Array = []
	var code: int = OS.execute("powershell.exe", ["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-EncodedCommand", b64], out, true)
	if code == 0:
		_desktop_shortcut_created = true
		_save_settings()
		if hud != null:
			hud.set_desktop_shortcut_status(true)
		return true
	return false


func _snap_speed_scale(val: float) -> float:
	if val < 0.88:
		return 0.75
	if val > 1.12:
		return 1.25
	return 1.0


func set_no_fail(enabled: bool) -> void:
	_no_fail = enabled
	if hud != null:
		hud.set_mods(_no_fail, _relax_empty, _speed_scale)
	_save_settings()


func set_relax_empty(enabled: bool) -> void:
	_relax_empty = enabled
	if hud != null:
		hud.set_mods(_no_fail, _relax_empty, _speed_scale)
	_save_settings()


func set_speed_scale(scale_val: float) -> void:
	_speed_scale = _snap_speed_scale(scale_val)
	if _state == GameState.PLAYING or _state == GameState.COUNTDOWN:
		music_player.pitch_scale = _speed_scale
	if hud != null:
		hud.set_mods(_no_fail, _relax_empty, _speed_scale)
	_save_settings()


func get_mods() -> Dictionary:
	return {"no_fail": _no_fail, "relax_empty": _relax_empty, "speed_scale": _speed_scale}


func _get_miss_hp_damage() -> float:
	match _difficulty:
		"easy":
			return 4.0
		"hard":
			return 8.0
		_:
			return 6.0


func _toggle_mute() -> void:
	if _music_vol > 0.001:
		_saved_music_vol = _music_vol
		set_music_volume(0.0)
	else:
		set_music_volume(_saved_music_vol if _saved_music_vol > 0.05 else 1.0)
	if hud != null:
		hud.set_audio_volumes(_music_vol, _sfx_vol, _note_vol)


func _refresh_leaderboard_and_ranks() -> void:
	if _score_store == null or hud == null:
		return
	for item in _library_tracks:
		var td: Dictionary = item as Dictionary
		var tid: String = str(td.get("id", "demo"))
		td["best_rank"] = _score_store.get_best_rank_any_difficulty(tid, _game_mode)
		td["diff_ranks"] = {
			"easy": _score_store.get_best_rank(tid, _game_mode, "easy"),
			"normal": _score_store.get_best_rank(tid, _game_mode, "normal"),
			"hard": _score_store.get_best_rank(tid, _game_mode, "hard"),
		}
	hud.set_track_list(_library_tracks, _selected_track_id)
	hud.set_leaderboard_entries(_score_store.get_scores(_selected_track_id, _game_mode, _difficulty))


func set_music_volume(linear_val: float) -> void:
	_music_vol = clampf(linear_val, 0.0, 1.0)
	_apply_bus_volume("Music", _music_vol)
	_save_settings()


func set_sfx_volume(linear_val: float) -> void:
	_sfx_vol = clampf(linear_val, 0.0, 1.0)
	_apply_bus_volume("SFX", _sfx_vol)
	_save_settings()


func set_note_volume(linear_val: float) -> void:
	_note_vol = clampf(linear_val, 0.0, 1.0)
	_apply_note_volume()
	if hud != null:
		hud.set_audio_volumes(_music_vol, _sfx_vol, _note_vol)
	_save_settings()


func _apply_note_volume() -> void:
	var db: float = linear_to_db(_note_vol) if _note_vol > 0.001 else -80.0
	if sfx_hit != null:
		sfx_hit.volume_db = db
	if sfx_shoot != null:
		sfx_shoot.volume_db = db


func _apply_bus_volume(bus_name: String, val: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, val <= 0.0)
	if val > 0.0:
		AudioServer.set_bus_volume_linear(idx, val)


func _apply_audio_volumes() -> void:
	_apply_bus_volume("Music", _music_vol)
	_apply_bus_volume("SFX", _sfx_vol)
	_apply_note_volume()
	if hud != null:
		hud.set_audio_volumes(_music_vol, _sfx_vol, _note_vol)


func _step_offset(delta_sec: float) -> void:
	_offset_sec = clampf(_offset_sec + delta_sec, -0.25, 0.25)
	_save_settings()
	offset_changed.emit(int(roundf(_offset_sec * 1000.0)))


func _scan_song_library() -> void:
	_library_tracks.clear()
	_library_tracks.append({"id": "demo", "label": "Neon Drive (Built-in Demo)", "path": "", "saved": false})
	var user_songs_abs: String = ProjectSettings.globalize_path(USER_SONGS_DIR)
	DirAccess.make_dir_recursive_absolute(user_songs_abs)
	var seen_paths: Dictionary = {}
	var scan_dirs: Array[String] = ["res://songs", USER_SONGS_DIR]
	if not OS.has_feature("editor"):
		var ext_songs_dir: String = OS.get_executable_path().get_base_dir().path_join("songs")
		scan_dirs.append(ext_songs_dir)
	for songs_dir in scan_dirs:
		var is_saved_dir: bool = (songs_dir == USER_SONGS_DIR)
		var dir: DirAccess = DirAccess.open(songs_dir)
		if dir == null:
			continue
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.to_lower().ends_with(".mp3"):
				var full_path: String = songs_dir.path_join(fname)
				var abs_path: String = ProjectSettings.globalize_path(full_path) if (songs_dir.begins_with("res://") or songs_dir.begins_with("user://")) else full_path
				var norm_key: String = abs_path.simplify_path().replace("\\", "/").to_lower()
				if not seen_paths.has(norm_key):
					seen_paths[norm_key] = true
					var display_title: String = fname.get_basename().replace("_", " ").capitalize()
					_library_tracks.append({
						"id": abs_path,
						"label": "%s (%s)" % [display_title, fname],
						"path": abs_path,
						"saved": is_saved_dir,
					})
			fname = dir.get_next()
		dir.list_dir_end()
	if hud != null:
		hud.set_track_list(_library_tracks, _selected_track_id)


func import_mp3_to_library(src_path: String) -> String:
	var user_songs_abs: String = ProjectSettings.globalize_path(USER_SONGS_DIR)
	DirAccess.make_dir_recursive_absolute(user_songs_abs)
	var fname: String = src_path.get_file()
	if fname.is_empty():
		return ""
	var dst_path: String = user_songs_abs.path_join(fname)
	var norm_src: String = src_path.simplify_path().replace("\\", "/").to_lower()
	var norm_dst: String = dst_path.simplify_path().replace("\\", "/").to_lower()
	if norm_src != norm_dst:
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(src_path)
		if bytes.is_empty():
			return ""
		var wf: FileAccess = FileAccess.open(dst_path, FileAccess.WRITE)
		if wf == null:
			return ""
		wf.store_buffer(bytes)
		wf.close()
		# Also copy any sibling .beatmap.json charts if present next to the imported MP3
		var src_base: String = src_path.get_basename()
		var dst_base: String = dst_path.get_basename()
		for suffix in [".beatmap.json", "_easy.beatmap.json", "_normal.beatmap.json", "_hard.beatmap.json", ".lrc"]:
			var s_chart: String = src_base + suffix
			if FileAccess.file_exists(s_chart):
				var c_bytes: PackedByteArray = FileAccess.get_file_as_bytes(s_chart)
				if not c_bytes.is_empty():
					var cf: FileAccess = FileAccess.open(dst_base + suffix, FileAccess.WRITE)
					if cf != null:
						cf.store_buffer(c_bytes)
						cf.close()
	return dst_path


func remove_saved_track(track_id: String) -> bool:
	var user_songs_abs: String = ProjectSettings.globalize_path(USER_SONGS_DIR).simplify_path().replace("\\", "/").to_lower()
	var norm_target: String = track_id.simplify_path().replace("\\", "/").to_lower()
	if not norm_target.begins_with(user_songs_abs + "/"):
		return false
	if not FileAccess.file_exists(track_id):
		return false
	var was_selected: bool = (_selected_track_id.simplify_path().replace("\\", "/").to_lower() == norm_target)
	if was_selected:
		stop_song_preview()
	var base_path: String = track_id.get_basename()
	var fname_key: String = track_id.get_file().to_lower()
	var removed_name: String = track_id.get_file()
	DirAccess.remove_absolute(track_id)
	for suffix in [".beatmap.json", "_easy.beatmap.json", "_normal.beatmap.json", "_hard.beatmap.json", ".lrc"]:
		var chart_path: String = base_path + suffix
		if FileAccess.file_exists(chart_path):
			DirAccess.remove_absolute(chart_path)
	for ck in _mp3_analysis_cache.keys():
		if str(ck).simplify_path().replace("\\", "/").to_lower().begins_with(norm_target):
			_mp3_analysis_cache.erase(ck)
	if _saved_track_bpms.has(fname_key):
		_saved_track_bpms.erase(fname_key)
		_save_settings()
	if was_selected:
		_selected_track_id = "demo"
		_custom_mp3_path = ""
		_custom_mp3_stream = null
		_user_overrode_bpm = false
	_scan_song_library()
	_rebuild_active_chart()
	_refresh_leaderboard_and_ranks()
	if hud != null:
		hud.set_status("Removed saved song: " + removed_name)
	return true


func _on_song_select_opened() -> void:
	_refresh_leaderboard_and_ranks()
	start_song_preview()


func _compute_preview_start_sec() -> float:
	var sections: Array = _chart.get("sections", []) as Array
	var max_start: float = maxf(0.0, _duration - 8.0)
	# Prefer first "drop" section
	for s_item in sections:
		var sd: Dictionary = s_item as Dictionary
		if str(sd.get("label", "")) == "drop":
			var st: float = float(sd.get("start", 0.0))
			if st >= 4.0 and st <= max_start:
				return st
	# Otherwise pick highest-energy section inside [4.0, duration - 8.0]
	var best_st: float = -1.0
	var best_e: float = -1.0
	for s_item in sections:
		var sd: Dictionary = s_item as Dictionary
		var st: float = float(sd.get("start", 0.0))
		var e: float = float(sd.get("energy", 0.0))
		if st >= 4.0 and st <= max_start and e > best_e:
			best_e = e
			best_st = st
	if best_st >= 0.0:
		return best_st
	return clampf(_duration * 0.28, 0.0, maxf(0.0, _duration - 10.0))


func start_song_preview() -> void:
	if _state != GameState.TITLE or music_player == null:
		return
	var stream: AudioStream = _custom_mp3_stream if _custom_mp3_stream != null else _demo_stream
	if stream == null:
		return
	_preview_start_sec = _compute_preview_start_sec()
	_preview_end_sec = minf(maxf(_duration - 0.5, _preview_start_sec + 4.0), _preview_start_sec + 20.0)
	music_player.stop()
	music_player.stream_paused = false
	music_player.pitch_scale = 1.0
	music_player.stream = stream
	music_player.volume_db = -30.0
	music_player.play(_preview_start_sec)
	_preview_fade = 0.0
	_is_previewing = true


func stop_song_preview() -> void:
	if _is_previewing:
		_is_previewing = false
		_preview_fade = 0.0
		if arena != null and _state != GameState.PLAYING:
			arena.lyrics_active = false
		if music_player != null:
			music_player.stop()
			music_player.volume_db = 0.0


func is_previewing() -> bool:
	return _is_previewing


func _on_track_selected(track_id: String) -> void:
	_selected_track_id = track_id
	if track_id == "demo" or track_id == "":
		_custom_mp3_path = ""
		_custom_mp3_stream = null
		_rebuild_active_chart()
		_refresh_leaderboard_and_ranks()
		start_song_preview()
		return
	var stream: AudioStreamMP3 = SynthAudio.load_mp3_file(track_id)
	if stream == null:
		hud.set_status("Failed to load MP3: " + track_id.get_file(), true)
		return
	_custom_mp3_path = track_id
	_custom_mp3_stream = stream
	var bpm_key: String = track_id.get_file().to_lower()
	if _saved_track_bpms.has(bpm_key):
		_custom_bpm = float(_saved_track_bpms[bpm_key])
		_user_overrode_bpm = true
	else:
		_user_overrode_bpm = false
	_rebuild_active_chart()
	_refresh_leaderboard_and_ranks()
	start_song_preview()


func set_keybind(action: String, keycode: int) -> void:
	if not DEFAULT_KEYBINDS.has(action):
		return
	var prev_code: int = int(_keybinds.get(action, DEFAULT_KEYBINDS[action]))
	var is_red_action: bool = action.begins_with("red_")
	var is_shoot_action: bool = action.begins_with("shoot_")
	# Swap only within the same control domain so Shooter (shoot_*) and Dual Shield (red_*) don't fight
	for k in _keybinds.keys():
		var other: String = str(k)
		if other == action or int(_keybinds[k]) != keycode:
			continue
		if is_red_action and other.begins_with("shoot_"):
			continue
		if is_shoot_action and other.begins_with("red_"):
			continue
		_keybinds[other] = prev_code
		break
	_keybinds[action] = keycode
	_save_settings()
	_apply_keybinds_to_ui()


func apply_keybind_preset(preset_name: String) -> void:
	match preset_name:
		"arrows_zxcv":
			_keybinds["aim_up"] = KEY_UP
			_keybinds["aim_right"] = KEY_RIGHT
			_keybinds["aim_down"] = KEY_DOWN
			_keybinds["aim_left"] = KEY_LEFT
			_keybinds["shoot_1"] = KEY_Z
			_keybinds["shoot_2"] = KEY_X
			_keybinds["shoot_3"] = KEY_C
			_keybinds["shoot_4"] = KEY_V
			_keybinds["pause"] = KEY_P
			_keybinds["restart"] = KEY_R
		"wasd_jkl":
			_keybinds["aim_up"] = KEY_W
			_keybinds["aim_right"] = KEY_D
			_keybinds["aim_down"] = KEY_S
			_keybinds["aim_left"] = KEY_A
			_keybinds["shoot_1"] = KEY_J
			_keybinds["shoot_2"] = KEY_K
			_keybinds["shoot_3"] = KEY_L
			_keybinds["shoot_4"] = KEY_SEMICOLON
			_keybinds["pause"] = KEY_P
			_keybinds["restart"] = KEY_R
		_:
			_keybinds = DEFAULT_KEYBINDS.duplicate()
	_save_settings()
	_apply_keybinds_to_ui()


func reset_keybinds() -> void:
	_keybinds = DEFAULT_KEYBINDS.duplicate()
	_save_settings()
	_apply_keybinds_to_ui()


func get_keybinds() -> Dictionary:
	return _keybinds.duplicate()


func resolve_action_for_keycode(keycode: int) -> String:
	if _game_mode == "dual_shield":
		for k in _keybinds.keys():
			var act: String = str(k)
			if act.begins_with("shoot_"):
				continue
			if int(_keybinds[k]) == keycode:
				return act
		if keycode == KEY_ESCAPE:
			return "pause"
		return ""

	for k in _keybinds.keys():
		var act_s: String = str(k)
		if act_s.begins_with("red_"):
			continue
		if int(_keybinds[k]) == keycode:
			return act_s
	for k in ALT_KEYBINDS.keys():
		if int(ALT_KEYBINDS[k]) == keycode:
			return str(k)
	return ""


func set_game_mode(mode: String) -> void:
	_game_mode = "dual_shield" if mode == "dual_shield" else "shooter"
	if arena != null:
		arena.game_mode = _game_mode
	if hud != null:
		hud.set_selected_mode(_game_mode)
	_apply_keybinds_to_ui()
	_refresh_leaderboard_and_ranks()


func set_blue_dir(dir_name: String) -> void:
	if _blue_dir == dir_name:
		return
	var old_blue: String = _blue_dir
	_blue_dir = dir_name
	# Auto-swap if moving onto Red's side so the two bars never overlap
	if _red_dir == dir_name:
		_red_dir = old_blue
	if arena != null:
		arena.blue_dir = _blue_dir
		arena.red_dir = _red_dir
	if hud != null:
		hud.update_live_key(0, true, true, _blue_dir, true)
		hud.update_live_key(1, true, true, _red_dir, false)


func set_red_dir(dir_name: String) -> void:
	if _red_dir == dir_name:
		return
	var old_red: String = _red_dir
	_red_dir = dir_name
	# Auto-swap if moving onto Blue's side so the two bars never overlap
	if _blue_dir == dir_name:
		_blue_dir = old_red
	if arena != null:
		arena.blue_dir = _blue_dir
		arena.red_dir = _red_dir
	if hud != null:
		hud.update_live_key(1, true, true, _red_dir, true)
		hud.update_live_key(0, true, true, _blue_dir, false)


func _apply_keybinds_to_ui() -> void:
	if hud != null:
		hud.update_keybinds_display(_keybinds)
	if arena != null:
		arena.lane_key_labels = [
			NeonHUD.format_key_short(int(_keybinds.get("shoot_1", KEY_1))),
			NeonHUD.format_key_short(int(_keybinds.get("shoot_2", KEY_2))),
			NeonHUD.format_key_short(int(_keybinds.get("shoot_3", KEY_3))),
			NeonHUD.format_key_short(int(_keybinds.get("shoot_4", KEY_4))),
		]
		arena.aim_key_labels = {
			"UP": NeonHUD.format_key_short(int(_keybinds.get("aim_up", KEY_W))),
			"RIGHT": NeonHUD.format_key_short(int(_keybinds.get("aim_right", KEY_D))),
			"DOWN": NeonHUD.format_key_short(int(_keybinds.get("aim_down", KEY_S))),
			"LEFT": NeonHUD.format_key_short(int(_keybinds.get("aim_left", KEY_A))),
		}


func _on_difficulty_changed(diff: String) -> void:
	_difficulty = diff.to_lower()
	_rebuild_active_chart()
	_refresh_leaderboard_and_ranks()


func _on_bpm_changed(bpm: float) -> void:
	_custom_bpm = clampf(bpm, 60.0, 220.0)
	_user_overrode_bpm = true
	if _custom_mp3_stream != null:
		var bpm_key: String = _custom_mp3_path.get_file().to_lower()
		if not bpm_key.is_empty():
			_saved_track_bpms[bpm_key] = _custom_bpm
			_save_settings()
		_rebuild_active_chart()


func _on_files_dropped(files: PackedStringArray) -> void:
	var mp3s: Array[String] = []
	var lrcs: Array[String] = []
	for fpath in files:
		var fl: String = fpath.to_lower()
		if fl.ends_with(".mp3"):
			mp3s.append(fpath)
		elif fl.ends_with(".lrc"):
			lrcs.append(fpath)
	for mp in mp3s:
		_on_mp3_selected(mp)
	for lr in lrcs:
		import_lrc_for_current_track(lr)
	if mp3s.is_empty() and lrcs.is_empty():
		hud.set_status("Please drop an .mp3 audio file or .lrc lyrics file.", true)


func _on_mp3_selected(path: String) -> void:
	if path.to_lower().ends_with(".lrc"):
		import_lrc_for_current_track(path)
		return
	var stream: AudioStreamMP3 = SynthAudio.load_mp3_file(path)
	if stream == null:
		hud.set_status("Failed to load MP3: " + path.get_file(), true)
		return
	var saved_path: String = import_mp3_to_library(path)
	var final_path: String = saved_path if not saved_path.is_empty() else path
	_custom_mp3_path = final_path
	_custom_mp3_stream = stream
	_selected_track_id = final_path
	var bpm_key: String = final_path.get_file().to_lower()
	if _saved_track_bpms.has(bpm_key):
		_custom_bpm = float(_saved_track_bpms[bpm_key])
		_user_overrode_bpm = true
	else:
		_user_overrode_bpm = false
	_scan_song_library()
	if hud != null and hud.is_main_menu_open():
		hud.show_song_select()
	_rebuild_active_chart()
	_refresh_leaderboard_and_ranks()
	if hud != null and not saved_path.is_empty():
		hud.set_status("Saved to library: %s (persists after restart!)" % final_path.get_file())
	if _state == GameState.TITLE:
		start_song_preview()


func _emit_track_telemetry(source_tag: String, source_color: Color) -> void:
	var note_cnt: int = (_chart.get("notes", []) as Array).size()
	var nps: float = float(note_cnt) / maxf(_duration, 1.0)
	hud.set_track_telemetry(_bpm, _duration, note_cnt, nps, source_tag, source_color)


func _rebuild_active_chart() -> void:
	if _custom_mp3_stream == null:
		_chart = BeatmapData.generate_demo_chart(_difficulty)
		var meta_d: Dictionary = _chart.get("meta", {}) as Dictionary
		_bpm = float(meta_d.get("bpm", 128.0))
		_duration = float(meta_d.get("duration", 45.0))
		_approach_time = float(meta_d.get("approachTime", 1.7))
		_emit_track_telemetry("DEMO", NeonTheme.COL_MINT)
		_load_lyrics_for_active_track()
		hud.set_status("Tip: Aim with Arrows (right hand) + Shoot 1-4 (left hand), or try WASD+JKL; in Settings!")
		return

	# Check for sibling .beatmap.json chart first
	var base: String = _custom_mp3_path.get_basename()
	var candidate_diff: String = base + "_" + _difficulty + ".beatmap.json"
	var candidate_plain: String = base + ".beatmap.json"
	var loaded_path: String = ""
	if FileAccess.file_exists(candidate_diff):
		loaded_path = candidate_diff
	elif FileAccess.file_exists(candidate_plain):
		loaded_path = candidate_plain

	if loaded_path != "":
		var res: Dictionary = BeatmapData.load_from_json(loaded_path)
		if bool(res.get("ok", false)):
			_chart = res["data"] as Dictionary
			var meta_l: Dictionary = _chart.get("meta", {}) as Dictionary
			_bpm = float(meta_l.get("bpm", _custom_bpm))
			_duration = maxf(float(meta_l.get("duration", 0.0)), _custom_mp3_stream.get_length())
			_approach_time = float(meta_l.get("approachTime", 1.7))
			_emit_track_telemetry("VALIDATED", NeonTheme.COL_MINT)
			_load_lyrics_for_active_track()
			hud.set_status("Loaded validated chart: %s" % loaded_path.get_file())
			return
		else:
			hud.set_status("Chart invalid (%s); using generated chart." % str(res.get("error", "")), true)

	# Analyze real audio onsets, BPM & 4-band frequency energy right inside Godot!
	var mp3_len: float = _custom_mp3_stream.get_length()
	if mp3_len < 6.0:
		mp3_len = 60.0
	var bpm_hint: float = _custom_bpm if _user_overrode_bpm else 0.0
	var cache_key: String = "%s|%.1f" % [_custom_mp3_path, bpm_hint]
	var analysis: Dictionary = {}
	if _mp3_analysis_cache.has(cache_key):
		analysis = _mp3_analysis_cache[cache_key] as Dictionary
	else:
		analysis = AudioAnalyzer.analyze_stream(_custom_mp3_stream, bpm_hint)
		_mp3_analysis_cache[cache_key] = analysis

	if bool(analysis.get("ok", false)):
		_chart = BeatmapData.generate_audio_synced_chart(
			_custom_mp3_path.get_file().get_basename(),
			_custom_mp3_path.get_file(),
			analysis,
			_difficulty
		)
		var meta_a: Dictionary = _chart.get("meta", {}) as Dictionary
		_bpm = float(meta_a.get("bpm", _custom_bpm))
		if not _user_overrode_bpm:
			_custom_bpm = _bpm
		_duration = mp3_len
		_approach_time = float(meta_a.get("approachTime", 2.15))
		_emit_track_telemetry("AUDIO-SYNC", NeonTheme.COL_CYAN)
		_load_lyrics_for_active_track()
		var lyr_note: String = (" + %s lyrics" % _active_lyrics_source.to_upper()) if _active_lyrics_source != "none" else ""
		hud.set_status("Audio-synced chart ready (%d BPM%s — drop .lrc to add floating lyrics)." % [int(roundf(_bpm)), lyr_note])
		return

	# Fallback if audio stream was silent or unreadable
	_chart = BeatmapData.generate_procedural_chart(
		_custom_mp3_path.get_file().get_basename(),
		_custom_mp3_path.get_file(),
		_custom_bpm,
		mp3_len,
		_difficulty
	)
	var meta_p: Dictionary = _chart.get("meta", {}) as Dictionary
	_bpm = float(meta_p.get("bpm", _custom_bpm))
	_duration = mp3_len
	_approach_time = float(meta_p.get("approachTime", 2.15))
	_emit_track_telemetry("AUTO-GRID", NeonTheme.COL_AMBER)
	_load_lyrics_for_active_track()
	hud.set_status("Auto-grid chart ready. Adjust BPM or run mp3-to-beatmap for onset charting.")


func start_game() -> void:
	stop_song_preview()
	_rebuild_active_chart()

	var meta: Dictionary = _chart.get("meta", {}) as Dictionary
	_bpm = float(meta.get("bpm", 128.0))
	_duration = float(meta.get("duration", 45.0))
	_approach_time = float(meta.get("approachTime", 1.7))
	var chart_title: String = str(meta.get("title", "Neon Drive"))

	# Build mutable runtime note list (for Shooter or Dual Shield mode)
	_runtime_notes.clear()
	_shield_notes.clear()
	if _game_mode == "dual_shield":
		var ds_chart: Dictionary = BeatmapData.adapt_chart_for_dual_shield(_chart)
		var ds_src: Array = ds_chart.get("notes", []) as Array
		for item in ds_src:
			var nd: Dictionary = item as Dictionary
			_shield_notes.append({
				"id": int(nd.get("id", 0)),
				"time": float(nd.get("time", 0.0)),
				"dir": str(nd.get("dir", "UP")),
				"color": str(nd.get("color", "blue")),
				"state": "pending",
			})
		_telegraphs = []
	else:
		var src_notes: Array = _chart.get("notes", []) as Array
		for item in src_notes:
			var nd: Dictionary = item as Dictionary
			_runtime_notes.append({
				"id": int(nd.get("id", 0)),
				"time": float(nd.get("time", 0.0)),
				"dir": str(nd.get("dir", "UP")),
				"lane": int(nd.get("lane", 1)),
				"type": str(nd.get("type", "tap")),
				"duration": float(nd.get("duration", 0.0)),
				"pairId": int(nd.get("pairId", 0)),
				"state": "pending",
				"primed_age": 0.0,
				"hold_elapsed": 0.0,
				"hold_tick_acc": 0.0,
			})
		_telegraphs = (_chart.get("telegraphs", []) as Array).duplicate(true)
	_held_lanes = {1: false, 2: false, 3: false, 4: false}
	_last_hit_time_by_lane = {1: -10.0, 2: -10.0, 3: -10.0, 4: -10.0}
	_blue_dir = "UP"
	_red_dir = "RIGHT"

	# Reset stats
	_score = 0
	_combo = 0
	_max_combo = 0
	_streak_heal_counter = 0
	_hp = 100.0
	_perfect = 0
	_great = 0
	_good = 0
	_miss = 0
	_song_time = 0.0
	_max_song_time = 0.0
	_last_hud_time = -1.0
	_paused_song_time = 0.0
	_shake_strength = 0.0

	arena.clear_effects()
	arena.game_mode = _game_mode
	arena.set_facing_dir("UP")
	arena.blue_dir = _blue_dir
	arena.red_dir = _red_dir
	arena.approach_time = _approach_time
	arena.visible_notes = _runtime_notes
	arena.shield_notes = _shield_notes
	arena.active_telegraphs = []
	arena.active_hold_beams = []
	arena.hp_ratio = 1.0
	arena.song_time = 0.0

	music_player.stop()
	music_player.stream_paused = false
	music_player.volume_db = 0.0
	music_player.pitch_scale = _speed_scale
	music_player.stream = _custom_mp3_stream if _custom_mp3_stream != null else _demo_stream

	_state = GameState.COUNTDOWN
	_resuming_from_pause = false
	_countdown_timer = 1.8
	_last_countdown_int = 3
	hud.show_gameplay(chart_title, _difficulty, _game_mode)
	hud.show_countdown("3")
	_play_ui_beep(false)
	_emit_initial_hud()


func _return_to_song_select() -> void:
	music_player.stop()
	music_player.stream_paused = false
	music_player.volume_db = 0.0
	_resuming_from_pause = false
	_is_previewing = false
	_state = GameState.TITLE
	arena.clear_effects()
	_sync_arena_idle()
	_refresh_leaderboard_and_ranks()
	hud.show_song_select()
	start_song_preview()


func _sync_arena_idle() -> void:
	arena.visible_notes = []
	arena.active_telegraphs = []
	arena.hp_ratio = 1.0
	arena.bass_energy = 0.0
	arena.streak_combo = 0
	arena.lyrics_active = false


func _notification(what: int) -> void:
	if (what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT) and _state == GameState.PLAYING:
		_toggle_pause()


func _on_pause_retry_requested() -> void:
	if _state == GameState.PAUSED:
		start_game()


func _toggle_pause() -> void:
	if _state == GameState.PLAYING:
		_paused_song_time = _song_time
		music_player.stream_paused = true
		_resuming_from_pause = false
		_state = GameState.PAUSED
		hud.show_pause(true)
	elif _state == GameState.PAUSED:
		hud.show_pause(false)
		_resuming_from_pause = true
		_state = GameState.COUNTDOWN
		_countdown_timer = 1.8
		_last_countdown_int = 3
		hud.show_countdown("3")
		_play_ui_beep(false)
	elif _state == GameState.COUNTDOWN and _resuming_from_pause:
		_resuming_from_pause = false
		hud.show_countdown("")
		_state = GameState.PAUSED
		hud.show_pause(true)


func _play_ui_beep(high: bool) -> void:
	if sfx_ui == null:
		return
	sfx_ui.stream = _sfx_beep_high if high else _sfx_beep_low
	sfx_ui.play()


func _process(delta: float) -> void:
	_center_camera()

	# Damped micro screen shake
	if _shake_strength > 0.05 and camera != null:
		camera.offset = Vector2(
			randf_range(-_shake_strength, _shake_strength),
			randf_range(-_shake_strength, _shake_strength)
		)
		_shake_strength = maxf(0.0, _shake_strength - delta * 26.0)
	elif camera != null:
		camera.offset = Vector2.ZERO

	# Smooth fade-in / tail fade-out loop for Song Select preview
	if _state == GameState.TITLE and _is_previewing and music_player != null:
		_preview_fade = minf(1.0, _preview_fade + delta / 0.45)
		var p_pos: float = music_player.get_playback_position()
		if not music_player.playing or p_pos >= _preview_end_sec:
			music_player.play(_preview_start_sec)
			_preview_fade = 0.0
			p_pos = _preview_start_sec
		var tail: float = clampf((_preview_end_sec - p_pos) / 1.2, 0.0, 1.0)
		music_player.volume_db = linear_to_db(maxf(0.001, _preview_fade * tail * 0.85))
		arena.song_time = p_pos
		arena.lyrics_active = _show_lyrics

	# Update spectrum bass energy for neon pulse (live preview drives Song Select emblem!)
	if (_state == GameState.PLAYING or _is_previewing) and _spectrum != null:
		var mag_vec: Vector2 = _spectrum.get_magnitude_for_frequency_range(20.0, 150.0)
		var mag: float = maxf(mag_vec.x, mag_vec.y)
		var target_bass: float = clampf(mag * 4.5, 0.0, 1.0)
		arena.bass_energy = lerpf(arena.bass_energy, target_bass, minf(1.0, delta * 18.0))
	else:
		arena.bass_energy = lerpf(arena.bass_energy, 0.28 + 0.22 * sin(float(Time.get_ticks_msec()) * 0.0055), minf(1.0, delta * 6.0))
	if _state != GameState.PLAYING and hud != null:
		hud.update_menu_pulse(arena.bass_energy)

	if _state == GameState.COUNTDOWN:
		_countdown_timer -= delta
		var step_val: int = int(ceilf(_countdown_timer / 0.6))
		if step_val != _last_countdown_int and step_val >= 1 and step_val <= 3:
			_last_countdown_int = step_val
			hud.show_countdown(str(step_val))
			_play_ui_beep(false)
		if _countdown_timer <= 0.0:
			hud.show_countdown("")
			_play_ui_beep(true)
			if _resuming_from_pause:
				_resuming_from_pause = false
				_max_song_time = _paused_song_time
				music_player.stream_paused = false
				_state = GameState.PLAYING
			else:
				_state = GameState.PLAYING
				music_player.play(0.0)
		return

	if _state != GameState.PLAYING:
		if not _is_previewing:
			arena.lyrics_active = false
		return

	arena.lyrics_active = _show_lyrics

	# Master audio clock (single source of truth)
	var raw_time: float = music_player.get_playback_position() + (AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()) * _speed_scale + _offset_sec
	if raw_time < _max_song_time:
		raw_time = _max_song_time
	else:
		_max_song_time = raw_time
	_song_time = raw_time

	arena.song_time = _song_time
	arena.hp_ratio = _hp / 100.0

	# Active telegraphs window
	var active_teles: Array = []
	for t_item in _telegraphs:
		var td: Dictionary = t_item as Dictionary
		var ts: float = float(td.get("time", 0.0))
		var tdur: float = float(td.get("duration", 0.7))
		if _song_time >= ts and _song_time <= ts + tdur:
			active_teles.append(td)
	arena.active_telegraphs = active_teles

	var all_resolved: bool = true
	if _game_mode == "dual_shield":
		all_resolved = evaluate_shield_arrival_at(_song_time)
	else:
		# Update primed double notes & active long hold notes
		step_holds(delta)

		# Sweep missed notes
		for n_item in _runtime_notes:
			var nd: Dictionary = n_item as Dictionary
			var st: String = str(nd.get("state", "pending"))
			if st == "holding":
				all_resolved = false
			elif st == "pending" or st == "primed":
				var nt: float = float(nd.get("time", 0.0))
				if _song_time - nt > MISS_WINDOW:
					_register_miss(nd)
				else:
					all_resolved = false

	if absf(_song_time - _last_hud_time) >= 0.08:
		_last_hud_time = _song_time
		progress_changed.emit(_song_time, _duration)

	# Check Game Over
	if not _no_fail and _hp <= 0.0:
		_finish_run(true)
		return

	# Check Track Complete
	if (all_resolved and _song_time > _duration - 0.35) or (not music_player.playing and _song_time > 1.0):
		_finish_run(false)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke: InputEventKey = event as InputEventKey
	var code: int = ke.keycode
	if not ke.pressed:
		if _state == GameState.PLAYING:
			var rel_action: String = resolve_action_for_keycode(code)
			match rel_action:
				"shoot_1":
					release_lane(1)
				"shoot_2":
					release_lane(2)
				"shoot_3":
					release_lane(3)
				"shoot_4":
					release_lane(4)
		return
	if ke.echo:
		return

	if hud != null and hud.is_keybinds_open():
		if code == KEY_ESCAPE:
			hud.close_keybinds()
		return

	if _state == GameState.TITLE and code == KEY_ESCAPE:
		if hud != null and hud.is_song_select_open():
			hud.show_title()
		elif hud != null and hud.is_main_menu_open():
			hud.open_keybinds()
		return

	if code == KEY_BRACKETLEFT:
		_step_offset(-0.005)
		return
	if code == KEY_BRACKETRIGHT:
		_step_offset(0.005)
		return

	var action: String = resolve_action_for_keycode(code)
	if action == "pause":
		if _state == GameState.PLAYING or _state == GameState.PAUSED or (_state == GameState.COUNTDOWN and _resuming_from_pause):
			_toggle_pause()
		return

	if action == "restart" and _state == GameState.PAUSED:
		start_game()
		return

	if _state != GameState.PLAYING:
		if not _is_previewing:
			arena.lyrics_active = false
		return

	arena.lyrics_active = _show_lyrics

	if _game_mode == "dual_shield":
		match action:
			"aim_up":
				set_blue_dir("UP")
			"aim_right":
				set_blue_dir("RIGHT")
			"aim_down":
				set_blue_dir("DOWN")
			"aim_left":
				set_blue_dir("LEFT")
			"red_up":
				set_red_dir("UP")
			"red_right":
				set_red_dir("RIGHT")
			"red_down":
				set_red_dir("DOWN")
			"red_left":
				set_red_dir("LEFT")
		return

	# 4-Direction Turret Aiming & Lane Shooting
	match action:
		"aim_up":
			set_facing_dir("UP")
		"aim_right":
			set_facing_dir("RIGHT")
		"aim_down":
			set_facing_dir("DOWN")
		"aim_left":
			set_facing_dir("LEFT")
		"shoot_1":
			_held_lanes[1] = true
			fire_lane(1)
		"shoot_2":
			_held_lanes[2] = true
			fire_lane(2)
		"shoot_3":
			_held_lanes[3] = true
			fire_lane(3)
		"shoot_4":
			_held_lanes[4] = true
			fire_lane(4)


func set_facing_dir(dir_name: String) -> void:
	arena.set_facing_dir(dir_name)


func _find_double_twin(nd: Dictionary) -> Dictionary:
	var pid: int = int(nd.get("pairId", 0))
	if pid <= 0:
		return {}
	var my_id: int = int(nd.get("id", -1))
	for item in _runtime_notes:
		var other: Dictionary = item as Dictionary
		if int(other.get("pairId", 0)) == pid and int(other.get("id", -1)) != my_id:
			return other
	return {}


func _sync_streak_to_arena(prev_combo: int) -> void:
	if arena == null:
		return
	arena.streak_combo = _combo
	var center: Vector2 = arena.get_arena_center() + Vector2(0.0, -72.0)
	if prev_combo < 50 and _combo >= 50:
		arena.spawn_streak_ignition(3)
		arena.spawn_judgement(center, "OVERDRIVE!", Color("#FF2A85"))
	elif prev_combo < 25 and _combo >= 25:
		arena.spawn_streak_ignition(2)
		arena.spawn_judgement(center, "BLAZING!", Color("#FF6B1A"))
	elif prev_combo < 10 and _combo >= 10:
		arena.spawn_streak_ignition(1)
		arena.spawn_judgement(center, "ON FIRE!", Color("#FFD60A"))


func _apply_streak_heal() -> void:
	_streak_heal_counter += 1
	if _streak_heal_counter >= 5:
		_streak_heal_counter = 0
		_hp = minf(100.0, _hp + 3.0)
		hp_changed.emit(_hp, 100.0)


func release_lane(lane: int) -> void:
	_held_lanes[lane] = false
	if hud != null:
		hud.update_live_key(lane, false, false, "", false)
	for item in _runtime_notes:
		var nd: Dictionary = item as Dictionary
		if str(nd.get("state", "pending")) == "holding" and int(nd.get("lane", 0)) == lane:
			_release_hold_note(nd)


func _release_hold_note(nd: Dictionary) -> void:
	var dur: float = maxf(0.25, float(nd.get("duration", 0.6)))
	var elapsed: float = float(nd.get("hold_elapsed", 0.0))
	if elapsed >= dur * 0.65:
		_complete_hold_note(nd)
	else:
		nd["state"] = "miss"
		_apply_miss_penalty(str(nd.get("dir", "UP")), int(nd.get("lane", 1)), "BROKEN!")


func _complete_hold_note(nd: Dictionary) -> void:
	nd["state"] = "hit"
	var d_name: String = str(nd.get("dir", "UP"))
	var lane: int = int(nd.get("lane", 1))
	_last_hit_time_by_lane[lane] = _song_time
	var pos: Vector2 = arena.get_note_world_pos(d_name, lane, 1.0)
	arena.spawn_shatter(pos, lane, 12)
	if sfx_hit != null and _note_vol > 0.001:
		sfx_hit.pitch_scale = 1.15
		sfx_hit.play()
	var prev_c_hc: int = _combo
	_combo += 1
	if _combo > _max_combo:
		_max_combo = _combo
	_sync_streak_to_arena(prev_c_hc)
	_apply_streak_heal()
	_score += 250 * _get_multiplier()
	_perfect += 1
	_shake_strength = 2.8
	var acc_h: float = _compute_accuracy()
	score_changed.emit(_score, _combo, _get_multiplier(), acc_h, _compute_rank(acc_h))
	arena.spawn_judgement(pos, "HOLD CLEAR!", Color("#00FFAA"))


func step_holds(delta: float) -> void:
	var hold_beams: Array = []
	var safe_app: float = maxf(0.4, _approach_time)
	var step_dt: float = delta * _speed_scale
	for item in _runtime_notes:
		var nd: Dictionary = item as Dictionary
		var st: String = str(nd.get("state", "pending"))
		if st == "primed":
			var p_age: float = float(nd.get("primed_age", 0.0)) + step_dt
			nd["primed_age"] = p_age
			if p_age > DOUBLE_SYNC_WINDOW:
				nd["state"] = "pending"
				nd["primed_age"] = 0.0
				var pd_name: String = str(nd.get("dir", "UP"))
				var p_lane: int = int(nd.get("lane", 1))
				arena.spawn_judgement(arena.get_note_world_pos(pd_name, p_lane, 1.0), "2× SYNC!", Color("#FFD60A"))
		elif st == "holding":
			var d_name: String = str(nd.get("dir", "UP"))
			var lane: int = int(nd.get("lane", 1))
			if arena.facing_dir != d_name or not bool(_held_lanes.get(lane, false)):
				_release_hold_note(nd)
				continue
			var dur: float = maxf(0.25, float(nd.get("duration", 0.6)))
			var elapsed: float = float(nd.get("hold_elapsed", 0.0)) + step_dt
			var tick_acc: float = float(nd.get("hold_tick_acc", 0.0)) + step_dt
			nd["hold_elapsed"] = elapsed
			nd["hold_tick_acc"] = tick_acc

			var n_time: float = float(nd.get("time", 0.0))
			if elapsed >= dur or _song_time >= n_time + dur - 0.02:
				_complete_hold_note(nd)
				continue

			var raw_head_p: float = 1.0 - ((n_time - _song_time) / safe_app)
			var raw_tail_p: float = 1.0 - (((n_time + dur) - _song_time) / safe_app)
			var burn_p: float = clampf(lerpf(raw_head_p, raw_tail_p, clampf(elapsed / dur, 0.0, 1.0)), 0.0, 1.0)
			var end_pos: Vector2 = arena.get_note_world_pos(d_name, lane, burn_p)
			hold_beams.append({"dir": d_name, "lane": lane, "end_pos": end_pos})

			if tick_acc >= 0.14:
				nd["hold_tick_acc"] = tick_acc - 0.14
				_score += 25 * _get_multiplier()
				arena.spawn_shatter(end_pos, lane, 3)
				var acc_t: float = _compute_accuracy()
				score_changed.emit(_score, _combo, _get_multiplier(), acc_t, _compute_rank(acc_t))

	if arena != null:
		arena.active_hold_beams = hold_beams


func fire_lane(lane: int) -> String:
	_held_lanes[lane] = true
	if hud != null:
		hud.update_live_key(lane, true, false, "", true)
	var target_dir: String = arena.facing_dir
	arena.trigger_recoil()
	if sfx_shoot != null and _note_vol > 0.001:
		sfx_shoot.pitch_scale = 0.92 + float(lane - 1) * 0.07
		sfx_shoot.play()

	var best_idx: int = -1
	var best_time: float = INF
	for i in range(_runtime_notes.size()):
		var nd: Dictionary = _runtime_notes[i] as Dictionary
		var st: String = str(nd.get("state", "pending"))
		if st != "pending" and st != "primed":
			continue
		if str(nd.get("dir", "")) != target_dir:
			continue
		if int(nd.get("lane", 0)) != lane:
			continue
		var note_time: float = float(nd.get("time", 0.0))
		var dt: float = note_time - _song_time
		if dt <= _approach_time and dt >= -MISS_WINDOW and note_time < best_time:
			best_time = note_time
			best_idx = i

	if best_idx == -1:
		arena.spawn_laser(target_dir, lane, arena.get_outer_gate_pos(target_dir, lane), false)
		if _relax_empty:
			return "EMPTY"
		if _song_time - float(_last_hit_time_by_lane.get(lane, -10.0)) <= EMPTY_SHOT_GRACE:
			return "GRACE"
		# Empty shot counts as a MISS
		_apply_miss_penalty(target_dir, lane)
		if not _no_fail and _hp <= 0.0:
			_finish_run(true)
		return "MISS"

	var hit_note: Dictionary = _runtime_notes[best_idx] as Dictionary
	var n_type: String = str(hit_note.get("type", "tap"))
	var note_time_hit: float = float(hit_note.get("time", 0.0))
	var hit_abs: float = absf(note_time_hit - _song_time)
	var progress: float = clampf(1.0 - ((note_time_hit - _song_time) / maxf(0.4, _approach_time)), 0.0, 1.0)
	var hit_pos: Vector2 = arena.get_note_world_pos(target_dir, lane, progress)

	# --- LONG (HOLD) NOTE ---
	if n_type == "hold":
		hit_note["state"] = "holding"
		hit_note["hold_elapsed"] = 0.0
		hit_note["hold_tick_acc"] = 0.0
		_last_hit_time_by_lane[lane] = _song_time
		arena.spawn_laser(target_dir, lane, hit_pos, true)
		arena.spawn_shatter(hit_pos, lane, 8)
		if sfx_hit != null and _note_vol > 0.001:
			sfx_hit.pitch_scale = 0.90 + float(lane - 1) * 0.05
			sfx_hit.play()
		var prev_c_hs: int = _combo
		_combo += 1
		if _combo > _max_combo:
			_max_combo = _combo
		_sync_streak_to_arena(prev_c_hs)
		_apply_streak_heal()
		_score += 150 * _get_multiplier()
		var acc_hs: float = _compute_accuracy()
		score_changed.emit(_score, _combo, _get_multiplier(), acc_hs, _compute_rank(acc_hs))
		arena.spawn_judgement(hit_pos, "HOLD!", Color("#00F0FF"))
		return "HOLD_START"

	# --- DOUBLE (2-LANE SIMULTANEOUS) NOTE ---
	if n_type == "double":
		if str(hit_note.get("state", "pending")) == "primed":
			arena.spawn_laser(target_dir, lane, hit_pos, true)
			return "DOUBLE_PRIME"
		var twin: Dictionary = _find_double_twin(hit_note)
		var twin_lane: int = int(twin.get("lane", 0)) if not twin.is_empty() else 0
		var twin_ready: bool = not twin.is_empty() and (
			str(twin.get("state", "pending")) == "primed"
			or bool(_held_lanes.get(twin_lane, false))
		)
		if not twin.is_empty() and not twin_ready:
			hit_note["state"] = "primed"
			hit_note["primed_age"] = 0.0
			arena.spawn_laser(target_dir, lane, hit_pos, true)
			arena.spawn_judgement(hit_pos, "2×!", Color("#FFD60A"))
			return "DOUBLE_PRIME"

		# Shatter BOTH twin notes together
		hit_note["state"] = "hit"
		_last_hit_time_by_lane[lane] = _song_time
		if twin_lane > 0:
			_last_hit_time_by_lane[twin_lane] = _song_time
		arena.spawn_laser(target_dir, lane, hit_pos, true)
		arena.spawn_shatter(hit_pos, lane, 10)
		var mid_pos: Vector2 = hit_pos
		if not twin.is_empty():
			twin["state"] = "hit"
			var twin_pos: Vector2 = arena.get_note_world_pos(target_dir, twin_lane, progress)
			arena.spawn_laser(target_dir, twin_lane, twin_pos, true)
			arena.spawn_shatter(twin_pos, twin_lane, 10)
			mid_pos = (hit_pos + twin_pos) * 0.5
		if sfx_hit != null and _note_vol > 0.001:
			sfx_hit.pitch_scale = 1.08
			sfx_hit.play()
		var prev_c_d: int = _combo
		_combo += 2
		if _combo > _max_combo:
			_max_combo = _combo
		_sync_streak_to_arena(prev_c_d)
		_apply_streak_heal()
		_apply_streak_heal()
		var d_mult: int = _get_multiplier()
		var d_base: int = 200
		if hit_abs <= PERFECT_WINDOW:
			_perfect += 2
			d_base = 300
		elif hit_abs <= GREAT_WINDOW:
			_great += 2
			d_base = 250
		else:
			_good += 2
		_score += (d_base * 2) * d_mult
		_shake_strength = 4.5
		var acc_d: float = _compute_accuracy()
		score_changed.emit(_score, _combo, d_mult, acc_d, _compute_rank(acc_d))
		arena.spawn_judgement(mid_pos, "DOUBLE!", Color("#FFD60A"))
		return "DOUBLE!"

	# --- STANDARD TAP NOTE ---
	hit_note["state"] = "hit"
	_last_hit_time_by_lane[lane] = _song_time
	arena.spawn_laser(target_dir, lane, hit_pos, true)
	arena.spawn_shatter(hit_pos, lane, 10)

	if sfx_hit != null and _note_vol > 0.001:
		sfx_hit.pitch_scale = 0.95 + float(lane - 1) * 0.06
		sfx_hit.play()

	var prev_c_t: int = _combo
	_combo += 1
	if _combo > _max_combo:
		_max_combo = _combo
	_sync_streak_to_arena(prev_c_t)
	_apply_streak_heal()

	var mult: int = _get_multiplier()
	var label_text: String = "HIT"
	var label_col: Color = Color("#00FFAA")
	var base_pts: int = 200
	if hit_abs <= PERFECT_WINDOW:
		_perfect += 1
		base_pts = 300
		label_text = "PERFECT"
		label_col = Color("#00F0FF")
		_shake_strength = 3.2
	elif hit_abs <= GREAT_WINDOW:
		_great += 1
		base_pts = 250
		label_text = "GREAT"
		label_col = Color("#FFD60A")
	else:
		_good += 1

	_score += base_pts * mult
	var acc_now: float = _compute_accuracy()
	score_changed.emit(_score, _combo, mult, acc_now, _compute_rank(acc_now))
	arena.spawn_judgement(hit_pos, label_text, label_col)
	return label_text


func _register_miss(nd: Dictionary) -> void:
	nd["state"] = "miss"
	if str(nd.get("type", "tap")) == "double":
		var twin: Dictionary = _find_double_twin(nd)
		if not twin.is_empty():
			twin["state"] = "miss"
	_apply_miss_penalty(str(nd.get("dir", "UP")), int(nd.get("lane", 1)))


func _apply_miss_penalty(dir_name: String, lane: int, custom_text: String = "MISS") -> void:
	_miss += 1
	_combo = 0
	if arena != null:
		arena.streak_combo = 0
	_streak_heal_counter = 0
	_hp = maxf(0.0, _hp - _get_miss_hp_damage())
	arena.trigger_damage_flash()
	if sfx_miss != null:
		sfx_miss.play()
	var acc_m: float = _compute_accuracy()
	score_changed.emit(_score, _combo, _get_multiplier(), acc_m, _compute_rank(acc_m))
	hp_changed.emit(_hp, 100.0)
	var j_pos: Vector2 = arena.get_shield_note_pos(dir_name, 1.0) if _game_mode == "dual_shield" else arena.get_note_world_pos(dir_name, lane, 1.0)
	arena.spawn_judgement(j_pos, custom_text, Color("#FF1744"))


func evaluate_shield_arrival_at(time_sec: float) -> bool:
	var all_resolved: bool = true
	for n_item in _shield_notes:
		var nd: Dictionary = n_item as Dictionary
		if str(nd.get("state", "pending")) != "pending":
			continue
		var nt: float = float(nd.get("time", 0.0))
		if time_sec < nt - 0.02:
			all_resolved = false
			continue
		var d_name: String = str(nd.get("dir", "UP"))
		var col_name: String = str(nd.get("color", "blue"))
		var is_red: bool = (col_name == "red")
		var matched: bool = (_red_dir == d_name) if is_red else (_blue_dir == d_name)
		if matched:
			nd["state"] = "hit"
			var hit_pos: Vector2 = arena.get_shield_note_pos(d_name, 1.0)
			arena.spawn_shield_burst(hit_pos, is_red, 12)
			if sfx_hit != null and _note_vol > 0.001:
				sfx_hit.pitch_scale = 1.06 if is_red else 0.94
				sfx_hit.play()
			var prev_c_s: int = _combo
			_combo += 1
			if _combo > _max_combo:
				_max_combo = _combo
			_sync_streak_to_arena(prev_c_s)
			_apply_streak_heal()
			_perfect += 1
			_score += 300 * _get_multiplier()
			_shake_strength = 2.6
			var acc_s: float = _compute_accuracy()
			score_changed.emit(_score, _combo, _get_multiplier(), acc_s, _compute_rank(acc_s))
			arena.spawn_judgement(hit_pos, "BLOCK!", ArenaRenderer.COLOR_SHIELD_RED if is_red else ArenaRenderer.COLOR_SHIELD_BLUE)
		elif time_sec - nt > SHIELD_LATE_GRACE:
			nd["state"] = "miss"
			var wrong_bar: bool = (_blue_dir == d_name) if is_red else (_red_dir == d_name)
			_apply_miss_penalty(d_name, 1, "WRONG COLOR!" if wrong_bar else "MISS")
		else:
			all_resolved = false
	return all_resolved


func _get_multiplier() -> int:
	if _combo >= 70:
		return 8
	if _combo >= 35:
		return 4
	if _combo >= 15:
		return 2
	return 1


func _compute_accuracy() -> float:
	var judged: int = _perfect + _great + _good + _miss
	if judged == 0:
		return 100.0
	var weighted: float = float(_perfect) * 1.0 + float(_great) * 0.90 + float(_good) * 0.85
	return (weighted / float(judged)) * 100.0


func _compute_rank(acc: float) -> String:
	if _miss == 0 and _great == 0 and _good == 0 and _perfect > 0 and acc >= 99.9:
		return "SS"
	if acc >= 95.0:
		return "S"
	if acc >= 88.0:
		return "A"
	if acc >= 78.0:
		return "B"
	if acc >= 65.0:
		return "C"
	return "D"


func _emit_initial_hud() -> void:
	var acc: float = _compute_accuracy()
	score_changed.emit(_score, _combo, _get_multiplier(), acc, _compute_rank(acc))
	hp_changed.emit(_hp, 100.0)
	offset_changed.emit(int(roundf(_offset_sec * 1000.0)))
	progress_changed.emit(_song_time, _duration)


func _finish_run(is_game_over: bool) -> void:
	music_player.stop()
	_state = GameState.RESULTS
	# Resolve any remaining unhit notes as misses only when finishing naturally
	if not is_game_over:
		var active_list: Array = _shield_notes if _game_mode == "dual_shield" else _runtime_notes
		for n_item in active_list:
			var nd: Dictionary = n_item as Dictionary
			if str(nd.get("state", "pending")) == "pending":
				nd["state"] = "miss"
				_miss += 1
	var acc: float = _compute_accuracy()
	var rk: String = _compute_rank(acc)
	var is_new_record: bool = false
	if _score_store != null and (_score > 0 or not is_game_over):
		var save_rank: String = "F" if is_game_over else rk
		is_new_record = _score_store.record_score(_selected_track_id, _game_mode, _difficulty, _score, acc, _max_combo, save_rank)
		_refresh_leaderboard_and_ranks()
	hud.show_results(is_game_over, rk, _score, _max_combo, acc, _perfect, _great, _good, _miss, _difficulty, is_new_record)
	arena.active_telegraphs = []


func get_library_tracks() -> Array:
	return _library_tracks.duplicate()


func get_game_mode() -> String:
	return _game_mode


func get_shield_dirs() -> Dictionary:
	return {"blue": _blue_dir, "red": _red_dir}


func get_game_state() -> GameState:
	return _state


func get_stats() -> Dictionary:
	return {
		"score": _score,
		"combo": _combo,
		"hp": _hp,
		"perfect": _perfect,
		"great": _great,
		"good": _good,
		"miss": _miss,
		"total_notes": _shield_notes.size() if _game_mode == "dual_shield" else _runtime_notes.size(),
	}
