extends Control

const LevelRepository = preload("res://scripts/level_repository.gd")
const AvatarData = preload("res://scripts/avatar_data.gd")
const TrophyData = preload("res://scripts/trophy_data.gd")
const SoundFXScript = preload("res://scripts/sound_fx.gd")
const Board3DScript = preload("res://scripts/game_board_3d.gd")

const DIR_VEC: Array[Vector2i] = [
	Vector2i(0, -1), # 0 = Utara
	Vector2i(1, 0),  # 1 = Timur
	Vector2i(0, 1),  # 2 = Selatan
	Vector2i(-1, 0)  # 3 = Barat
]

const MAX_EXPANDED_STEPS: int = 120

@onready var back_btn: Button = $SafeArea/VBox/TopBarRow/BackButton
@onready var mute_btn: Button = $SafeArea/VBox/TopBarRow/MuteButton
@onready var cam_reset_btn: Button = $SafeArea/VBox/TopBarRow/CamResetButton
@onready var level_title_lbl: Label = $SafeArea/VBox/LevelInfo/LevelTitleLabel
@onready var level_sub_lbl: Label = $SafeArea/VBox/LevelInfo/LevelSubLabel

@onready var vp_container: SubViewportContainer = $SafeArea/VBox/BoardFrame/SubViewportContainer
@onready var sub_vp: SubViewport = $SafeArea/VBox/BoardFrame/SubViewportContainer/SubViewport
@onready var hint_btn: Button = $SafeArea/VBox/BoardFrame/HudMargin/HintButton
@onready var tip_label: Label = $SafeArea/VBox/BoardFrame/HudMargin/TipOverlay/TipLabel
@onready var star_hud_label: Label = $SafeArea/VBox/BoardFrame/HudMargin/HudPill/HudLabel

@onready var queue_header_label: Label = $SafeArea/VBox/QueueCard/QueueMargin/QueueVBox/HeaderRow/QueueHeaderLabel
@onready var par_badge_label: Label = $SafeArea/VBox/QueueCard/QueueMargin/QueueVBox/HeaderRow/ParBadgeLabel
@onready var tab_row: HBoxContainer = $SafeArea/VBox/QueueCard/QueueMargin/QueueVBox/TabRow
@onready var tab_main_btn: Button = $SafeArea/VBox/QueueCard/QueueMargin/QueueVBox/TabRow/TabMainButton
@onready var tab_func_btn: Button = $SafeArea/VBox/QueueCard/QueueMargin/QueueVBox/TabRow/TabFuncButton
@onready var queue_flow: HFlowContainer = $SafeArea/VBox/QueueCard/QueueMargin/QueueVBox/QueueScroll/QueueFlow

@onready var status_label: Label = $SafeArea/VBox/StatusLabel
@onready var cmd_left_btn: Button = $SafeArea/VBox/CmdRow/CmdLeftButton
@onready var cmd_fwd_btn: Button = $SafeArea/VBox/CmdRow/CmdFwdButton
@onready var cmd_right_btn: Button = $SafeArea/VBox/CmdRow/CmdRightButton
@onready var cmd_func_btn: Button = $SafeArea/VBox/CmdRow/CmdFuncButton

@onready var delete_btn: Button = $SafeArea/VBox/ActionRow/DeleteButton
@onready var clear_btn: Button = $SafeArea/VBox/ActionRow/ClearButton
@onready var speed_btn: Button = $SafeArea/VBox/ActionRow/SpeedButton
@onready var run_btn: Button = $SafeArea/VBox/ActionRow/RunButton

@onready var win_overlay: ColorRect = $WinOverlay
@onready var win_title_lbl: Label = $WinOverlay/WinCard/WinMargin/WinVBox/WinTitleLabel
@onready var win_stars_lbl: Label = $WinOverlay/WinCard/WinMargin/WinVBox/WinStarsLabel
@onready var win_detail_lbl: Label = $WinOverlay/WinCard/WinMargin/WinVBox/WinDetailLabel
@onready var win_trophy_lbl: Label = $WinOverlay/WinCard/WinMargin/WinVBox/WinTrophyLabel
@onready var win_retry_btn: Button = $WinOverlay/WinCard/WinMargin/WinVBox/WinBtnRow/WinRetryButton
@onready var win_next_btn: Button = $WinOverlay/WinCard/WinMargin/WinVBox/WinBtnRow/WinNextButton

var _sfx: Node = null
var _board: Node3D = null

