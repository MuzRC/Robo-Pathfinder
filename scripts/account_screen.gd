extends Control

const AvatarData = preload("res://scripts/avatar_data.gd")
const TrophyData = preload("res://scripts/trophy_data.gd")

const MAX_ACCOUNTS_FALLBACK: int = 8

@onready var back_btn: Button = $SafeArea/VBox/Header/BackButton
@onready var count_pill_label: Label = $SafeArea/VBox/Header/CountPill/CountLabel
@onready var active_avatar_frame: PanelContainer = $SafeArea/VBox/ActiveCard/ActiveMargin/ActiveRow/ActiveAvatarFrame
@onready var active_avatar_tex: TextureRect = $SafeArea/VBox/ActiveCard/ActiveMargin/ActiveRow/ActiveAvatarFrame/ActiveAvatarTex
@onready var active_name_label: Label = $SafeArea/VBox/ActiveCard/ActiveMargin/ActiveRow/ActiveInfo/ActiveNameLabel
@onready var active_meta_label: Label = $SafeArea/VBox/ActiveCard/ActiveMargin/ActiveRow/ActiveInfo/ActiveMetaLabel

@onready var create_btn: Button = $SafeArea/VBox/CreateAccountButton
@onready var feedback_label: Label = $SafeArea/VBox/FeedbackLabel
@onready var accounts_list: VBoxContainer = $SafeArea/VBox/AccountsScroll/AccountsList

@onready var create_overlay: ColorRect = $CreateOverlay
@onready var new_name_input: LineEdit = $CreateOverlay/CreateCard/CreateMargin/CreateVBox/NewNameInput
@onready var picker_grid: GridContainer = $CreateOverlay/CreateCard/CreateMargin/CreateVBox/PickerGrid
@onready var create_error_label: Label = $CreateOverlay/CreateCard/CreateMargin/CreateVBox/CreateErrorLabel
@onready var cancel_create_btn: Button = $CreateOverlay/CreateCard/CreateMargin/CreateVBox/CreateBtnRow/CancelCreateButton
@onready var confirm_create_btn: Button = $CreateOverlay/CreateCard/CreateMargin/CreateVBox/CreateBtnRow/ConfirmCreateButton

@onready var delete_overlay: ColorRect = $DeleteOverlay
@onready var delete_avatar_tex: TextureRect = $DeleteOverlay/DeleteCard/DeleteMargin/DeleteVBox/DeleteAvatarTex
@onready var delete_name_label: Label = $DeleteOverlay/DeleteCard/DeleteMargin/DeleteVBox/DeleteNameLabel
@onready var cancel_delete_btn: Button = $DeleteOverlay/DeleteCard/DeleteMargin/DeleteVBox/DeleteBtnRow/CancelDeleteButton
@onready var confirm_delete_btn: Button = $DeleteOverlay/DeleteCard/DeleteMargin/DeleteVBox/DeleteBtnRow/ConfirmDeleteButton

var _selected_new_avatar: String = "cyber_bot"
var _picker_panels: Dictionary = {}
var _pending_delete_id: String = ""

func _ready() -> void:
	back_btn.pressed.connect(_on_back_pressed)
	create_btn.pressed.connect(_on_open_create_modal)
	cancel_create_btn.pressed.connect(_on_close_create_modal)
	confirm_create_btn.pressed.connect(_on_confirm_create)
	new_name_input.text_submitted.connect(_on_new_name_submitted)

	cancel_delete_btn.pressed.connect(_on_close_delete_modal)
	confirm_delete_btn.pressed.connect(_on_confirm_delete)

	create_overlay.visible = false
	delete_overlay.visible = false

	_build_avatar_picker()

	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null and profile_node.has_signal("accounts_changed"):
		profile_node.connect("accounts_changed", _refresh_all)

	_refresh_all()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if create_overlay.visible:
			_on_close_create_modal()
		elif delete_overlay.visible:
			_on_close_delete_modal()
		else:
			_on_back_pressed()

func _get_max_accounts() -> int:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null:
		var val: Variant = profile_node.get("MAX_ACCOUNTS")
		if val != null:
			return int(val)
	return MAX_ACCOUNTS_FALLBACK

