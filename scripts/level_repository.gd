extends RefCounted

const LEVELS_PATH: String = "res://data/levels.json"

static var _loaded: bool = false
static var _zones: Array[Dictionary] = []
static var _levels: Array[Dictionary] = []

static func ensure_loaded(force_reload: bool = false) -> void:
	if _loaded and not force_reload:
		return
	_loaded = true
	_zones.clear()
	_levels.clear()

	if not FileAccess.file_exists(LEVELS_PATH):
		push_error("Fail tahap tidak ditemui: " + LEVELS_PATH)
		return

	var file: FileAccess = FileAccess.open(LEVELS_PATH, FileAccess.READ)
	if file == null:
		push_error("Gagal membuka fail tahap: " + LEVELS_PATH)
		return

	var raw_text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(raw_text)
	if not (parsed is Dictionary):
		push_error("Format JSON tahap tidak sah.")
		return

	var root: Dictionary = parsed as Dictionary
	var raw_zones: Variant = root.get("zones", [])
	if raw_zones is Array:
		for z_var: Variant in (raw_zones as Array):
			if z_var is Dictionary:
				_zones.append(z_var as Dictionary)

	var raw_levels: Variant = root.get("levels", [])
	if raw_levels is Array:
		for l_var: Variant in (raw_levels as Array):
			if l_var is Dictionary:
				_levels.append(l_var as Dictionary)

static func get_zones() -> Array[Dictionary]:
	ensure_loaded()
	return _zones

static func get_all_levels() -> Array[Dictionary]:
	ensure_loaded()
	return _levels

static func get_total_levels() -> int:
	ensure_loaded()
	return _levels.size()

static func get_level_by_id(level_id: int) -> Dictionary:
	ensure_loaded()
	for lv: Dictionary in _levels:
		if int(lv.get("id", -1)) == level_id:
			return lv
	if _levels.size() > 0:
		return _levels[0]
	return {}

static func get_zone_levels(zone_id: int) -> Array[Dictionary]:
	ensure_loaded()
	var result: Array[Dictionary] = []
	for lv: Dictionary in _levels:
		if int(lv.get("zone", 1)) == zone_id:
			result.append(lv)
	return result

static func get_next_level_id(current_id: int) -> int:
	ensure_loaded()
	var found_current: bool = false
	for lv: Dictionary in _levels:
		var lv_id: int = int(lv.get("id", -1))
		if found_current:
			return lv_id
		if lv_id == current_id:
			found_current = true
	return -1

static func count_stars_in_level(level_dict: Dictionary) -> int:
	var count: int = 0
	var grid_var: Variant = level_dict.get("grid", [])
	if not (grid_var is Array):
		return 0
	for row_var: Variant in (grid_var as Array):
		var row_str: String = str(row_var)
		for i: int in range(row_str.length()):
			if row_str.substr(i, 1) == "*":
				count += 1
	return count

static func get_zone_accent(zone_id: int) -> Color:
	match zone_id:
		1:
			return Color.from_string("#38bdf8", Color(0.22, 0.74, 0.97, 1.0))
		2:
			return Color.from_string("#fb923c", Color(0.98, 0.57, 0.24, 1.0))
		3:
			return Color.from_string("#a78bfa", Color(0.65, 0.55, 0.98, 1.0))
		4:
			return Color.from_string("#f472b6", Color(0.96, 0.45, 0.71, 1.0))
		_:
			return Color(0.22, 0.74, 0.97, 1.0)