var _level_id: int = 1
var _level_data: Dictionary = {}
var _grid_w: int = 5
var _grid_h: int = 5
var _start_pos: Vector2i = Vector2i.ZERO
var _goal_pos: Vector2i = Vector2i.ZERO
var _start_dir: int = 1
var _walls: Dictionary = {}
var _stars_orig: Dictionary = {}
var _crumble_tiles: Dictionary = {}
var _switches_map: Dictionary = {}
var _doors_map: Dictionary = {}
var _teleporters_map: Dictionary = {}
var _hint_path: String = ""
var _hint_active: bool = false
var _allow_func: bool = false
var _max_main: int = 12
var _max_func: int = 0
var _par_cmds: int = 6

var _main_queue: Array[String] = []
var _func_queue: Array[String] = []
var _active_tab: String = "MAIN"
var _is_running: bool = false
var _fast_speed: bool = false
var _run_token: int = 0
var _failed_this_level: bool = false
var _active_main_idx: int = -1
var _active_func_idx: int = -1

var _touches: Dictionary = {}
var _last_pinch_dist: float = -1.0
var _mouse_dragging: bool = false

func _ready() -> void:
	_sfx = SoundFXScript.new()
	add_child(_sfx)

	_board = Board3DScript.new()
	sub_vp.add_child(_board)
	sub_vp.msaa_3d = Viewport.MSAA_2X

	back_btn.pressed.connect(_on_back_pressed)
	mute_btn.pressed.connect(_on_mute_pressed)
	cam_reset_btn.pressed.connect(_on_cam_reset_pressed)
	hint_btn.pressed.connect(_on_hint_pressed)
	vp_container.gui_input.connect(_on_viewport_gui_input)

	tab_main_btn.pressed.connect(_on_tab_changed.bind("MAIN"))
	tab_func_btn.pressed.connect(_on_tab_changed.bind("P1"))

	cmd_left_btn.pressed.connect(_on_add_cmd.bind("L"))
	cmd_fwd_btn.pressed.connect(_on_add_cmd.bind("F"))
	cmd_right_btn.pressed.connect(_on_add_cmd.bind("R"))
	cmd_func_btn.pressed.connect(_on_add_cmd.bind("P"))

	delete_btn.pressed.connect(_on_delete_last)
	clear_btn.pressed.connect(_on_clear_queue)
	speed_btn.pressed.connect(_on_toggle_speed)
	run_btn.pressed.connect(_on_run_or_stop_pressed)

	win_retry_btn.pressed.connect(_on_win_retry_pressed)
	win_next_btn.pressed.connect(_on_win_next_pressed)
	win_overlay.visible = false

	_update_mute_button()

	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null and profile_node.has_method("get_current_level_id"):
		_level_id = int(profile_node.call("get_current_level_id"))
	else:
		_level_id = 1

	_load_level(_level_id)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if win_overlay.visible:
			_on_win_retry_pressed()
		else:
			_on_back_pressed()

