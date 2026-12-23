extends Control

const TrophyData = preload("res://scripts/trophy_data.gd")

@onready var back_btn: Button = $SafeArea/VBox/Header/BackButton
@onready var summary_count_label: Label = $SafeArea/VBox/SummaryCard/SummaryMargin/SummaryVBox/TopRow/CountLabel
@onready var summary_percent_label: Label = $SafeArea/VBox/SummaryCard/SummaryMargin/SummaryVBox/TopRow/PercentLabel
@onready var progress_bar: ProgressBar = $SafeArea/VBox/SummaryCard/SummaryMargin/SummaryVBox/CollectionBar
@onready var toast_label: Label = $SafeArea/VBox/ToastLabel

@onready var filter_all_btn: Button = $SafeArea/VBox/FilterRow/AllButton
@onready var filter_unlocked_btn: Button = $SafeArea/VBox/FilterRow/UnlockedButton
@onready var filter_locked_btn: Button = $SafeArea/VBox/FilterRow/LockedButton
@onready var trophy_grid: GridContainer = $SafeArea/VBox/TrophyScroll/TrophyGrid

@onready var detail_overlay: ColorRect = $DetailOverlay
@onready var detail_icon: TextureRect = $DetailOverlay/DetailCard/DetailMargin/DetailVBox/DetailIcon
@onready var detail_title: Label = $DetailOverlay/DetailCard/DetailMargin/DetailVBox/DetailTitle
@onready var detail_tier: Label = $DetailOverlay/DetailCard/DetailMargin/DetailVBox/DetailTier
@onready var detail_desc: Label = $DetailOverlay/DetailCard/DetailMargin/DetailVBox/DetailDesc
@onready var detail_status: Label = $DetailOverlay/DetailCard/DetailMargin/DetailVBox/DetailStatus
@onready var detail_close_btn: Button = $DetailOverlay/DetailCard/DetailMargin/DetailVBox/CloseDetailButton

var _current_filter: String = "all"

func _ready() -> void:
	back_btn.pressed.connect(_on_back_pressed)
	filter_all_btn.pressed.connect(_on_filter_changed.bind("all"))
	filter_unlocked_btn.pressed.connect(_on_filter_changed.bind("unlocked"))
	filter_locked_btn.pressed.connect(_on_filter_changed.bind("locked"))
	detail_close_btn.pressed.connect(_on_close_detail)
	detail_overlay.visible = false

	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null and profile_node.has_method("register_trophy_room_visit"):
		var unlocked_var: Variant = profile_node.call("register_trophy_room_visit")
		if unlocked_var is Array and (unlocked_var as Array).size() > 0:
			var first_id: String = str((unlocked_var as Array)[0])
			var t_info: Dictionary = TrophyData.get_by_id(first_id)
			toast_label.text = "Trofi Baharu Dibuka: %s!" % str(t_info.get("title", first_id))
			toast_label.visible = true
		else:
			toast_label.visible = false
	else:
		toast_label.visible = false

	_update_filter_buttons()
	_refresh_summary()
	_populate_grid()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if detail_overlay.visible:
			_on_close_detail()
		else:
			_on_back_pressed()

func _on_filter_changed(mode: String) -> void:
	_current_filter = mode
	_update_filter_buttons()
	_populate_grid()

func _update_filter_buttons() -> void:
	_style_tab(filter_all_btn, _current_filter == "all")
	_style_tab(filter_unlocked_btn, _current_filter == "unlocked")
	_style_tab(filter_locked_btn, _current_filter == "locked")

func _style_tab(btn: Button, active: bool) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.set_corner_radius_all(16)
	if active:
		sb.bg_color = Color(0.984314, 0.74902, 0.141176, 1.0)
		sb.set_border_width_all(0)
		btn.add_theme_color_override("font_color", Color(0.0588235, 0.0901961, 0.164706, 1.0))
	else:
		sb.bg_color = Color(0.117647, 0.160784, 0.231373, 1.0)
		sb.border_color = Color(0.278431, 0.333333, 0.411765, 1.0)
		sb.set_border_width_all(2)
		btn.add_theme_color_override("font_color", Color(0.811765, 0.858824, 0.921569, 1.0))
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)

func _refresh_summary() -> void:
	var total: int = TrophyData.get_total_count()
	var unlocked_count: int = 0
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null and profile_node.has_method("get_unlocked_count"):
		unlocked_count = int(profile_node.call("get_unlocked_count"))

	var pct: int = 0
	if total > 0:
		pct = int(round((float(unlocked_count) / float(total)) * 100.0))

	summary_count_label.text = "%d / %d Trofi Dibuka" % [unlocked_count, total]
	summary_percent_label.text = "%d%%" % pct
	progress_bar.max_value = float(total)
	progress_bar.value = float(unlocked_count)

