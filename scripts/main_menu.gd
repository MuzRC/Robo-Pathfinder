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
@onready var btn_update: Button = $SafeArea/VBoxContainer/ButtonsBox/UpdateButton
@onready var btn_exit: Button = $SafeArea/VBoxContainer/ButtonsBox/ExitButton

var _bob_time: float = 0.0
var _hero_base_y: float = 0.0

func _ready() -> void:
	var app_ver: String = str(ProjectSettings.get_setting("application/config/version", "1.0.5"))
	version_label.text = "v%s • MuzRC" % app_ver

	if robot_card != null:
		_hero_base_y = robot_card.position.y

	profile_card.pressed.connect(_on_profile_pressed)
	btn_quick_edit.pressed.connect(_on_profile_pressed)
	btn_switch_account.pressed.connect(_on_switch_account_pressed)
	btn_play.pressed.connect(_on_play_pressed)
	btn_levels.pressed.connect(_on_levels_pressed)
	btn_trophy.pressed.connect(_on_trophy_pressed)
	btn_update.pressed.connect(_on_update_pressed)
	btn_exit.pressed.connect(_on_exit_pressed)

	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null:
		if profile_node.has_signal("profile_changed"):
			profile_node.connect("profile_changed", _refresh_profile_ui)
		if profile_node.has_signal("accounts_changed"):
			profile_node.connect("accounts_changed", _refresh_profile_ui)

	_refresh_profile_ui()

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
	status_label.text = "Sistem kemas kini manual & auto-install akan disambung pada Fasa 3."

func _on_exit_pressed() -> void:
	get_tree().quit()