func _load_level(level_id: int) -> void:
	_stop_execution(false)
	win_overlay.visible = false
	_level_id = level_id
	_level_data = LevelRepository.get_level_by_id(level_id)
	if _level_data.is_empty():
		status_label.text = "Ralat: Data tahap tidak dapat dimuatkan."
		return

	var total_lvls: int = LevelRepository.get_total_levels()
	var z_id: int = int(_level_data.get("zone", 1))
	level_title_lbl.text = "TAHAP %d/%d • %s" % [_level_id, total_lvls, str(_level_data.get("title", ""))]
	level_sub_lbl.text = "Zon %d • Seret papan untuk pusing kamera" % z_id
	tip_label.text = str(_level_data.get("tip", ""))

	_allow_func = bool(_level_data.get("allow_func", false))
	_max_main = int(_level_data.get("max_main", 16))
	_max_func = int(_level_data.get("max_func", 6))
	_par_cmds = int(_level_data.get("par", 10))
	_start_dir = int(_level_data.get("start_dir", 1))
	_hint_path = str(_level_data.get("hint_path", "")).strip_edges().to_upper()
	_hint_active = false

	_walls.clear()
	_stars_orig.clear()
	_crumble_tiles.clear()
	_switches_map.clear()
	_doors_map.clear()
	_teleporters_map.clear()

	var rows: Array = _level_data.get("grid", []) as Array
	_grid_h = rows.size()
	_grid_w = str(rows[0]).length() if _grid_h > 0 else 5

	for y: int in range(_grid_h):
		var r_str: String = str(rows[y])
		for x: int in range(_grid_w):
			var c: String = r_str.substr(x, 1)
			var gp: Vector2i = Vector2i(x, y)
			if c == "#":
				_walls[gp] = true
			elif c == "S":
				_start_pos = gp
			elif c == "G":
				_goal_pos = gp
			elif c == "*":
				_stars_orig[gp] = true
			elif c == "B":
				_crumble_tiles[gp] = true

	var sw_var: Variant = _level_data.get("switches", [])
	if sw_var is Array:
		for sw_item: Variant in (sw_var as Array):
			if sw_item is Dictionary:
				var sd: Dictionary = sw_item as Dictionary
				_switches_map[Vector2i(int(sd.get("x", 0)), int(sd.get("y", 0)))] = str(sd.get("color", "cyan"))

	var dr_var: Variant = _level_data.get("doors", [])
	if dr_var is Array:
		for dr_item: Variant in (dr_var as Array):
			if dr_item is Dictionary:
				var dd: Dictionary = dr_item as Dictionary
				_doors_map[Vector2i(int(dd.get("x", 0)), int(dd.get("y", 0)))] = str(dd.get("color", "cyan"))

	var tp_var: Variant = _level_data.get("teleporters", [])
	if tp_var is Array:
		for tp_item: Variant in (tp_var as Array):
			if tp_item is Dictionary:
				var td: Dictionary = tp_item as Dictionary
				var pa: Vector2i = Vector2i(int(td.get("ax", 0)), int(td.get("ay", 0)))
				var pb: Vector2i = Vector2i(int(td.get("bx", 0)), int(td.get("by", 0)))
				var tcol: String = str(td.get("color", "magenta"))
				_teleporters_map[pa] = {"dest": pb, "color": tcol}
				_teleporters_map[pb] = {"dest": pa, "color": tcol}

	var accent: Color = Color(0.22, 0.74, 0.97, 1.0)
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null:
		var av_id: String = str(profile_node.get("avatar_id"))
		accent = AvatarData.get_accent_color(av_id)

	_board.call("build_level", _level_data, accent)

	_main_queue.clear()
	_func_queue.clear()
	_active_tab = "MAIN"
	_failed_this_level = false
	_active_main_idx = -1
	_active_func_idx = -1

	tab_row.visible = _allow_func
	cmd_func_btn.visible = _allow_func
	var cmd_font_sz: int = 31 if _allow_func else 36
	cmd_left_btn.add_theme_font_size_override("font_size", cmd_font_sz)
	cmd_fwd_btn.add_theme_font_size_override("font_size", cmd_font_sz)
	cmd_right_btn.add_theme_font_size_override("font_size", cmd_font_sz)
	cmd_func_btn.add_theme_font_size_override("font_size", cmd_font_sz)

	hint_btn.visible = (_hint_path != "")
	hint_btn.text = "? TIP"
	star_hud_label.text = "★ 0/%d" % _stars_orig.size()
	status_label.text = "Susun arahan anda, kemudian tekan MULA!"
	status_label.add_theme_color_override("font_color", Color(0.219608, 0.741176, 0.972549, 1.0))

	_refresh_queue_ui()
	_update_tab_styles()
	_update_controls_state()

func _on_hint_pressed() -> void:
	if _hint_path == "":
		return
	if _hint_active:
		_hint_active = false
		_board.call("clear_hints")
		hint_btn.text = "? TIP"
		tip_label.text = str(_level_data.get("tip", ""))
		_sfx.call("play_sfx", "tap")
		return

	_hint_active = true
	hint_btn.text = "TUTUP TIP"
	_sfx.call("play_sfx", "hint")

	var preview_tiles: Array[Vector2i] = []
	var seen_tiles: Dictionary = {}
	var sim_pos: Vector2i = _start_pos
	var sim_dir: int = _start_dir
	var step_labels: PackedStringArray = PackedStringArray()
	var preview_cmds: int = mini(_hint_path.length(), 8)
	for i: int in range(_hint_path.length()):
		var ch: String = _hint_path.substr(i, 1)
		if i < preview_cmds:
			match ch:
				"F":
					step_labels.append("↑")
				"L":
					step_labels.append("↺")
				"R":
					step_labels.append("↻")
		if ch == "L":
			sim_dir = posmod(sim_dir + 3, 4)
		elif ch == "R":
			sim_dir = posmod(sim_dir + 1, 4)
		elif ch == "F":
			sim_pos += DIR_VEC[sim_dir]
			if not seen_tiles.has(sim_pos) and preview_tiles.size() < 5:
				seen_tiles[sim_pos] = true
				preview_tiles.append(sim_pos)
			if _teleporters_map.has(sim_pos):
				var tp_info: Dictionary = _teleporters_map[sim_pos] as Dictionary
				sim_pos = tp_info["dest"] as Vector2i
				if not seen_tiles.has(sim_pos) and preview_tiles.size() < 5:
					seen_tiles[sim_pos] = true
					preview_tiles.append(sim_pos)

	_board.call("show_hint_tiles", preview_tiles)
	tip_label.text = "Petunjuk (%d langkah awal): %s" % [preview_cmds, " ".join(step_labels)]

