class_name ScoreStore
extends RefCounted

const SCORES_PATH: String = "user://scores.json"
const MAX_ENTRIES: int = 5

var _store_path: String = SCORES_PATH
var _data: Dictionary = {}


func _init(custom_path: String = SCORES_PATH) -> void:
	_store_path = custom_path
	load_all()


static func normalize_track_id(track_id: String) -> String:
	var cleaned: String = track_id.replace("\\", "/")
	if cleaned.contains("/"):
		return cleaned.get_file().to_lower()
	return cleaned.to_lower()


static func make_key(track_id: String, mode: String, difficulty: String) -> String:
	return "%s|%s|%s" % [normalize_track_id(track_id), mode.to_lower(), difficulty.to_lower()]


static func _make_legacy_key(track_id: String, mode: String, difficulty: String) -> String:
	return "%s|%s|%s" % [track_id.to_lower(), mode.to_lower(), difficulty.to_lower()]


func load_all() -> void:
	_data = {}
	if not FileAccess.file_exists(_store_path):
		return
	var f: FileAccess = FileAccess.open(_store_path, FileAccess.READ)
	if f == null:
		return
	var text: String = f.get_as_text()
	f.close()
	var parser: JSON = JSON.new()
	if parser.parse(text) == OK and parser.data is Dictionary:
		var raw: Dictionary = parser.data as Dictionary
		var migrated: Dictionary = {}
		var did_migrate: bool = false
		for k in raw.keys():
			var raw_key: String = str(k)
			var val: Variant = raw[k]
			if not (val is Array):
				continue
			var parts: PackedStringArray = raw_key.split("|")
			var norm_key: String = raw_key
			if parts.size() >= 3:
				norm_key = make_key(parts[0], parts[1], parts[2])
			if norm_key != raw_key:
				did_migrate = true
			if not migrated.has(norm_key):
				migrated[norm_key] = []
			var dst_arr: Array = migrated[norm_key] as Array
			var seen_sig: Dictionary = {}
			for existing in dst_arr:
				var ed: Dictionary = existing as Dictionary
				seen_sig["%d_%d" % [int(ed.get("score", 0)), int(ed.get("timestamp", 0))]] = true
			for item in (val as Array):
				if item is Dictionary:
					var id_d: Dictionary = item as Dictionary
					var sig: String = "%d_%d" % [int(id_d.get("score", 0)), int(id_d.get("timestamp", 0))]
					if not seen_sig.has(sig):
						seen_sig[sig] = true
						dst_arr.append({
							"score": int(id_d.get("score", 0)),
							"accuracy": snappedf(float(id_d.get("accuracy", 0.0)), 0.01),
							"max_combo": int(id_d.get("max_combo", 0)),
							"rank": str(id_d.get("rank", "F")),
							"timestamp": int(id_d.get("timestamp", 0)),
						})
			dst_arr.sort_custom(_sort_entries_desc)
			if dst_arr.size() > MAX_ENTRIES:
				dst_arr.resize(MAX_ENTRIES)
			migrated[norm_key] = dst_arr
		_data = migrated
		if did_migrate:
			save_all()


func save_all() -> Error:
	var f: FileAccess = FileAccess.open(_store_path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(_data, "  "))
	f.close()
	return OK


func get_scores(track_id: String, mode: String, difficulty: String) -> Array:
	var key: String = make_key(track_id, mode, difficulty)
	if _data.has(key) and (_data[key] is Array):
		return (_data[key] as Array).duplicate(true)
	var legacy_key: String = _make_legacy_key(track_id, mode, difficulty)
	if legacy_key != key and _data.has(legacy_key) and (_data[legacy_key] is Array):
		return (_data[legacy_key] as Array).duplicate(true)
	return []


func get_best_rank(track_id: String, mode: String, difficulty: String) -> String:
	var arr: Array = get_scores(track_id, mode, difficulty)
	if arr.is_empty():
		return ""
	return str((arr[0] as Dictionary).get("rank", ""))


func get_best_rank_any_difficulty(track_id: String, mode: String) -> String:
	var order: Dictionary = {"SS": 7, "S": 6, "A": 5, "B": 4, "C": 3, "D": 2, "F": 1}
	var best_rk: String = ""
	var best_val: int = 0
	for diff in ["easy", "normal", "hard"]:
		var rk: String = get_best_rank(track_id, mode, diff)
		var v: int = int(order.get(rk, 0))
		if v > best_val:
			best_val = v
			best_rk = rk
	return best_rk


func record_score(
	track_id: String,
	mode: String,
	difficulty: String,
	score: int,
	accuracy: float,
	max_combo: int,
	rank: String
) -> bool:
	var key: String = make_key(track_id, mode, difficulty)
	var arr: Array = get_scores(track_id, mode, difficulty)
	var prev_best: int = int((arr[0] as Dictionary).get("score", -1)) if not arr.is_empty() else -1
	var is_new_record: bool = score > prev_best

	arr.append({
		"score": score,
		"accuracy": snappedf(accuracy, 0.01),
		"max_combo": max_combo,
		"rank": rank,
		"timestamp": int(Time.get_unix_time_from_system()),
	})
	arr.sort_custom(_sort_entries_desc)
	if arr.size() > MAX_ENTRIES:
		arr.resize(MAX_ENTRIES)
	_data[key] = arr
	save_all()
	return is_new_record


static func _sort_entries_desc(a: Variant, b: Variant) -> bool:
	var da: Dictionary = a as Dictionary
	var db: Dictionary = b as Dictionary
	var sa: int = int(da.get("score", 0))
	var sb: int = int(db.get("score", 0))
	if sa != sb:
		return sa > sb
	return float(da.get("accuracy", 0.0)) > float(db.get("accuracy", 0.0))
