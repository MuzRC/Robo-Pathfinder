extends Control

const AvatarData = preload("res://scripts/avatar_data.gd")
const TrophyData = preload("res://scripts/trophy_data.gd")
const LevelRepository = preload("res://scripts/level_repository.gd")

@onready var profile_card: Button = $SafeArea/VBoxContainer/ProfileBar
@onready var mini_avatar_rect: TextureRect = $SafeArea/VBoxContainer/ProfileBar/ProfileMargin/ProfileRow/MiniAvatarFrame/MiniAvatarTex
@onready var mini_avatar_frame: PanelContainer = $SafeArea/VBoxContainer/ProfileBar/ProfileMargin/ProfileRow/MiniAvatarFrame
@onready var player_name_label: Label = $SafeArea/VBoxContainer/ProfileBar/ProfileMargin/ProfileRow/PlayerInfo/PlayerNameLabel
@onready var edit_hint_label: Label = $SafeArea/VBoxContainer/ProfileBar/ProfileMargin/ProfileRow/PlayerInfo/EditHintLabel
@onready var trophy_pill_label: Label = $SafeArea/VBoxContainer/ProfileBar/ProfileMargin/ProfileRow/TrophyPill/TrophyPillLabel

@onready var btn_quick_edit: Button = $SafeArea/VBoxContainer/QuickAccountRow/EditProfileButton
@onready var btn_switch_account: Button = $SafeArea/VBoxContainer/QuickAccountRow/SwitchAccountButton

@onready var robot_card: PanelContainer = $SafeArea/VBoxContainer/HeroBox/RobotBadge
@onready var hero_avatar_tex: TextureRect = $SafeArea/VBoxContainer/HeroBox/RobotBadge/HeroAvatarTex
@onready var version_label: Label = $SafeArea/VBoxContainer/Footer/VersionLabel
@onready var status_label: Label = $SafeArea/VBoxContainer/StatusLabel

@onready var btn_play: Button = $SafeArea/VBoxContainer/ButtonsBox/PlayButton
@onready var btn_levels: Button = $SafeArea/VBoxContainer/ButtonsBox/LevelsButton
@onready var btn_trophy: Button = $SafeArea/VBoxContainer/ButtonsBox/TrophyButton
@onready var btn_update: Button = $SafeArea/VBoxContainer/ButtonsBox/UtilityRow/UpdateButton
@onready var btn_settings: Button = $SafeArea/VBoxContainer/ButtonsBox/UtilityRow/SettingsButton
@onready var btn_exit: Button = $SafeArea/VBoxContainer/ButtonsBox/ExitButton

var _bob_time: float = 0.0
var _hero_base_y: float = 0.0
var _update_dialog: ColorRect = null

func _ready() -> void:
	if robot_card != null:
		_hero_base_y = robot_card.position.y

	profile_card.pressed.connect(_on_profile_pressed)
	btn_quick_edit.pressed.connect(_on_profile_pressed)
	btn_switch_account.pressed.connect(_on_switch_account_pressed)
	btn_play.pressed.connect(_on_play_pressed)
	btn_levels.pressed.connect(_on_levels_pressed)
	btn_trophy.pressed.connect(_on_trophy_pressed)
	btn_update.pressed.connect(_on_update_pressed)
	btn_settings.pressed.connect(_on_settings_pressed)
	btn_exit.pressed.connect(_on_exit_pressed)

	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null:
		if profile_node.has_signal("profile_changed"):
			profile_node.connect("profile_changed", _refresh_profile_ui)
		if profile_node.has_signal("accounts_changed"):
			profile_node.connect("accounts_changed", _refresh_profile_ui)

	var updater: Node = get_node_or_null("/root/UpdateManager")
	if updater != null:
		if updater.has_signal("check_completed"):
			updater.connect("check_completed", _on_update_check_completed)
		var latest_var: Variant = updater.get("latest_result")
		if latest_var is Dictionary and not (latest_var as Dictionary).is_empty():
			_apply_update_badge(latest_var as Dictionary)
		elif not bool(updater.get("has_checked_session")):
			updater.call("check_for_updates", true)

	_refresh_version_footer()
	_refresh_profile_ui()

func _exit_tree() -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null:
		if profile_node.is_connected("profile_changed", _refresh_profile_ui):
			profile_node.disconnect("profile_changed", _refresh_profile_ui)
		if profile_node.is_connected("accounts_changed", _refresh_profile_ui):
			profile_node.disconnect("accounts_changed", _refresh_profile_ui)

	var updater: Node = get_node_or_null("/root/UpdateManager")
	if updater != null and updater.is_connected("check_completed", _on_update_check_completed):
		updater.disconnect("check_completed", _on_update_check_completed)

func _refresh_version_footer() -> void:
	var updater: Node = get_node_or_null("/root/UpdateManager")
	if updater != null and updater.has_method("get_installed_version_summary"):
		version_label.text = "%s • MuzRC" % str(updater.call("get_installed_version_summary"))
	else:
		var app_ver: String = str(ProjectSettings.get_setting("application/config/version", "1.0.5"))
		version_label.text = "v%s • MuzRC" % app_ver