func _on_viewport_gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te: InputEventScreenTouch = event as InputEventScreenTouch
		if te.pressed:
			_touches[te.index] = te.position
		else:
			_touches.erase(te.index)
			if _touches.size() < 2:
				_last_pinch_dist = -1.0
	elif event is InputEventScreenDrag:
		var de: InputEventScreenDrag = event as InputEventScreenDrag
		_touches[de.index] = de.position
		if _touches.size() >= 2:
			var keys: Array = _touches.keys()
			var p0: Vector2 = _touches[keys[0]] as Vector2
			var p1: Vector2 = _touches[keys[1]] as Vector2
			var dist: float = p0.distance_to(p1)
			if _last_pinch_dist > 0.0:
				var delta_d: float = (_last_pinch_dist - dist) * 0.032
				_board.call("zoom_by", delta_d)
			_last_pinch_dist = dist
		else:
			_board.call("orbit_by", -de.relative.x * 0.0085, de.relative.y * 0.007)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_board.call("zoom_by", -0.9)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_board.call("zoom_by", 0.9)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_dragging = mb.pressed
	elif event is InputEventMouseMotion and _mouse_dragging and _touches.is_empty():
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_board.call("orbit_by", -mm.relative.x * 0.0085, mm.relative.y * 0.007)

func _on_tab_changed(tab_name: String) -> void:
	if _is_running:
		return
	if tab_name == "P1" and not _allow_func:
		return
	_active_tab = tab_name
	_sfx.call("play_sfx", "tap")
	_update_tab_styles()
	_update_controls_state()

func _update_tab_styles() -> void:
	tab_main_btn.text = "MAIN (%d/%d)" % [_main_queue.size(), _max_main]
	tab_func_btn.text = "P1 (%d/%d)" % [_func_queue.size(), _max_func]
	_style_tab_btn(tab_main_btn, _active_tab == "MAIN", Color(0.055, 0.647, 0.914, 1.0))
	_style_tab_btn(tab_func_btn, _active_tab == "P1", Color(0.65, 0.55, 0.98, 1.0))

func _style_tab_btn(btn: Button, active: bool, active_col: Color) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.set_corner_radius_all(14)
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	if active:
		sb.bg_color = active_col
		sb.set_border_width_all(0)
		btn.add_theme_color_override("font_color", Color(0.04, 0.07, 0.13, 1.0))
	else:
		sb.bg_color = Color(0.118, 0.161, 0.231, 1.0)
		sb.border_color = Color(0.28, 0.34, 0.42, 1.0)
		sb.set_border_width_all(2)
		btn.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94, 1.0))
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)

func _on_add_cmd(cmd: String) -> void:
	if _is_running:
		return
	if cmd == "P" and (not _allow_func or _active_tab == "P1"):
		status_label.text = "P1 hanya boleh dipanggil dari barisan MAIN."
		return

	if _active_tab == "MAIN":
		if _main_queue.size() >= _max_main:
			status_label.text = "Had barisan MAIN penuh (%d/%d)!" % [_main_queue.size(), _max_main]
			_sfx.call("play_sfx", "delete")
			return
		_main_queue.append(cmd)
	else:
		if _func_queue.size() >= _max_func:
			status_label.text = "Had slot P1 penuh (%d/%d)!" % [_func_queue.size(), _max_func]
			_sfx.call("play_sfx", "delete")
			return
		_func_queue.append(cmd)

	_sfx.call("play_sfx", "tap")
	_refresh_queue_ui()
	_update_tab_styles()

