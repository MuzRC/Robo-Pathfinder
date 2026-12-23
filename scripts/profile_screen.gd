extends Control

const AvatarData = preload("res://scripts/avatar_data.gd")
const TrophyData = preload("res://scripts/trophy_data.gd")

@onready var back_btn: Button = $SafeArea/VBox/Header/BackButton
@onready var preview_frame: PanelContainer = $SafeArea/VBox/PreviewCard/PreviewMargin/PreviewRow/AvatarFrame
@onready var preview_tex: TextureRect = $SafeArea/VBox/PreviewCard/PreviewMargin/PreviewRow/AvatarFrame/PreviewAvatarTex
@onready var preview_name_label: Label = $SafeArea/VBox/PreviewCard/PreviewMargin/PreviewRow/InfoBox/CurrentNameLabel
@onready var preview_avatar_label: Label = $SafeArea/VBox/PreviewCard/PreviewMargin/PreviewRow/InfoBox/CurrentAvatarLabel
@onready var preview_trophy_label: Label = $SafeArea/VBox/PreviewCard/PreviewMargin/PreviewRow/InfoBox/TrophyCountLabel

@onready var name_input: LineEdit = $SafeArea/VBox/NameCard/NameMargin/NameVBox/InputRow/NameInput
@onready var save_name_btn: Button = $SafeArea/VBox/NameCard/NameMargin/NameVBox/InputRow/SaveNameButton
@onready var feedback_label: Label = $SafeArea/VBox/FeedbackLabel
@onready var avatar_grid: GridContainer = $SafeArea/VBox/AvatarScroll/AvatarGrid
@onready var switch_account_btn: Button = $SafeArea/VBox/BottomActions/SwitchAccountButton
@onready var open_trophy_btn: Button = $SafeArea/VBox/BottomActions/OpenTrophyButton

var _selected_avatar: String = "cyber_bot"
var _avatar_cards: Dictionary = {}

func _ready() -> void:
	back_btn.pressed.connect(_on_back_pressed)
	save_name_btn.pressed.connect(_on_save_name_pressed)
	name_input.text_submitted.connect(_on_name_submitted)
	switch_account_btn.pressed.connect(_on_switch_account_pressed)
	open_trophy_btn.pressed.connect(_on_open_trophy_pressed)

	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null:
		name_input.text = str(profile_node.get("player_name"))
		_selected_avatar = str(profile_node.get("avatar_id"))
		if profile_node.has_signal("profile_changed"):
			profile_node.connect("profile_changed", _on_external_profile_changed)
	else:
		name_input.text = "Juruterbang Robo"

	_build_avatar_grid()
	_refresh_preview()

func _on_external_profile_changed() -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null:
		name_input.text = str(profile_node.get("player_name"))
	_refresh_preview()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()

func _build_avatar_grid() -> void:
	for child: Node in avatar_grid.get_children():
		child.queue_free()
	_avatar_cards.clear()

	var avatars: Array[Dictionary] = AvatarData.get_all()
	for item: Dictionary in avatars:
		var a_id: String = str(item.get("id", ""))
		var a_name: String = str(item.get("name", ""))
		var accent: Color = Color.from_string(str(item.get("accent", "#38bdf8")), Color(0.22, 0.74, 0.97, 1.0))

		var card_panel: PanelContainer = PanelContainer.new()
		card_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card_panel.custom_minimum_size = Vector2(0, 260)

		var inner_btn: Button = Button.new()
		inner_btn.flat = true
		inner_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		inner_btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		inner_btn.pressed.connect(_on_avatar_selected.bind(a_id))

		var margin: MarginContainer = MarginContainer.new()
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 16)
		margin.add_theme_constant_override("margin_top", 16)
		margin.add_theme_constant_override("margin_right", 16)
		margin.add_theme_constant_override("margin_bottom", 14)

		var col: VBoxContainer = VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 10)

		var tex_rect: TextureRect = TextureRect.new()
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tex_rect.custom_minimum_size = Vector2(138, 138)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tex_rect.texture = AvatarData.get_texture(a_id)

		var title_lbl: Label = Label.new()
		title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_lbl.text = a_name
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_lbl.add_theme_font_size_override("font_size", 28)
		title_lbl.add_theme_color_override("font_color", Color(0.95, 0.97, 0.99, 1.0))

		var badge_lbl: Label = Label.new()
		badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge_lbl.text = "DIPILIH"
		badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge_lbl.add_theme_font_size_override("font_size", 22)
		badge_lbl.add_theme_color_override("font_color", accent)

		col.add_child(tex_rect)
		col.add_child(title_lbl)
		col.add_child(badge_lbl)
		margin.add_child(col)
		inner_btn.add_child(margin)
		card_panel.add_child(inner_btn)
		avatar_grid.add_child(card_panel)

		_avatar_cards[a_id] = {
			"panel": card_panel,
			"badge": badge_lbl,
			"accent": accent
		}

