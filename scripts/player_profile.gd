extends Node

signal profile_changed
signal trophy_unlocked(trophy_id: String, trophy_title: String)

const SAVE_PATH: String = "user://player_profile.json"
const DEFAULT_NAME: String = "Juruterbang Robo"
const DEFAULT_AVATAR: String = "cyber_bot"
const MAX_NAME_LENGTH: int = 18

const TrophyData = preload("res://scripts/trophy_data.gd")

var player_name: String = DEFAULT_NAME
var avatar_id: String = DEFAULT_AVATAR
var unlocked_trophies: Dictionary = {}
var stats: Dictionary = {
	"levels_completed": 0,
	"total_stars": 0,
	"perfect_runs": 0,
	"best_streak": 0,
	"profile_edited": 0,
	"avatar_changes": 0,
	"trophy_visits": 0
}

func _ready() -> void:
	load_profile()

func load_profile() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return
	var raw_text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed as Dictionary

	var saved_name: String = str(data.get("player_name", DEFAULT_NAME)).strip_edges()
	if saved_name.length() >= 2:
		player_name = saved_name.substr(0, MAX_NAME_LENGTH)

	avatar_id = str(data.get("avatar_id", DEFAULT_AVATAR))

	var raw_trophies: Variant = data.get("unlocked_trophies", {})
	if raw_trophies is Dictionary:
		unlocked_trophies = (raw_trophies as Dictionary).duplicate()

	var raw_stats: Variant = data.get("stats", {})
	if raw_stats is Dictionary:
		var incoming_stats: Dictionary = raw_stats as Dictionary
		for key_var: Variant in stats.keys():
			var key_str: String = str(key_var)
			if incoming_stats.has(key_str):
				stats[key_str] = int(incoming_stats[key_str])

func save_profile() -> void:
	var payload: Dictionary = {
		"player_name": player_name,
		"avatar_id": avatar_id,
		"unlocked_trophies": unlocked_trophies,
		"stats": stats
	}
	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Gagal menyimpan profil ke: " + SAVE_PATH)
		return
	file.store_string(JSON.stringify(payload, "  "))
	file.close()

func sanitize_name(raw_name: String) -> String:
	var cleaned: String = raw_name.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	while cleaned.contains("  "):
		cleaned = cleaned.replace("  ", " ")
	if cleaned.length() > MAX_NAME_LENGTH:
		cleaned = cleaned.substr(0, MAX_NAME_LENGTH)
	return cleaned

func set_player_name(raw_name: String) -> Dictionary:
	var cleaned: String = sanitize_name(raw_name)
	if cleaned.length() < 2:
		return {"ok": false, "message": "Nama mesti sekurang-kurangnya 2 aksara."}
	var changed: bool = (cleaned != player_name)
	player_name = cleaned
	if changed or int(stats.get("profile_edited", 0)) == 0:
		stats["profile_edited"] = int(stats.get("profile_edited", 0)) + 1
	var newly_unlocked: Array[String] = _check_trophies()
	save_profile()
	profile_changed.emit()
	return {"ok": true, "message": "Nama disimpan: %s" % player_name, "unlocked": newly_unlocked}

func set_avatar(new_avatar_id: String) -> Array[String]:
	if new_avatar_id == "":
		return []
	var is_new_change: bool = (new_avatar_id != avatar_id)
	avatar_id = new_avatar_id
	if is_new_change:
		stats["avatar_changes"] = int(stats.get("avatar_changes", 0)) + 1
	var newly_unlocked: Array[String] = _check_trophies()
	save_profile()
	profile_changed.emit()
	return newly_unlocked

func register_trophy_room_visit() -> Array[String]:
	stats["trophy_visits"] = int(stats.get("trophy_visits", 0)) + 1
	var newly_unlocked: Array[String] = _check_trophies()
	save_profile()
	return newly_unlocked

func set_stat(stat_key: String, value: int) -> Array[String]:
	stats[stat_key] = value
	var newly_unlocked: Array[String] = _check_trophies()
	save_profile()
	profile_changed.emit()
	return newly_unlocked

func get_stat(stat_key: String) -> int:
	return int(stats.get(stat_key, 0))

func is_trophy_unlocked(trophy_id: String) -> bool:
	return unlocked_trophies.has(trophy_id)

func get_trophy_unlock_date(trophy_id: String) -> String:
	return str(unlocked_trophies.get(trophy_id, ""))

func get_unlocked_count() -> int:
	return unlocked_trophies.size()

func _check_trophies() -> Array[String]:
	var newly_unlocked: Array[String] = []
	var today_str: String = Time.get_date_string_from_system()
	var list: Array[Dictionary] = TrophyData.get_all()
	for t: Dictionary in list:
		var t_id: String = str(t.get("id", ""))
		if unlocked_trophies.has(t_id):
			continue
		var target_key: String = str(t.get("target_key", ""))
		var target_val: int = int(t.get("target_value", 1))
		if int(stats.get(target_key, 0)) >= target_val:
			unlocked_trophies[t_id] = today_str
			newly_unlocked.append(t_id)
			trophy_unlocked.emit(t_id, str(t.get("title", t_id)))
	return newly_unlocked