func _on_delete_last() -> void:
	if _is_running:
		return
	if _active_tab == "MAIN":
		if _main_queue.size() > 0:
			_main_queue.pop_back()
	else:
		if _func_queue.size() > 0:
			_func_queue.pop_back()
	_sfx.call("play_sfx", "delete")
	_refresh_queue_ui()
	_update_tab_styles()

func _on_clear_queue() -> void:
	if _is_running:
		return
	if _active_tab == "MAIN":
		_main_queue.clear()
	else:
		_func_queue.clear()
	_sfx.call("play_sfx", "delete")
	_board.call("reset_entities")
	star_hud_label.text = "★ 0/%d" % _stars_orig.size()
	_refresh_queue_ui()
	_update_tab_styles()

func _on_remove_at(is_func: bool, idx: int) -> void:
	if _is_running:
		return
	if is_func:
		if idx >= 0 and idx < _func_queue.size():
			_func_queue.remove_at(idx)
	else:
		if idx >= 0 and idx < _main_queue.size():
			_main_queue.remove_at(idx)
	_sfx.call("play_sfx", "delete")
	_refresh_queue_ui()
	_update_tab_styles()

func _on_toggle_speed() -> void:
	_fast_speed = not _fast_speed
	speed_btn.text = "2×" if _fast_speed else "1×"
	_sfx.call("play_sfx", "tap")

func _on_mute_pressed() -> void:
	_sfx.call("toggle_mute")
	_update_mute_button()

func _update_mute_button() -> void:
	var is_muted: bool = bool(_sfx.get("muted"))
	mute_btn.text = "SENYAP" if is_muted else "BUNYI"

func _on_cam_reset_pressed() -> void:
	_sfx.call("play_sfx", "tap")
	_board.call("reset_camera")

func _total_cmds_used() -> int:
	return _main_queue.size() + (_func_queue.size() if _allow_func else 0)

func _refresh_queue_ui() -> void:
	for child: Node in queue_flow.get_children():
		child.queue_free()

	var used_total: int = _total_cmds_used()
	if _active_tab == "MAIN":
		queue_header_label.text = "BARISAN MAIN (%d/%d)" % [_main_queue.size(), _max_main]
	else:
		queue_header_label.text = "FUNGSI P1 (%d/%d)" % [_func_queue.size(), _max_func]

	par_badge_label.text = "Guna: %d | Par ≤%d" % [used_total, _par_cmds]
	if used_total <= _par_cmds:
		par_badge_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.6, 1.0))
	else:
		par_badge_label.add_theme_color_override("font_color", Color(0.984, 0.749, 0.141, 1.0))

	var target_list: Array[String] = _main_queue if _active_tab == "MAIN" else _func_queue
	var is_func_view: bool = (_active_tab == "P1")

	if target_list.is_empty():
		var empty_lbl: Label = Label.new()
		empty_lbl.text = "Tekan butang arahan di bawah untuk menambah langkah..." if not is_func_view else "Tambah langkah berulang dalam P1, kemudian panggil P1 di MAIN!"
		empty_lbl.custom_minimum_size = Vector2(880.0, 0.0)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 28)
		empty_lbl.add_theme_color_override("font_color", Color(0.54, 0.62, 0.72, 1.0))
		queue_flow.add_child(empty_lbl)
		return

	for i: int in range(target_list.size()):
		var cmd: String = target_list[i]
		var active_here: bool = (_active_func_idx == i) if is_func_view else (_active_main_idx == i)
		var chip: Button = Button.new()
		chip.text = _cmd_label(cmd)
		chip.custom_minimum_size = Vector2(142.0, 76.0)
		chip.pressed.connect(_on_remove_at.bind(is_func_view, i))

		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.set_corner_radius_all(14)
		sb.content_margin_left = 16.0
		sb.content_margin_right = 16.0
		sb.content_margin_top = 10.0
		sb.content_margin_bottom = 10.0
		var base_col: Color = _cmd_color(cmd)
		if active_here:
			sb.bg_color = Color(0.984, 0.749, 0.141, 1.0)
			sb.border_color = Color(1.0, 0.96, 0.78, 1.0)
			sb.set_border_width_all(3)
			chip.add_theme_color_override("font_color", Color(0.05, 0.08, 0.14, 1.0))
		else:
			sb.bg_color = base_col.darkened(0.66)
			sb.border_color = base_col
			sb.set_border_width_all(2)
			chip.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0))

		chip.add_theme_stylebox_override("normal", sb)
		chip.add_theme_stylebox_override("hover", sb)
		chip.add_theme_stylebox_override("pressed", sb)
		chip.add_theme_font_size_override("font_size", 32)
		queue_flow.add_child(chip)

