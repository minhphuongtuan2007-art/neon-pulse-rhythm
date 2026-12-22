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
		_data = parser.data as Dictionary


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