func _populate_grid() -> void:
	for child: Node in trophy_grid.get_children():
		child.queue_free()

	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	var list: Array[Dictionary] = TrophyData.get_all()
	var shown: int = 0

	for item: Dictionary in list:
		var t_id: String = str(item.get("id", ""))
		var unlocked: bool = false
		if profile_node != null and profile_node.has_method("is_trophy_unlocked"):
			unlocked = bool(profile_node.call("is_trophy_unlocked", t_id))

		if _current_filter == "unlocked" and not unlocked:
			continue
		if _current_filter == "locked" and unlocked:
			continue

		shown += 1
		var tier: String = str(item.get("tier", "GANGSA"))
		var tier_col: Color = TrophyData.get_tier_color(tier)

		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.custom_minimum_size = Vector2(0, 310)

		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.set_corner_radius_all(22)
		if unlocked:
			sb.bg_color = Color(0.117647, 0.160784, 0.243137, 1.0)
			sb.border_color = tier_col
			sb.set_border_width_all(3)
		else:
			sb.bg_color = Color(0.0823529, 0.113725, 0.172549, 1.0)
			sb.border_color = Color(0.215686, 0.262745, 0.341176, 0.85)
			sb.set_border_width_all(2)
		card.add_theme_stylebox_override("panel", sb)

		var btn: Button = Button.new()
		btn.flat = true
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_trophy_clicked.bind(t_id))

		var margin: MarginContainer = MarginContainer.new()
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 16)
		margin.add_theme_constant_override("margin_top", 18)
		margin.add_theme_constant_override("margin_right", 16)
		margin.add_theme_constant_override("margin_bottom", 16)

		var col: VBoxContainer = VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 10)

		var icon_rect: TextureRect = TextureRect.new()
		icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon_rect.custom_minimum_size = Vector2(120, 120)
		icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		icon_rect.texture = TrophyData.get_trophy_texture(tier, unlocked)

		var tier_lbl: Label = Label.new()
		tier_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tier_lbl.text = tier
		tier_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tier_lbl.add_theme_font_size_override("font_size", 20)
		tier_lbl.add_theme_color_override("font_color", tier_col if unlocked else Color(0.45, 0.51, 0.6, 1.0))

		var title_lbl: Label = Label.new()
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_lbl.text = str(item.get("title", ""))
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title_lbl.add_theme_font_size_override("font_size", 27)
		title_lbl.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0, 1.0) if unlocked else Color(0.6, 0.66, 0.75, 1.0))

		var status_lbl: Label = Label.new()
		status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_lbl.text = "✓ DIBUKA" if unlocked else "BERKUNCI"
		status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status_lbl.add_theme_font_size_override("font_size", 22)
		status_lbl.add_theme_color_override("font_color", Color(0.203922, 0.827451, 0.6, 1.0) if unlocked else Color(0.45, 0.51, 0.6, 1.0))

		col.add_child(icon_rect)
		col.add_child(tier_lbl)
		col.add_child(title_lbl)
		col.add_child(status_lbl)
		margin.add_child(col)
		btn.add_child(margin)
		card.add_child(btn)
		trophy_grid.add_child(card)

	if shown == 0:
		var empty_lbl: Label = Label.new()
		empty_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		empty_lbl.text = "Tiada trofi dalam kategori ini lagi."
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", 28)
		empty_lbl.add_theme_color_override("font_color", Color(0.580392, 0.639216, 0.721569, 1.0))
		trophy_grid.add_child(empty_lbl)

func _on_trophy_clicked(trophy_id: String) -> void:
	var item: Dictionary = TrophyData.get_by_id(trophy_id)
	if item.is_empty():
		return
	var tier: String = str(item.get("tier", "GANGSA"))
	var unlocked: bool = false
	var date_str: String = ""
	var current_val: int = 0
	var target_val: int = int(item.get("target_value", 1))
	var target_key: String = str(item.get("target_key", ""))

	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null:
		if profile_node.has_method("is_trophy_unlocked"):
			unlocked = bool(profile_node.call("is_trophy_unlocked", trophy_id))
		if profile_node.has_method("get_trophy_unlock_date"):
			date_str = str(profile_node.call("get_trophy_unlock_date", trophy_id))
		if profile_node.has_method("get_stat"):
			current_val = int(profile_node.call("get_stat", target_key))

	detail_icon.texture = TrophyData.get_trophy_texture(tier, unlocked)
	detail_title.text = str(item.get("title", ""))
	detail_tier.text = "%s • %s" % [tier, str(item.get("category", "Umum"))]
	detail_tier.add_theme_color_override("font_color", TrophyData.get_tier_color(tier) if unlocked else Color(0.58, 0.64, 0.72, 1.0))
	detail_desc.text = str(item.get("desc", ""))

	if unlocked:
		detail_status.text = "Status: Dibuka (%s)" % (date_str if date_str != "" else "Rekod disimpan")
		detail_status.add_theme_color_override("font_color", Color(0.203922, 0.827451, 0.6, 1.0))
	else:
		var clamped: int = current_val if current_val < target_val else target_val
		detail_status.text = "Status: Berkunci • Kemajuan %d / %d" % [clamped, target_val]
		detail_status.add_theme_color_override("font_color", Color(0.984314, 0.74902, 0.141176, 1.0))

	detail_overlay.visible = true

func _on_close_detail() -> void:
	detail_overlay.visible = false

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
