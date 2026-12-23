extends Control

const LevelRepository = preload("res://scripts/level_repository.gd")

@onready var back_btn: Button = $SafeArea/VBox/Header/BackButton
@onready var stars_pill_label: Label = $SafeArea/VBox/Header/StarsPill/StarsPillLabel
@onready var summary_count_label: Label = $SafeArea/VBox/SummaryCard/SummaryMargin/SummaryVBox/TopRow/SummaryCountLabel
@onready var summary_pct_label: Label = $SafeArea/VBox/SummaryCard/SummaryMargin/SummaryVBox/TopRow/SummaryPctLabel
@onready var progress_bar: ProgressBar = $SafeArea/VBox/SummaryCard/SummaryMargin/SummaryVBox/ProgressBar
@onready var zones_container: VBoxContainer = $SafeArea/VBox/LevelsScroll/ZonesContainer

func _ready() -> void:
	back_btn.pressed.connect(_on_back_pressed)
	_populate_levels()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()

func _populate_levels() -> void:
	for child: Node in zones_container.get_children():
		child.queue_free()

	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	var zones: Array[Dictionary] = LevelRepository.get_zones()
	var total_lvls: int = LevelRepository.get_total_levels()
	var max_stars: int = total_lvls * 3
	var completed_total: int = 0
	var earned_stars_total: int = 0

	if profile_node != null and profile_node.has_method("get_stat"):
		completed_total = int(profile_node.call("get_stat", "levels_completed"))
		earned_stars_total = int(profile_node.call("get_stat", "total_stars"))

	stars_pill_label.text = "★ %d/%d" % [earned_stars_total, max_stars]
	summary_count_label.text = "%d / %d Tahap Selesai" % [completed_total, total_lvls]
	var pct: int = 0
	if total_lvls > 0:
		pct = int(round((float(completed_total) / float(total_lvls)) * 100.0))
	summary_pct_label.text = "%d%%" % pct
	progress_bar.max_value = float(maxi(1, total_lvls))
	progress_bar.value = float(completed_total)

	for zone_dict: Dictionary in zones:
		var z_id: int = int(zone_dict.get("id", 1))
		var z_title: String = str(zone_dict.get("title", "Zon %d" % z_id))
		var z_sub: String = str(zone_dict.get("subtitle", ""))
		var z_accent: Color = LevelRepository.get_zone_accent(z_id)

		var zone_box: VBoxContainer = VBoxContainer.new()
		zone_box.add_theme_constant_override("separation", 12)

		var header_lbl: Label = Label.new()
		header_lbl.text = z_title
		header_lbl.add_theme_font_size_override("font_size", 32)
		header_lbl.add_theme_color_override("font_color", z_accent)

		var sub_lbl: Label = Label.new()
		sub_lbl.text = z_sub
		sub_lbl.add_theme_font_size_override("font_size", 23)
		sub_lbl.add_theme_color_override("font_color", Color(0.58, 0.64, 0.72, 1.0))

		var grid: GridContainer = GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 18)
		grid.add_theme_constant_override("v_separation", 18)

		var zone_levels: Array[Dictionary] = LevelRepository.get_zone_levels(z_id)
		for lv: Dictionary in zone_levels:
			var lv_id: int = int(lv.get("id", 1))
			var lv_title: String = str(lv.get("title", "Tahap %d" % lv_id))
			var lv_par: int = int(lv.get("par", 10))
			var allow_fn: bool = bool(lv.get("allow_func", false))

			var unlocked: bool = (lv_id == 1)
			var stars: int = 0
			var best_cmds: int = 0
			var completed: bool = false

			if profile_node != null:
				if profile_node.has_method("is_level_unlocked"):
					unlocked = bool(profile_node.call("is_level_unlocked", lv_id))
				if profile_node.has_method("get_level_progress"):
					var p_var: Variant = profile_node.call("get_level_progress", lv_id)
					if p_var is Dictionary:
						var p: Dictionary = p_var as Dictionary
						completed = bool(p.get("completed", false))
						stars = int(p.get("stars", 0))
						best_cmds = int(p.get("best_cmds", 0))

			var card: PanelContainer = PanelContainer.new()
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			card.custom_minimum_size = Vector2(0, 196)

			var sb: StyleBoxFlat = StyleBoxFlat.new()
			sb.set_corner_radius_all(22)
			if unlocked:
				sb.bg_color = Color(0.105, 0.149, 0.231, 1.0)
				sb.border_color = z_accent if completed else Color(0.28, 0.35, 0.45, 0.95)
				sb.set_border_width_all(3 if completed else 2)
			else:
				sb.bg_color = Color(0.075, 0.102, 0.155, 1.0)
				sb.border_color = Color(0.20, 0.24, 0.31, 0.7)
				sb.set_border_width_all(2)
			card.add_theme_stylebox_override("panel", sb)

			var btn: Button = Button.new()
			btn.flat = true
			btn.disabled = not unlocked
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
			if unlocked:
				btn.pressed.connect(_on_level_pressed.bind(lv_id))

			var margin: MarginContainer = MarginContainer.new()
			margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
			margin.set_anchors_preset(Control.PRESET_FULL_RECT)
			margin.add_theme_constant_override("margin_left", 20)
			margin.add_theme_constant_override("margin_top", 16)
			margin.add_theme_constant_override("margin_right", 20)
			margin.add_theme_constant_override("margin_bottom", 14)

			var col: VBoxContainer = VBoxContainer.new()
			col.mouse_filter = Control.MOUSE_FILTER_IGNORE
			col.alignment = BoxContainer.ALIGNMENT_CENTER
			col.add_theme_constant_override("separation", 8)

			var top_row: HBoxContainer = HBoxContainer.new()
			top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE

			var num_lbl: Label = Label.new()
			num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			num_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			num_lbl.text = "TAHAP %d" % lv_id
			num_lbl.add_theme_font_size_override("font_size", 22)
			num_lbl.add_theme_color_override("font_color", z_accent if unlocked else Color(0.45, 0.50, 0.58, 1.0))

			var tag_lbl: Label = Label.new()
			tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tag_lbl.text = "P1" if allow_fn else ("PAR %d" % lv_par)
			tag_lbl.add_theme_font_size_override("font_size", 20)
			tag_lbl.add_theme_color_override("font_color", Color(0.65, 0.55, 0.98, 1.0) if allow_fn else Color(0.58, 0.64, 0.72, 1.0))

			top_row.add_child(num_lbl)
			top_row.add_child(tag_lbl)

			var title_lbl: Label = Label.new()
			title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			title_lbl.text = lv_title
			title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			title_lbl.add_theme_font_size_override("font_size", 27)
			title_lbl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0) if unlocked else Color(0.48, 0.54, 0.62, 1.0))

			var stars_lbl: Label = Label.new()
			stars_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if not unlocked:
				stars_lbl.text = "BERKUNCI"
				stars_lbl.add_theme_color_override("font_color", Color(0.45, 0.50, 0.58, 1.0))
				stars_lbl.add_theme_font_size_override("font_size", 22)
			else:
				var star_txt: String = ""
				for si: int in range(3):
					star_txt += "★ " if si < stars else "☆ "
				stars_lbl.text = star_txt.strip_edges()
				stars_lbl.add_theme_color_override("font_color", Color(0.984, 0.749, 0.141, 1.0) if stars > 0 else Color(0.50, 0.56, 0.65, 1.0))
				stars_lbl.add_theme_font_size_override("font_size", 28)

			var meta_lbl: Label = Label.new()
			meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if completed and best_cmds > 0:
				meta_lbl.text = "Rekod: %d blok (Par %d)" % [best_cmds, lv_par]
			elif unlocked:
				meta_lbl.text = "Par: ≤%d blok" % lv_par
			else:
				meta_lbl.text = "Habiskan Tahap %d" % (lv_id - 1)
			meta_lbl.add_theme_font_size_override("font_size", 20)
			meta_lbl.add_theme_color_override("font_color", Color(0.58, 0.64, 0.72, 1.0))

			col.add_child(top_row)
			col.add_child(title_lbl)
			col.add_child(stars_lbl)
			col.add_child(meta_lbl)
			margin.add_child(col)
			btn.add_child(margin)
			card.add_child(btn)
			grid.add_child(card)

		zone_box.add_child(header_lbl)
		zone_box.add_child(sub_lbl)
		zone_box.add_child(grid)
		zones_container.add_child(zone_box)

func _on_level_pressed(level_id: int) -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null and profile_node.has_method("set_current_level_id"):
		profile_node.call("set_current_level_id", level_id)
	get_tree().change_scene_to_file("res://scenes/game_screen.tscn")

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