func _cmd_label(cmd: String) -> String:
	match cmd:
		"F":
			return "↑ Maju"
		"L":
			return "↺ Kiri"
		"R":
			return "↻ Kanan"
		"P":
			return "P1"
		_:
			return cmd

func _cmd_color(cmd: String) -> Color:
	match cmd:
		"F":
			return Color.from_string("#38bdf8", Color(0.22, 0.74, 0.97, 1.0))
		"L":
			return Color.from_string("#34d399", Color(0.20, 0.83, 0.60, 1.0))
		"R":
			return Color.from_string("#fb923c", Color(0.98, 0.57, 0.24, 1.0))
		"P":
			return Color.from_string("#a78bfa", Color(0.65, 0.55, 0.98, 1.0))
		_:
			return Color(0.6, 0.65, 0.72, 1.0)

func _update_controls_state() -> void:
	cmd_left_btn.disabled = _is_running
	cmd_fwd_btn.disabled = _is_running
	cmd_right_btn.disabled = _is_running
	cmd_func_btn.disabled = _is_running or (_active_tab == "P1")
	delete_btn.disabled = _is_running
	clear_btn.disabled = _is_running
	tab_main_btn.disabled = _is_running
	tab_func_btn.disabled = _is_running
	run_btn.text = "HENTI" if _is_running else "MULA"

	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.set_corner_radius_all(18)
	sb.content_margin_top = 22.0
	sb.content_margin_bottom = 22.0
	sb.bg_color = Color(0.882, 0.114, 0.282, 1.0) if _is_running else Color(0.063, 0.725, 0.506, 1.0)
	run_btn.add_theme_stylebox_override("normal", sb)
	run_btn.add_theme_stylebox_override("hover", sb)
	run_btn.add_theme_stylebox_override("pressed", sb)

func _on_run_or_stop_pressed() -> void:
	if _is_running:
		_stop_execution(true)
		status_label.text = "Pelaksanaan dihentikan — ubah suai arahan dan cuba lagi."
		status_label.add_theme_color_override("font_color", Color(0.984, 0.749, 0.141, 1.0))
		return
	if _main_queue.is_empty():
		status_label.text = "Masukkan sekurang-kurangnya satu arahan ke barisan MAIN!"
		status_label.add_theme_color_override("font_color", Color(0.984, 0.443, 0.522, 1.0))
		_sfx.call("play_sfx", "delete")
		return
	_run_program()

func _stop_execution(reset_visuals: bool) -> void:
	_run_token += 1
	_is_running = false
	_active_main_idx = -1
	_active_func_idx = -1
	if reset_visuals and _board != null:
		_board.call("reset_entities")
		star_hud_label.text = "★ 0/%d" % _stars_orig.size()
	_refresh_queue_ui()
	_update_controls_state()

func _build_execution_plan() -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	for mi: int in range(_main_queue.size()):
		var cmd: String = _main_queue[mi]
		if cmd == "P":
			for fi: int in range(_func_queue.size()):
				var fcmd: String = _func_queue[fi]
				if fcmd != "P":
					plan.append({"cmd": fcmd, "main_idx": mi, "func_idx": fi})
					if plan.size() >= MAX_EXPANDED_STEPS:
						return plan
		else:
			plan.append({"cmd": cmd, "main_idx": mi, "func_idx": -1})
			if plan.size() >= MAX_EXPANDED_STEPS:
				return plan
	return plan