func _refresh_all() -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	var max_acc: int = _get_max_accounts()
	var total_trophies: int = TrophyData.get_total_count()
	var accounts: Array[Dictionary] = []

	if profile_node != null and profile_node.has_method("get_accounts"):
		var raw_list: Variant = profile_node.call("get_accounts")
		if raw_list is Array:
			for entry_var: Variant in (raw_list as Array):
				if entry_var is Dictionary:
					accounts.append(entry_var as Dictionary)

	var acc_count: int = accounts.size()
	count_pill_label.text = "%d / %d" % [acc_count, max_acc]

	if acc_count >= max_acc:
		create_btn.disabled = true
		create_btn.text = "HAD MAKSIMUM AKAUN (%d/%d)" % [acc_count, max_acc]
	else:
		create_btn.disabled = false
		create_btn.text = "+ TAMBAH AKAUN BAHARU"

	for entry: Dictionary in accounts:
		if bool(entry.get("is_active", false)):
			var a_id: String = str(entry.get("avatar_id", "cyber_bot"))
			var a_name: String = str(entry.get("player_name", "Juruterbang Robo"))
			var t_count: int = int(entry.get("unlocked_count", 0))
			var lvl_done: int = int(entry.get("levels_completed", 0))
			var accent: Color = AvatarData.get_accent_color(a_id)
			active_name_label.text = a_name
			active_meta_label.text = "Trofi %d/%d • Tahap %d" % [t_count, total_trophies, lvl_done]
			active_avatar_tex.texture = AvatarData.get_texture(a_id)
			_apply_frame_style(active_avatar_frame, accent, 20, 4)
			break

	_populate_accounts_list(accounts, total_trophies)

func _populate_accounts_list(accounts: Array[Dictionary], total_trophies: int) -> void:
	for child: Node in accounts_list.get_children():
		child.queue_free()

	var can_delete: bool = accounts.size() > 1

	for entry: Dictionary in accounts:
		var acc_id: String = str(entry.get("id", ""))
		var p_name: String = str(entry.get("player_name", "Juruterbang Robo"))
		var av_id: String = str(entry.get("avatar_id", "cyber_bot"))
		var t_count: int = int(entry.get("unlocked_count", 0))
		var lvl_done: int = int(entry.get("levels_completed", 0))
		var is_active: bool = bool(entry.get("is_active", false))
		var av_info: Dictionary = AvatarData.get_by_id(av_id)
		var av_label: String = str(av_info.get("name", "Cyber Bot"))
		var accent: Color = AvatarData.get_accent_color(av_id)

		var card: PanelContainer = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var card_sb: StyleBoxFlat = StyleBoxFlat.new()
		card_sb.set_corner_radius_all(22)
		if is_active:
			card_sb.bg_color = Color(0.105882, 0.168627, 0.270588, 1.0)
			card_sb.border_color = accent
			card_sb.set_border_width_all(3)
		else:
			card_sb.bg_color = Color(0.0901961, 0.12549, 0.196078, 1.0)
			card_sb.border_color = Color(0.243137, 0.298039, 0.376471, 0.9)
			card_sb.set_border_width_all(2)
		card.add_theme_stylebox_override("panel", card_sb)

		var margin: MarginContainer = MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 22)
		margin.add_theme_constant_override("margin_top", 20)
		margin.add_theme_constant_override("margin_right", 22)
		margin.add_theme_constant_override("margin_bottom", 20)

		var outer_vbox: VBoxContainer = VBoxContainer.new()
		outer_vbox.add_theme_constant_override("separation", 16)

		var top_row: HBoxContainer = HBoxContainer.new()
		top_row.add_theme_constant_override("separation", 20)

		var av_frame: PanelContainer = PanelContainer.new()
		av_frame.custom_minimum_size = Vector2(96, 96)
		_apply_frame_style(av_frame, accent, 18, 3)

		var av_tex: TextureRect = TextureRect.new()
		av_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		av_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		av_tex.texture = AvatarData.get_texture(av_id)
		av_frame.add_child(av_tex)

		var info_col: VBoxContainer = VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_col.alignment = BoxContainer.ALIGNMENT_CENTER
		info_col.add_theme_constant_override("separation", 6)

		var name_lbl: Label = Label.new()
		name_lbl.text = p_name
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_lbl.add_theme_font_size_override("font_size", 32)
		name_lbl.add_theme_color_override("font_color", Color(0.972549, 0.980392, 0.988235, 1.0))

		var meta_lbl: Label = Label.new()
		meta_lbl.text = "%s • Trofi %d/%d • Tahap %d" % [av_label, t_count, total_trophies, lvl_done]
		meta_lbl.add_theme_font_size_override("font_size", 23)
		meta_lbl.add_theme_color_override("font_color", Color(0.60, 0.67, 0.76, 1.0))

		info_col.add_child(name_lbl)
		info_col.add_child(meta_lbl)

		top_row.add_child(av_frame)
		top_row.add_child(info_col)

		if is_active:
			var pill: PanelContainer = PanelContainer.new()
			pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var pill_sb: StyleBoxFlat = StyleBoxFlat.new()
			pill_sb.bg_color = Color(0.06, 0.25, 0.20, 1.0)
			pill_sb.border_color = Color(0.203922, 0.827451, 0.6, 0.85)
			pill_sb.set_border_width_all(2)
			pill_sb.set_corner_radius_all(14)
			pill_sb.content_margin_left = 16.0
			pill_sb.content_margin_right = 16.0
			pill_sb.content_margin_top = 8.0
			pill_sb.content_margin_bottom = 8.0
			pill.add_theme_stylebox_override("panel", pill_sb)

			var pill_lbl: Label = Label.new()
			pill_lbl.text = "AKTIF"
			pill_lbl.add_theme_font_size_override("font_size", 22)
			pill_lbl.add_theme_color_override("font_color", Color(0.203922, 0.827451, 0.6, 1.0))
			pill.add_child(pill_lbl)
			top_row.add_child(pill)

		var btn_row: HBoxContainer = HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 14)

		if is_active:
			var edit_btn: Button = _make_action_button("EDIT PROFIL", Color(0.117647, 0.160784, 0.231373, 1.0), accent, Color(0.95, 0.97, 1.0, 1.0), 2)
			edit_btn.pressed.connect(_on_edit_active_pressed)
			btn_row.add_child(edit_btn)
		else:
			var use_btn: Button = _make_action_button("GUNA AKAUN", Color(0.054902, 0.647059, 0.913725, 1.0), Color(0.054902, 0.647059, 0.913725, 1.0), Color(1, 1, 1, 1), 0)
			use_btn.pressed.connect(_on_switch_account_pressed.bind(acc_id))
			btn_row.add_child(use_btn)

		var del_btn: Button = _make_action_button(
			"PADAM",
			Color(0.180392, 0.0901961, 0.109804, 1.0) if can_delete else Color(0.11, 0.13, 0.18, 1.0),
			Color(0.882353, 0.113725, 0.282353, 0.7) if can_delete else Color(0.25, 0.29, 0.36, 0.6),
			Color(0.984314, 0.443137, 0.521569, 1.0) if can_delete else Color(0.45, 0.50, 0.58, 1.0),
			2
		)
		del_btn.size_flags_horizontal = Control.SIZE_FILL
		del_btn.custom_minimum_size = Vector2(180, 0)
		del_btn.disabled = not can_delete
		del_btn.pressed.connect(_on_open_delete_modal.bind(acc_id, p_name, av_id))
		btn_row.add_child(del_btn)

		outer_vbox.add_child(top_row)
		outer_vbox.add_child(btn_row)
		margin.add_child(outer_vbox)
		card.add_child(margin)
		accounts_list.add_child(card)

