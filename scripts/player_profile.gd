extends Node

signal profile_changed
signal accounts_changed
signal account_switched(account_id: String)
signal trophy_unlocked(trophy_id: String, trophy_title: String)

const ACCOUNTS_SAVE_PATH: String = "user://accounts_data.json"
const LEGACY_SAVE_PATH: String = "user://player_profile.json"
const DEFAULT_NAME: String = "Juruterbang Robo"
const DEFAULT_AVATAR: String = "cyber_bot"
const MAX_NAME_LENGTH: int = 18
const MAX_ACCOUNTS: int = 8
const DEFAULT_TOTAL_LEVELS: int = 15

const TrophyData = preload("res://scripts/trophy_data.gd")

var active_account_id: String = ""
var player_name: String = DEFAULT_NAME
var avatar_id: String = DEFAULT_AVATAR
var unlocked_trophies: Dictionary = {}
var level_progress: Dictionary = {}
var current_streak: int = 0
var stats: Dictionary = _default_stats()

# Runtime sahaja (tidak disimpan ke fail)
var current_level_id: int = 1

var _accounts: Dictionary = {}
var _account_order: Array[String] = []
var _id_counter: int = 0

static func _default_stats() -> Dictionary:
	return {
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
	_accounts.clear()
	_account_order.clear()
	active_account_id = ""

	if FileAccess.file_exists(ACCOUNTS_SAVE_PATH):
		var parsed: Variant = _read_json_file(ACCOUNTS_SAVE_PATH)
		if parsed is Dictionary:
			_parse_accounts_store(parsed as Dictionary)

	if _accounts.is_empty():
		var legacy_migrated: bool = _try_migrate_legacy_profile()
		if not legacy_migrated:
			var first_id: String = _generate_account_id()
			var starter: Dictionary = _make_account_dict(first_id, DEFAULT_NAME, DEFAULT_AVATAR)
			_accounts[first_id] = starter
			_account_order.append(first_id)
			active_account_id = first_id
		_load_active_from_store()
		_persist_store()
		return

	if active_account_id == "" or not _accounts.has(active_account_id):
		if _account_order.size() > 0:
			active_account_id = _account_order[0]
		else:
			var keys: Array = _accounts.keys()
			active_account_id = str(keys[0])

	_load_active_from_store()

func save_profile() -> void:
	_sync_active_to_store()
	_persist_store()

func _parse_accounts_store(data: Dictionary) -> void:
	var raw_accounts: Variant = data.get("accounts", {})
	if raw_accounts is Dictionary:
		var acc_dict: Dictionary = raw_accounts as Dictionary
		for key_var: Variant in acc_dict.keys():
			var acc_id: String = str(key_var).strip_edges()
			if acc_id == "":
				continue
			var entry_var: Variant = acc_dict[key_var]
			if not (entry_var is Dictionary):
				continue
			_accounts[acc_id] = _normalize_account_dict(acc_id, entry_var as Dictionary)

	var raw_order: Variant = data.get("account_order", [])
	if raw_order is Array:
		for id_var: Variant in (raw_order as Array):
			var ordered_id: String = str(id_var).strip_edges()
			if _accounts.has(ordered_id) and not _account_order.has(ordered_id):
				_account_order.append(ordered_id)

	for key_var: Variant in _accounts.keys():
		var acc_id: String = str(key_var)
		if not _account_order.has(acc_id):
			_account_order.append(acc_id)

	active_account_id = str(data.get("active_account_id", "")).strip_edges()

func _try_migrate_legacy_profile() -> bool:
	if not FileAccess.file_exists(LEGACY_SAVE_PATH):
		return false
	var parsed: Variant = _read_json_file(LEGACY_SAVE_PATH)
	if not (parsed is Dictionary):
		return false
	var legacy: Dictionary = parsed as Dictionary
	var new_id: String = _generate_account_id()
	var migrated: Dictionary = _normalize_account_dict(new_id, legacy)
	_accounts[new_id] = migrated
	_account_order.append(new_id)
	active_account_id = new_id
	return true

func _make_account_dict(acc_id: String, acc_name: String, acc_avatar: String) -> Dictionary:
	var now_str: String = Time.get_datetime_string_from_system(false, true)
	return {
		"id": acc_id,
		"player_name": acc_name,
		"avatar_id": acc_avatar,
		"unlocked_trophies": {},
		"level_progress": {},
		"current_streak": 0,
		"stats": _default_stats(),
		"created_at": now_str,
		"last_used_at": now_str
	}

func _normalize_account_dict(acc_id: String, raw: Dictionary) -> Dictionary:
	var now_str: String = Time.get_datetime_string_from_system(false, true)
	var clean_name: String = sanitize_name(str(raw.get("player_name", DEFAULT_NAME)))
	if clean_name.length() < 2:
		clean_name = DEFAULT_NAME

	var clean_avatar: String = str(raw.get("avatar_id", DEFAULT_AVATAR)).strip_edges()
	if clean_avatar == "":
		clean_avatar = DEFAULT_AVATAR

	var clean_trophies: Dictionary = {}
	var raw_trophies: Variant = raw.get("unlocked_trophies", {})
	if raw_trophies is Dictionary:
		clean_trophies = (raw_trophies as Dictionary).duplicate(true)

	var clean_progress: Dictionary = {}
	var raw_progress: Variant = raw.get("level_progress", {})
	if raw_progress is Dictionary:
		clean_progress = (raw_progress as Dictionary).duplicate(true)

	var clean_stats: Dictionary = _default_stats()
	var raw_stats: Variant = raw.get("stats", {})
	if raw_stats is Dictionary:
		var incoming_stats: Dictionary = raw_stats as Dictionary
		for key_var: Variant in clean_stats.keys():
			var key_str: String = str(key_var)
			if incoming_stats.has(key_str):
				clean_stats[key_str] = int(incoming_stats[key_str])

	var streak_val: int = maxi(0, int(raw.get("current_streak", 0)))

	var created_str: String = str(raw.get("created_at", now_str)).strip_edges()
	if created_str == "":
		created_str = now_str
	var last_used_str: String = str(raw.get("last_used_at", created_str)).strip_edges()
	if last_used_str == "":
		last_used_str = created_str

	return {
		"id": acc_id,
		"player_name": clean_name,
		"avatar_id": clean_avatar,
		"unlocked_trophies": clean_trophies,
		"level_progress": clean_progress,
		"current_streak": streak_val,
		"stats": clean_stats,
		"created_at": created_str,
		"last_used_at": last_used_str
	}

func _sync_active_to_store() -> void:
	if active_account_id == "":
		return
	var existing: Dictionary = {}
	if _accounts.has(active_account_id):
		existing = _accounts[active_account_id] as Dictionary
	var created_str: String = str(existing.get("created_at", Time.get_datetime_string_from_system(false, true)))
	var now_str: String = Time.get_datetime_string_from_system(false, true)
	_accounts[active_account_id] = {
		"id": active_account_id,
		"player_name": player_name,
		"avatar_id": avatar_id,
		"unlocked_trophies": unlocked_trophies.duplicate(true),
		"level_progress": level_progress.duplicate(true),
		"current_streak": current_streak,
		"stats": stats.duplicate(true),
		"created_at": created_str,
		"last_used_at": now_str
	}
	if not _account_order.has(active_account_id):
		_account_order.append(active_account_id)

func _load_active_from_store() -> void:
	if active_account_id == "" or not _accounts.has(active_account_id):
		return
	var data: Dictionary = _accounts[active_account_id] as Dictionary
	player_name = str(data.get("player_name", DEFAULT_NAME))
	avatar_id = str(data.get("avatar_id", DEFAULT_AVATAR))
	current_streak = maxi(0, int(data.get("current_streak", 0)))

	var t_var: Variant = data.get("unlocked_trophies", {})
	unlocked_trophies = (t_var as Dictionary).duplicate(true) if t_var is Dictionary else {}

	var p_var: Variant = data.get("level_progress", {})
	level_progress = (p_var as Dictionary).duplicate(true) if p_var is Dictionary else {}

	var s_var: Variant = data.get("stats", {})
	var base_stats: Dictionary = _default_stats()
	if s_var is Dictionary:
		var inc: Dictionary = s_var as Dictionary
		for key_var: Variant in base_stats.keys():
			var key_str: String = str(key_var)
			if inc.has(key_str):
				base_stats[key_str] = int(inc[key_str])
	stats = base_stats

func _persist_store() -> void:
	var payload: Dictionary = {
		"schema_version": 2,
		"active_account_id": active_account_id,
		"account_order": _account_order,
		"accounts": _accounts
	}
	var json_text: String = JSON.stringify(payload, "  ")
	_write_text_safe(ACCOUNTS_SAVE_PATH, json_text)

func _read_json_file(path: String) -> Variant:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var raw_text: String = file.get_as_text()
	file.close()
	return JSON.parse_string(raw_text)

func _write_text_safe(path: String, text: String) -> void:
	var tmp_path: String = path + ".tmp"
	var tmp_file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if tmp_file != null:
		tmp_file.store_string(text)
		tmp_file.flush()
		tmp_file.close()
		var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
		var abs_dst: String = ProjectSettings.globalize_path(path)
		var err: int = DirAccess.rename_absolute(abs_tmp, abs_dst)
		if err == OK:
			return
		DirAccess.remove_absolute(abs_tmp)

	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("Gagal menyimpan akaun ke: " + path)
		return
	file.store_string(text)
	file.flush()
	file.close()

func _generate_account_id() -> String:
	_id_counter += 1
	var unix_ts: int = int(Time.get_unix_time_from_system())
	var candidate: String = "acc_%d_%d" % [unix_ts, _id_counter]
	while _accounts.has(candidate):
		_id_counter += 1
		candidate = "acc_%d_%d" % [unix_ts, _id_counter]
	return candidate

func sanitize_name(raw_name: String) -> String:
	var cleaned: String = raw_name.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges()
	while cleaned.contains("  "):
		cleaned = cleaned.replace("  ", " ")
	if cleaned.length() > MAX_NAME_LENGTH:
		cleaned = cleaned.substr(0, MAX_NAME_LENGTH)
	return cleaned

# --- API Multi-Akaun ---

func get_account_count() -> int:
	return _account_order.size()

func get_active_account_id() -> String:
	return active_account_id

func get_accounts() -> Array[Dictionary]:
	_sync_active_to_store()
	var result: Array[Dictionary] = []
	for acc_id: String in _account_order:
		if not _accounts.has(acc_id):
			continue
		var entry: Dictionary = _accounts[acc_id] as Dictionary
		var t_dict_var: Variant = entry.get("unlocked_trophies", {})
		var t_count: int = (t_dict_var as Dictionary).size() if t_dict_var is Dictionary else 0
		var s_dict_var: Variant = entry.get("stats", {})
		var lvl_done: int = int((s_dict_var as Dictionary).get("levels_completed", 0)) if s_dict_var is Dictionary else 0
		var tot_stars: int = int((s_dict_var as Dictionary).get("total_stars", 0)) if s_dict_var is Dictionary else 0

		result.append({
			"id": acc_id,
			"player_name": str(entry.get("player_name", DEFAULT_NAME)),
			"avatar_id": str(entry.get("avatar_id", DEFAULT_AVATAR)),
			"unlocked_count": t_count,
			"levels_completed": lvl_done,
			"total_stars": tot_stars,
			"created_at": str(entry.get("created_at", "")),
			"last_used_at": str(entry.get("last_used_at", "")),
			"is_active": (acc_id == active_account_id)
		})
	return result

func create_account(raw_name: String, chosen_avatar_id: String = DEFAULT_AVATAR, auto_switch: bool = true) -> Dictionary:
	if _account_order.size() >= MAX_ACCOUNTS:
		return {"ok": false, "message": "Had maksimum %d akaun telah dicapai." % MAX_ACCOUNTS}

	var cleaned: String = sanitize_name(raw_name)
	if cleaned.length() < 2:
		return {"ok": false, "message": "Nama akaun mesti sekurang-kurangnya 2 aksara."}

	var final_avatar: String = chosen_avatar_id.strip_edges()
	if final_avatar == "":
		final_avatar = DEFAULT_AVATAR

	_sync_active_to_store()
	var new_id: String = _generate_account_id()
	_accounts[new_id] = _make_account_dict(new_id, cleaned, final_avatar)
	_account_order.append(new_id)

	if auto_switch:
		active_account_id = new_id
		_load_active_from_store()

	_persist_store()
	accounts_changed.emit()
	if auto_switch:
		account_switched.emit(new_id)
		profile_changed.emit()

	return {
		"ok": true,
		"account_id": new_id,
		"message": "Akaun baharu '%s' berjaya dicipta!" % cleaned
	}

func switch_account(target_account_id: String) -> Dictionary:
	var target: String = target_account_id.strip_edges()
	if target == "" or not _accounts.has(target):
		return {"ok": false, "message": "Akaun yang dipilih tidak ditemui."}
	if target == active_account_id:
		return {"ok": true, "account_id": target, "message": "Akaun '%s' sedang digunakan." % player_name}

	_sync_active_to_store()
	active_account_id = target
	_load_active_from_store()
	_sync_active_to_store()
	_persist_store()

	accounts_changed.emit()
	account_switched.emit(active_account_id)
	profile_changed.emit()

	return {
		"ok": true,
		"account_id": active_account_id,
		"message": "Berjaya tukar ke akaun: %s" % player_name
	}

func delete_account(target_account_id: String) -> Dictionary:
	var target: String = target_account_id.strip_edges()
	if target == "" or not _accounts.has(target):
		return {"ok": false, "message": "Akaun tidak ditemui."}
	if _account_order.size() <= 1:
		return {"ok": false, "message": "Sekurang-kurangnya satu akaun mesti dikekalkan."}

	var target_entry: Dictionary = _accounts[target] as Dictionary
	var removed_name: String = str(target_entry.get("player_name", DEFAULT_NAME))
	var was_active: bool = (target == active_account_id)

	if was_active:
		_sync_active_to_store()

	_accounts.erase(target)
	_account_order.erase(target)

	if was_active:
		active_account_id = _account_order[0]
		_load_active_from_store()
		_sync_active_to_store()

	_persist_store()
	accounts_changed.emit()
	if was_active:
		account_switched.emit(active_account_id)
		profile_changed.emit()

	var msg: String = "Akaun '%s' telah dipadam." % removed_name
	if was_active:
		msg = "Akaun '%s' dipadam. Kini aktif: %s." % [removed_name, player_name]
	return {"ok": true, "message": msg}

# --- API Kemajuan Tahap (Fasa 2 & Reset Fasa 4b2) ---

func set_current_level_id(level_id: int) -> void:
	current_level_id = maxi(1, level_id)

func get_current_level_id() -> int:
	return current_level_id

func get_level_progress(level_id: int) -> Dictionary:
	var key: String = str(level_id)
	if not level_progress.has(key):
		return {"completed": false, "stars": 0, "best_cmds": 0}
	var entry_var: Variant = level_progress[key]
	if entry_var is Dictionary:
		var entry: Dictionary = entry_var as Dictionary
		return {
			"completed": bool(entry.get("completed", false)),
			"stars": int(entry.get("stars", 0)),
			"best_cmds": int(entry.get("best_cmds", 0))
		}
	return {"completed": false, "stars": 0, "best_cmds": 0}

func get_level_stars(level_id: int) -> int:
	var info: Dictionary = get_level_progress(level_id)
	return int(info.get("stars", 0))

func is_level_unlocked(level_id: int) -> bool:
	if level_id <= 1:
		return true
	var prev_info: Dictionary = get_level_progress(level_id - 1)
	return bool(prev_info.get("completed", false))

func get_next_uncompleted_level(total_levels: int = DEFAULT_TOTAL_LEVELS) -> int:
	for lv_id: int in range(1, total_levels + 1):
		var info: Dictionary = get_level_progress(lv_id)
		if not bool(info.get("completed", false)):
			return lv_id
	return 1

func record_level_attempt_failed() -> void:
	current_streak = 0
	save_profile()

func record_level_result(level_id: int, earned_stars: int, cmd_count: int, clean_win: bool = true) -> Dictionary:
	var key: String = str(level_id)
	var prev: Dictionary = get_level_progress(level_id)
	var prev_stars: int = int(prev.get("stars", 0))
	var prev_best_cmds: int = int(prev.get("best_cmds", 0))

	var final_stars: int = maxi(prev_stars, clampi(earned_stars, 1, 3))
	var final_best_cmds: int = cmd_count
	if prev_best_cmds > 0 and prev_best_cmds < cmd_count:
		final_best_cmds = prev_best_cmds

	level_progress[key] = {
		"completed": true,
		"stars": final_stars,
		"best_cmds": final_best_cmds
	}

	if clean_win:
		current_streak += 1
	else:
		current_streak = 1

	var completed_count: int = 0
	var total_stars_sum: int = 0
	var perfect_count: int = 0
	for p_key_var: Variant in level_progress.keys():
		var p_entry_var: Variant = level_progress[p_key_var]
		if not (p_entry_var is Dictionary):
			continue
		var p_entry: Dictionary = p_entry_var as Dictionary
		if bool(p_entry.get("completed", false)):
			completed_count += 1
			var s_val: int = clampi(int(p_entry.get("stars", 0)), 0, 3)
			total_stars_sum += s_val
			if s_val >= 3:
				perfect_count += 1

	stats["levels_completed"] = completed_count
	stats["total_stars"] = total_stars_sum
	stats["perfect_runs"] = perfect_count
	if current_streak > int(stats.get("best_streak", 0)):
		stats["best_streak"] = current_streak

	var newly_unlocked: Array[String] = _check_trophies()
	save_profile()
	profile_changed.emit()
	accounts_changed.emit()

	return {
		"stars": clampi(earned_stars, 1, 3),
		"best_stars": final_stars,
		"new_best": final_stars > prev_stars,
		"new_trophies": newly_unlocked
	}

func reset_active_level_progress() -> Dictionary:
	var progress_keys: Array[String] = [
		"levels_completed",
		"total_stars",
		"perfect_runs",
		"best_streak"
	]

	level_progress.clear()
	current_streak = 0
	current_level_id = 1
	for stat_k: String in progress_keys:
		stats[stat_k] = 0

	var to_remove: Array[String] = []
	var trophy_list: Array[Dictionary] = TrophyData.get_all()
	for t: Dictionary in trophy_list:
		var t_id: String = str(t.get("id", ""))
		var target_key: String = str(t.get("target_key", ""))
		if progress_keys.has(target_key) and unlocked_trophies.has(t_id):
			to_remove.append(t_id)

	for rem_id: String in to_remove:
		unlocked_trophies.erase(rem_id)

	save_profile()
	profile_changed.emit()
	accounts_changed.emit()

	var msg: String = "Kemajuan tahap bagi '%s' telah ditetapkan semula." % player_name
	if to_remove.size() > 0:
		msg = "Kemajuan tahap '%s' di-reset (%d trofi kemajuan dikunci semula)." % [player_name, to_remove.size()]
	return {
		"ok": true,
		"removed_trophies": to_remove.size(),
		"message": msg
	}

# --- API Profil & Trofi Aktif ---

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
	accounts_changed.emit()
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
	accounts_changed.emit()
	return newly_unlocked

func register_trophy_room_visit() -> Array[String]:
	stats["trophy_visits"] = int(stats.get("trophy_visits", 0)) + 1
	var newly_unlocked: Array[String] = _check_trophies()
	save_profile()
	accounts_changed.emit()
	return newly_unlocked

func set_stat(stat_key: String, value: int) -> Array[String]:
	stats[stat_key] = value
	var newly_unlocked: Array[String] = _check_trophies()
	save_profile()
	profile_changed.emit()
	accounts_changed.emit()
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