func _refresh_preview() -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	var p_name: String = name_input.text.strip_edges()
	var t_count: int = 0
	var t_total: int = TrophyData.get_total_count()
	var acc_count: int = 1

	if profile_node != null:
		p_name = str(profile_node.get("player_name"))
		_selected_avatar = str(profile_node.get("avatar_id"))
		if profile_node.has_method("get_unlocked_count"):
			t_count = int(profile_node.call("get_unlocked_count"))
		if profile_node.has_method("get_account_count"):
			acc_count = int(profile_node.call("get_account_count"))

	var current_data: Dictionary = AvatarData.get_by_id(_selected_avatar)
	var accent: Color = AvatarData.get_accent_color(_selected_avatar)

	preview_name_label.text = p_name
	preview_avatar_label.text = "Avatar: %s" % str(current_data.get("name", "Cyber Bot"))
	preview_trophy_label.text = "Trofi: %d/%d • %d Akaun" % [t_count, t_total, acc_count]
	switch_account_btn.text = "TUKAR AKAUN (%d)" % acc_count
	preview_tex.texture = AvatarData.get_texture(_selected_avatar)

	var p_style: StyleBoxFlat = StyleBoxFlat.new()
	p_style.bg_color = Color(0.117647, 0.160784, 0.231373, 1.0)
	p_style.border_color = accent
	p_style.set_border_width_all(4)
	p_style.set_corner_radius_all(26)
	preview_frame.add_theme_stylebox_override("panel", p_style)

	for key_var: Variant in _avatar_cards.keys():
		var k: String = str(key_var)
		var entry: Dictionary = _avatar_cards[k] as Dictionary
		var card_panel: PanelContainer = entry["panel"] as PanelContainer
		var badge_lbl: Label = entry["badge"] as Label
		var card_accent: Color = entry["accent"] as Color
		var is_selected: bool = (k == _selected_avatar)

		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.set_corner_radius_all(22)
		if is_selected:
			sb.bg_color = Color(0.117647, 0.180392, 0.282353, 1.0)
			sb.border_color = card_accent
			sb.set_border_width_all(4)
			badge_lbl.text = "✓ DIPILIH"
			badge_lbl.add_theme_color_override("font_color", card_accent)
		else:
			sb.bg_color = Color(0.0901961, 0.12549, 0.196078, 1.0)
			sb.border_color = Color(0.243137, 0.298039, 0.376471, 0.85)
			sb.set_border_width_all(2)
			badge_lbl.text = "Tekan untuk pilih"
			badge_lbl.add_theme_color_override("font_color", Color(0.545098, 0.607843, 0.690196, 1.0))
		card_panel.add_theme_stylebox_override("panel", sb)

func _on_name_submitted(_text: String) -> void:
	_on_save_name_pressed()

func _on_save_name_pressed() -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node == null:
		return
	var res_var: Variant = profile_node.call("set_player_name", name_input.text)
	if res_var is Dictionary:
		var res: Dictionary = res_var as Dictionary
		var ok: bool = bool(res.get("ok", false))
		var msg: String = str(res.get("message", ""))
		if ok:
			name_input.text = str(profile_node.get("player_name"))
			var unlocked_var: Variant = res.get("unlocked", [])
			if unlocked_var is Array and (unlocked_var as Array).size() > 0:
				var first_id: String = str((unlocked_var as Array)[0])
				var t_info: Dictionary = TrophyData.get_by_id(first_id)
				feedback_label.text = "%s • Trofi dibuka: %s!" % [msg, str(t_info.get("title", first_id))]
				feedback_label.add_theme_color_override("font_color", Color(0.984314, 0.74902, 0.141176, 1.0))
			else:
				feedback_label.text = msg
				feedback_label.add_theme_color_override("font_color", Color(0.203922, 0.827451, 0.6, 1.0))
		else:
			feedback_label.text = msg
			feedback_label.add_theme_color_override("font_color", Color(0.984314, 0.443137, 0.521569, 1.0))
	_refresh_preview()

func _on_avatar_selected(avatar_id: String) -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node == null:
		return
	var unlocked_var: Variant = profile_node.call("set_avatar", avatar_id)
	var item: Dictionary = AvatarData.get_by_id(avatar_id)
	if unlocked_var is Array and (unlocked_var as Array).size() > 0:
		var first_id: String = str((unlocked_var as Array)[0])
		var t_info: Dictionary = TrophyData.get_by_id(first_id)
		feedback_label.text = "Avatar ditukar ke %s • Trofi dibuka: %s!" % [str(item.get("name", "")), str(t_info.get("title", first_id))]
		feedback_label.add_theme_color_override("font_color", Color(0.984314, 0.74902, 0.141176, 1.0))
	else:
		feedback_label.text = "Avatar ditukar kepada %s!" % str(item.get("name", ""))
		feedback_label.add_theme_color_override("font_color", Color(0.219608, 0.741176, 0.972549, 1.0))
	_refresh_preview()

func _on_switch_account_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/account_screen.tscn")

func _on_open_trophy_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/trophy_room.tscn")

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