func _run_program() -> void:
	_run_token += 1
	var my_token: int = _run_token
	_is_running = true
	_update_controls_state()

	_board.call("reset_entities")
	var pos: Vector2i = _start_pos
	var dir_idx: int = _start_dir
	var collected_stars: Dictionary = {}
	var opened_colors: Dictionary = {}
	var broken_tiles: Dictionary = {}
	var total_stars: int = _stars_orig.size()
	star_hud_label.text = "★ 0/%d" % total_stars
	_board.call("add_trail_at", pos)

	status_label.text = "Robot sedang bergerak..."
	status_label.add_theme_color_override("font_color", Color(0.219608, 0.741176, 0.972549, 1.0))

	var plan: Array[Dictionary] = _build_execution_plan()
	if plan.is_empty():
		_handle_fail("Barisan arahan kosong (semak P1 anda)!")
		return

	var step_dur: float = 0.19 if _fast_speed else 0.34
	var turn_dur: float = 0.15 if _fast_speed else 0.25
	var tp_dur: float = 0.22 if _fast_speed else 0.36

	for step_dict: Dictionary in plan:
		if my_token != _run_token or not is_inside_tree():
			return

		var cmd: String = str(step_dict.get("cmd", "F"))
		_active_main_idx = int(step_dict.get("main_idx", -1))
		_active_func_idx = int(step_dict.get("func_idx", -1))
		_refresh_queue_ui()

		if cmd == "L":
			dir_idx = posmod(dir_idx + 3, 4)
			_sfx.call("play_sfx", "turn")
			await _board.animate_turn(-1, turn_dur)
		elif cmd == "R":
			dir_idx = posmod(dir_idx + 1, 4)
			_sfx.call("play_sfx", "turn")
			await _board.animate_turn(1, turn_dur)
		elif cmd == "F":
			var dvec: Vector2i = DIR_VEC[dir_idx]
			var next_pos: Vector2i = pos + dvec

			if next_pos.x < 0 or next_pos.x >= _grid_w or next_pos.y < 0 or next_pos.y >= _grid_h:
				_sfx.call("play_sfx", "bump")
				await _board.animate_bump(dvec, 0.32)
				if my_token != _run_token or not is_inside_tree():
					return
				_handle_fail("Terkeluar dari sempadan papan! Cuba ubah arah.")
				return

			if _walls.has(next_pos):
				_sfx.call("play_sfx", "bump")
				await _board.animate_bump(dvec, 0.32)
				if my_token != _run_token or not is_inside_tree():
					return
				_handle_fail("Langgar dinding! Pusing lebih awal sebelum Maju.")
				return

			if broken_tiles.has(next_pos):
				_sfx.call("play_sfx", "bump")
				await _board.animate_bump(dvec, 0.32)
				if my_token != _run_token or not is_inside_tree():
					return
				_handle_fail("Jubin sudah runtuh! Rancang laluan sekali lalu.")
				return

			if _doors_map.has(next_pos):
				var door_col: String = str(_doors_map[next_pos])
				if not opened_colors.has(door_col):
					_sfx.call("play_sfx", "bump")
					await _board.animate_bump(dvec, 0.32)
					if my_token != _run_token or not is_inside_tree():
						return
					var col_bm: String = "jingga" if door_col == "orange" else "biru"
					_handle_fail("Pintu %s berkunci! Pijak suis %s dahulu." % [col_bm, col_bm])
					return

			var prev_pos: Vector2i = pos
			if _crumble_tiles.has(prev_pos) and not broken_tiles.has(prev_pos):
				broken_tiles[prev_pos] = true
				_board.call("collapse_crumble_at", prev_pos)
				_sfx.call("play_sfx", "crumble")

			pos = next_pos
			_sfx.call("play_sfx", "step")
			await _board.animate_move_to(pos, step_dur)
			if my_token != _run_token or not is_inside_tree():
				return

			_board.call("add_trail_at", pos)
			_check_tile_events(pos, collected_stars, opened_colors, total_stars)

			if _teleporters_map.has(pos):
				var tp_info: Dictionary = _teleporters_map[pos] as Dictionary
				var dest: Vector2i = tp_info["dest"] as Vector2i
				var tcol: String = str(tp_info.get("color", "magenta"))
				_sfx.call("play_sfx", "teleport")
				status_label.text = "Teleport diaktifkan!"
				await _board.animate_teleport(dest, tcol, tp_dur)
				if my_token != _run_token or not is_inside_tree():
					return
				pos = dest
				_board.call("add_trail_at", pos)
				_check_tile_events(pos, collected_stars, opened_colors, total_stars)

			if pos == _goal_pos:
				_sfx.call("play_sfx", "win")
				await _board.animate_victory()
				if my_token != _run_token or not is_inside_tree():
					return
				_handle_win(collected_stars.size(), total_stars)
				return

	if my_token != _run_token or not is_inside_tree():
		return
	_sfx.call("play_sfx", "bump")
	_handle_fail("Arahan tamat sebelum sampai ke portal hijau!")