func _refresh_profile_ui() -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	var p_name: String = "Juruterbang Robo"
	var p_avatar: String = "cyber_bot"
	var t_count: int = 0
	var t_total: int = TrophyData.get_total_count()
	var acc_count: int = 1
	var total_lvls: int = LevelRepository.get_total_levels()
	var lvls_done: int = 0
	var tot_stars: int = 0

	if profile_node != null:
		p_name = str(profile_node.get("player_name"))
		p_avatar = str(profile_node.get("avatar_id"))
		if profile_node.has_method("get_unlocked_count"):
			t_count = int(profile_node.call("get_unlocked_count"))
		if profile_node.has_method("get_account_count"):
			acc_count = int(profile_node.call("get_account_count"))
		if profile_node.has_method("get_stat"):
			lvls_done = int(profile_node.call("get_stat", "levels_completed"))
			tot_stars = int(profile_node.call("get_stat", "total_stars"))

	player_name_label.text = p_name
	edit_hint_label.text = "Akaun aktif • %d disimpan" % acc_count
	btn_switch_account.text = "TUKAR AKAUN (%d)" % acc_count
	trophy_pill_label.text = "TROFI %d/%d" % [t_count, t_total]

	if total_lvls > 0:
		status_label.text = "Kemajuan: %d/%d tahap selesai • %d/%d bintang" % [lvls_done, total_lvls, tot_stars, total_lvls * 3]
	else:
		status_label.text = "Sedia untuk memulakan misi!"

	var tex: Texture2D = AvatarData.get_texture(p_avatar)
	var accent: Color = AvatarData.get_accent_color(p_avatar)
	if tex != null:
		mini_avatar_rect.texture = tex
		hero_avatar_tex.texture = tex

	_apply_badge_border(robot_card, accent, 28, 4)
	_apply_badge_border(mini_avatar_frame, accent, 18, 3)

func _on_update_check_completed(result: Dictionary) -> void:
	_apply_update_badge(result)

func _apply_update_badge(result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		return
	var status: String = str(result.get("status", "up_to_date"))
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.set_corner_radius_all(20)
	sb.content_margin_top = 20.0
	sb.content_margin_bottom = 20.0
	sb.set_border_width_all(2)

	if status == "apk_update" or status == "patch_update":
		btn_update.text = "KEMAS KINI • BARU!"
		sb.bg_color = Color(0.086, 0.176, 0.286, 1.0)
		sb.border_color = Color(0.204, 0.827, 0.600, 0.90)
		btn_update.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600, 1.0))
	else:
		btn_update.text = "KEMAS KINI"
		sb.bg_color = Color(0.117647, 0.160784, 0.231373, 1.0)
		sb.border_color = Color(0.278431, 0.333333, 0.411765, 1.0)
		btn_update.add_theme_color_override("font_color", Color(0.219608, 0.741176, 0.972549, 1.0))

	btn_update.add_theme_stylebox_override("normal", sb)
	btn_update.add_theme_stylebox_override("hover", sb)
	btn_update.add_theme_stylebox_override("pressed", sb)

func _apply_badge_border(panel: PanelContainer, border_col: Color, radius: int, width: int) -> void:
	if panel == null:
		return
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.117647, 0.160784, 0.231373, 1.0)
	sb.border_color = border_col
	sb.border_width_left = width
	sb.border_width_top = width
	sb.border_width_right = width
	sb.border_width_bottom = width
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_right = radius
	sb.corner_radius_bottom_left = radius
	panel.add_theme_stylebox_override("panel", sb)

func _process(delta: float) -> void:
	_bob_time += delta
	if robot_card != null:
		robot_card.position.y = _hero_base_y + sin(_bob_time * 2.4) * 6.0

func _on_profile_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/profile_screen.tscn")

func _on_switch_account_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/account_screen.tscn")

func _on_play_pressed() -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	var total_lvls: int = maxi(1, LevelRepository.get_total_levels())
	var next_id: int = 1
	if profile_node != null and profile_node.has_method("get_next_uncompleted_level"):
		next_id = int(profile_node.call("get_next_uncompleted_level", total_lvls))
	if profile_node != null and profile_node.has_method("set_current_level_id"):
		profile_node.call("set_current_level_id", next_id)
	get_tree().change_scene_to_file("res://scenes/game_screen.tscn")

func _on_levels_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/level_select.tscn")

func _on_trophy_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/trophy_room.tscn")

func _on_update_pressed() -> void:
	if _update_dialog == null or not is_instance_valid(_update_dialog):
		var packed: Resource = ResourceLoader.load("res://scenes/update_dialog.tscn")
		if packed is PackedScene:
			var inst: Node = (packed as PackedScene).instantiate()
			if inst is ColorRect:
				_update_dialog = inst as ColorRect
				if _update_dialog.has_signal("dialog_closed"):
					_update_dialog.connect("dialog_closed", _refresh_version_footer)
				add_child(_update_dialog)
	if _update_dialog != null and _update_dialog.has_method("open_and_check"):
		_update_dialog.call("open_and_check")
	else:
		status_label.text = "Gagal membuka dialog kemas kini."

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/settings_screen.tscn")

func _on_exit_pressed() -> void:
	get_tree().quit()