func _make_action_button(text_val: String, bg: Color, border: Color, font_col: Color, border_w: int) -> Button:
	var btn: Button = Button.new()
	btn.text = text_val
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(16)
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 14.0
	sb.content_margin_left = 18.0
	sb.content_margin_right = 18.0
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_stylebox_override("disabled", sb)
	btn.add_theme_color_override("font_color", font_col)
	btn.add_theme_color_override("font_disabled_color", font_col)
	btn.add_theme_font_size_override("font_size", 25)
	return btn

func _apply_frame_style(panel: PanelContainer, border_col: Color, radius: int, width: int) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.117647, 0.160784, 0.231373, 1.0)
	sb.border_color = border_col
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(radius)
	panel.add_theme_stylebox_override("panel", sb)

func _build_avatar_picker() -> void:
	for child: Node in picker_grid.get_children():
		child.queue_free()
	_picker_panels.clear()

	var avatars: Array[Dictionary] = AvatarData.get_all()
	for item: Dictionary in avatars:
		var a_id: String = str(item.get("id", "cyber_bot"))
		var a_name: String = str(item.get("name", "Bot"))
		var accent: Color = AvatarData.get_accent_color(a_id)

		var tile: PanelContainer = PanelContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.custom_minimum_size = Vector2(0, 166)

		var btn: Button = Button.new()
		btn.flat = true
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(_on_picker_avatar_selected.bind(a_id))

		var margin: MarginContainer = MarginContainer.new()
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_top", 10)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_bottom", 8)

		var col: VBoxContainer = VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 6)

		var tex_rect: TextureRect = TextureRect.new()
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tex_rect.custom_minimum_size = Vector2(96, 96)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		tex_rect.texture = AvatarData.get_texture(a_id)

		var lbl: Label = Label.new()
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.text = a_name
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.add_theme_font_size_override("font_size", 18)
		lbl.add_theme_color_override("font_color", Color(0.92, 0.95, 0.98, 1.0))

		col.add_child(tex_rect)
		col.add_child(lbl)
		margin.add_child(col)
		btn.add_child(margin)
		tile.add_child(btn)
		picker_grid.add_child(tile)

		_picker_panels[a_id] = {"panel": tile, "accent": accent}

	_refresh_picker_highlight()