func _check_tile_events(pos: Vector2i, collected_stars: Dictionary, opened_colors: Dictionary, total_stars: int) -> void:
	if _stars_orig.has(pos) and not collected_stars.has(pos):
		collected_stars[pos] = true
		_board.call("collect_star_at", pos)
		_sfx.call("play_sfx", "star")
		star_hud_label.text = "★ %d/%d" % [collected_stars.size(), total_stars]

	if _switches_map.has(pos):
		var sw_col: String = str(_switches_map[pos])
		if not opened_colors.has(sw_col):
			opened_colors[sw_col] = true
			_board.call("activate_switch_color", sw_col)
			_sfx.call("play_sfx", "switch_on")
			var sw_bm: String = "jingga" if sw_col == "orange" else "biru"
			status_label.text = "Suis %s diaktifkan — pintu dibuka!" % sw_bm

func _handle_fail(reason: String) -> void:
	_is_running = false
	_active_main_idx = -1
	_active_func_idx = -1
	_failed_this_level = true
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null and profile_node.has_method("record_level_attempt_failed"):
		profile_node.call("record_level_attempt_failed")
	status_label.text = reason
	status_label.add_theme_color_override("font_color", Color(0.984, 0.443, 0.522, 1.0))
	_refresh_queue_ui()
	_update_controls_state()

func _handle_win(got_stars: int, total_stars: int) -> void:
	_is_running = false
	_active_main_idx = -1
	_active_func_idx = -1

	var used_cmds: int = _total_cmds_used()
	var all_stars: bool = (got_stars >= total_stars)
	var under_par: bool = (used_cmds <= _par_cmds)

	var earned: int = 1
	if all_stars:
		earned = 2
		if under_par:
			earned = 3

	var new_trophies: Array[String] = []
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null and profile_node.has_method("record_level_result"):
		var res_var: Variant = profile_node.call("record_level_result", _level_id, earned, used_cmds, not _failed_this_level)
		if res_var is Dictionary:
			var tr_var: Variant = (res_var as Dictionary).get("new_trophies", [])
			if tr_var is Array:
				for tid: Variant in (tr_var as Array):
					new_trophies.append(str(tid))

	var star_str: String = ""
	for i: int in range(3):
		star_str += "★ " if i < earned else "☆ "
	win_stars_lbl.text = star_str.strip_edges()

	win_title_lbl.text = "TAHAP %d SELESAI!" % _level_id
	var lines: PackedStringArray = PackedStringArray()
	lines.append("• Sampai ke portal sasaran ✓")
	lines.append("• Bintang papan: %d / %d %s" % [got_stars, total_stars, "✓" if all_stars else "✗"])
	lines.append("• Blok digunakan: %d (Par ≤%d) %s" % [used_cmds, _par_cmds, "✓" if under_par else "✗"])
	win_detail_lbl.text = "\n".join(lines)

	if new_trophies.size() > 0:
		var t_names: PackedStringArray = PackedStringArray()
		for tid_s: String in new_trophies:
			var t_info: Dictionary = TrophyData.get_by_id(tid_s)
			t_names.append(str(t_info.get("title", tid_s)))
		win_trophy_lbl.text = "Trofi Baharu: %s!" % ", ".join(t_names)
		win_trophy_lbl.visible = true
	else:
		win_trophy_lbl.visible = false

	var next_id: int = LevelRepository.get_next_level_id(_level_id)
	if next_id > 0:
		win_next_btn.text = "TAHAP SETERUSNYA"
	else:
		win_next_btn.text = "PILIH TAHAP"

	win_overlay.visible = true
	_refresh_queue_ui()
	_update_controls_state()

func _on_win_retry_pressed() -> void:
	_sfx.call("play_sfx", "tap")
	win_overlay.visible = false
	_failed_this_level = false
	_board.call("reset_entities")
	star_hud_label.text = "★ 0/%d" % _stars_orig.size()
	status_label.text = "Ubah suai arahan anda untuk cuba raih 3 bintang!"
	status_label.add_theme_color_override("font_color", Color(0.219608, 0.741176, 0.972549, 1.0))

func _on_win_next_pressed() -> void:
	_sfx.call("play_sfx", "tap")
	var next_id: int = LevelRepository.get_next_level_id(_level_id)
	if next_id > 0:
		var profile_node: Node = get_node_or_null("/root/PlayerProfile")
		if profile_node != null and profile_node.has_method("set_current_level_id"):
			profile_node.call("set_current_level_id", next_id)
		_load_level(next_id)
	else:
		get_tree().change_scene_to_file("res://scenes/level_select.tscn")

func _on_back_pressed() -> void:
	_stop_execution(false)
	get_tree().change_scene_to_file("res://scenes/level_select.tscn")