func _refresh_picker_highlight() -> void:
	for k_var: Variant in _picker_panels.keys():
		var k: String = str(k_var)
		var entry: Dictionary = _picker_panels[k] as Dictionary
		var tile: PanelContainer = entry["panel"] as PanelContainer
		var accent: Color = entry["accent"] as Color
		var sb: StyleBoxFlat = StyleBoxFlat.new()
		sb.set_corner_radius_all(18)
		if k == _selected_new_avatar:
			sb.bg_color = Color(0.117647, 0.180392, 0.282353, 1.0)
			sb.border_color = accent
			sb.set_border_width_all(4)
		else:
			sb.bg_color = Color(0.08, 0.11, 0.17, 1.0)
			sb.border_color = Color(0.24, 0.29, 0.37, 0.75)
			sb.set_border_width_all(2)
		tile.add_theme_stylebox_override("panel", sb)

func _on_picker_avatar_selected(avatar_id: String) -> void:
	_selected_new_avatar = avatar_id
	_refresh_picker_highlight()

func _on_open_create_modal() -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	var count: int = 0
	if profile_node != null and profile_node.has_method("get_account_count"):
		count = int(profile_node.call("get_account_count"))
	var avatars: Array[Dictionary] = AvatarData.get_all()
	_selected_new_avatar = str(avatars[count % avatars.size()].get("id", "cyber_bot"))
	new_name_input.text = ""
	create_error_label.text = ""
	_refresh_picker_highlight()
	create_overlay.visible = true
	new_name_input.grab_focus()

func _on_close_create_modal() -> void:
	create_overlay.visible = false

func _on_new_name_submitted(_text: String) -> void:
	_on_confirm_create()

func _on_confirm_create() -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node == null:
		return
	var res_var: Variant = profile_node.call("create_account", new_name_input.text, _selected_new_avatar, true)
	if res_var is Dictionary:
		var res: Dictionary = res_var as Dictionary
		if bool(res.get("ok", false)):
			create_overlay.visible = false
			feedback_label.text = str(res.get("message", "Akaun baharu dicipta!"))
			feedback_label.add_theme_color_override("font_color", Color(0.203922, 0.827451, 0.6, 1.0))
			_refresh_all()
		else:
			create_error_label.text = str(res.get("message", "Gagal mencipta akaun."))

func _on_switch_account_pressed(acc_id: String) -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node == null:
		return
	var res_var: Variant = profile_node.call("switch_account", acc_id)
	if res_var is Dictionary:
		var res: Dictionary = res_var as Dictionary
		feedback_label.text = str(res.get("message", ""))
		if bool(res.get("ok", false)):
			feedback_label.add_theme_color_override("font_color", Color(0.219608, 0.741176, 0.972549, 1.0))
		else:
			feedback_label.add_theme_color_override("font_color", Color(0.984314, 0.443137, 0.521569, 1.0))
	_refresh_all()

func _on_open_delete_modal(acc_id: String, acc_name: String, av_id: String) -> void:
	_pending_delete_id = acc_id
	delete_name_label.text = acc_name
	delete_avatar_tex.texture = AvatarData.get_texture(av_id)
	delete_overlay.visible = true

func _on_close_delete_modal() -> void:
	_pending_delete_id = ""
	delete_overlay.visible = false

func _on_confirm_delete() -> void:
	if _pending_delete_id == "":
		delete_overlay.visible = false
		return
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node == null:
		delete_overlay.visible = false
		return
	var res_var: Variant = profile_node.call("delete_account", _pending_delete_id)
	_pending_delete_id = ""
	delete_overlay.visible = false
	if res_var is Dictionary:
		var res: Dictionary = res_var as Dictionary
		feedback_label.text = str(res.get("message", ""))
		if bool(res.get("ok", false)):
			feedback_label.add_theme_color_override("font_color", Color(0.984314, 0.74902, 0.141176, 1.0))
		else:
			feedback_label.add_theme_color_override("font_color", Color(0.984314, 0.443137, 0.521569, 1.0))
	_refresh_all()

func _on_edit_active_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/profile_screen.tscn")

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
