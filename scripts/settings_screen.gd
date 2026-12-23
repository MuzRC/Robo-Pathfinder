extends Control

const AvatarData = preload("res://scripts/avatar_data.gd")
const TrophyData = preload("res://scripts/trophy_data.gd")
const LevelRepository = preload("res://scripts/level_repository.gd")
const SoundFXScript = preload("res://scripts/sound_fx.gd")

@onready var back_btn: Button = $SafeArea/VBox/Header/BackButton
@onready var ver_pill_label: Label = $SafeArea/VBox/Header/VerPill/VerPillLabel
@onready var feedback_label: Label = $SafeArea/VBox/FeedbackLabel

@onready var audio_status_label: Label = $SafeArea/VBox/SettingsScroll/CardsVBox/AudioCard/AudioMargin/AudioVBox/AudioHeader/AudioStatusLabel
@onready var audio_toggle_btn: Button = $SafeArea/VBox/SettingsScroll/CardsVBox/AudioCard/AudioMargin/AudioVBox/AudioBtnRow/AudioToggleButton
@onready var audio_test_btn: Button = $SafeArea/VBox/SettingsScroll/CardsVBox/AudioCard/AudioMargin/AudioVBox/AudioBtnRow/AudioTestButton

@onready var info_ver_val: Label = $SafeArea/VBox/SettingsScroll/CardsVBox/UpdateCard/UpdateMargin/UpdateVBox/InfoGrid/InfoVerVal
@onready var info_code_val: Label = $SafeArea/VBox/SettingsScroll/CardsVBox/UpdateCard/UpdateMargin/UpdateVBox/InfoGrid/InfoCodeVal
@onready var info_mode_val: Label = $SafeArea/VBox/SettingsScroll/CardsVBox/UpdateCard/UpdateMargin/UpdateVBox/InfoGrid/InfoModeVal
@onready var info_perm_val: Label = $SafeArea/VBox/SettingsScroll/CardsVBox/UpdateCard/UpdateMargin/UpdateVBox/InfoGrid/InfoPermVal
@onready var info_sha_val: Label = $SafeArea/VBox/SettingsScroll/CardsVBox/UpdateCard/UpdateMargin/UpdateVBox/InfoGrid/InfoShaVal
@onready var check_update_btn: Button = $SafeArea/VBox/SettingsScroll/CardsVBox/UpdateCard/UpdateMargin/UpdateVBox/UpdateBtnRow/CheckUpdateButton
@onready var perm_settings_btn: Button = $SafeArea/VBox/SettingsScroll/CardsVBox/UpdateCard/UpdateMargin/UpdateVBox/UpdateBtnRow/PermSettingsButton

@onready var cache_patch_val: Label = $SafeArea/VBox/SettingsScroll/CardsVBox/CacheCard/CacheMargin/CacheVBox/CacheGrid/CachePatchVal
@onready var cache_size_val: Label = $SafeArea/VBox/SettingsScroll/CardsVBox/CacheCard/CacheMargin/CacheVBox/CacheGrid/CacheSizeVal
@onready var clear_cache_btn: Button = $SafeArea/VBox/SettingsScroll/CardsVBox/CacheCard/CacheMargin/CacheVBox/ClearCacheButton

@onready var acc_avatar_frame: PanelContainer = $SafeArea/VBox/SettingsScroll/CardsVBox/ResetCard/ResetMargin/ResetVBox/AccRow/AccAvatarFrame
@onready var acc_avatar_tex: TextureRect = $SafeArea/VBox/SettingsScroll/CardsVBox/ResetCard/ResetMargin/ResetVBox/AccRow/AccAvatarFrame/AccAvatarTex
@onready var acc_name_label: Label = $SafeArea/VBox/SettingsScroll/CardsVBox/ResetCard/ResetMargin/ResetVBox/AccRow/AccInfo/AccNameLabel
@onready var acc_stats_label: Label = $SafeArea/VBox/SettingsScroll/CardsVBox/ResetCard/ResetMargin/ResetVBox/AccRow/AccInfo/AccStatsLabel
@onready var reset_progress_btn: Button = $SafeArea/VBox/SettingsScroll/CardsVBox/ResetCard/ResetMargin/ResetVBox/ResetProgressButton

@onready var reset_overlay: ColorRect = $ResetOverlay
@onready var reset_account_label: Label = $ResetOverlay/ResetCardModal/ResetMarginModal/ResetVBoxModal/ResetAccountLabel
@onready var cancel_reset_btn: Button = $ResetOverlay/ResetCardModal/ResetMarginModal/ResetVBoxModal/ResetBtnRow/CancelResetButton
@onready var confirm_reset_btn: Button = $ResetOverlay/ResetCardModal/ResetMarginModal/ResetVBoxModal/ResetBtnRow/ConfirmResetButton

var _sfx: Node = null
var _update_dialog: ColorRect = null

func _ready() -> void:
	_sfx = SoundFXScript.new()
	add_child(_sfx)

	back_btn.pressed.connect(_on_back_pressed)
	audio_toggle_btn.pressed.connect(_on_audio_toggle_pressed)
	audio_test_btn.pressed.connect(_on_audio_test_pressed)
	check_update_btn.pressed.connect(_on_check_update_pressed)
	perm_settings_btn.pressed.connect(_on_perm_settings_pressed)
	clear_cache_btn.pressed.connect(_on_clear_cache_pressed)
	reset_progress_btn.pressed.connect(_on_open_reset_modal)
	cancel_reset_btn.pressed.connect(_on_close_reset_modal)
	confirm_reset_btn.pressed.connect(_on_confirm_reset)

	reset_overlay.visible = false

	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null and profile_node.has_signal("profile_changed"):
		profile_node.connect("profile_changed", _refresh_account_card)

	_refresh_all()

func _exit_tree() -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node != null and profile_node.is_connected("profile_changed", _refresh_account_card):
		profile_node.disconnect("profile_changed", _refresh_account_card)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _update_dialog != null and is_instance_valid(_update_dialog) and _update_dialog.visible:
			return
		if reset_overlay.visible:
			_on_close_reset_modal()
		else:
			_on_back_pressed()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_refresh_updater_card()

func _refresh_all() -> void:
	_refresh_audio_card()
	_refresh_updater_card()
	_refresh_cache_card()
	_refresh_account_card()

func _refresh_audio_card() -> void:
	var is_muted: bool = bool(_sfx.get("muted"))
	if is_muted:
		audio_status_label.text = "SENYAP"
		audio_status_label.add_theme_color_override("font_color", Color(0.984, 0.443, 0.522, 1.0))
		audio_toggle_btn.text = "AKTIFKAN BUNYI"
		_style_btn(audio_toggle_btn, Color(0.063, 0.725, 0.506, 1.0), Color(0.063, 0.725, 0.506, 1.0), 0)
	else:
		audio_status_label.text = "AKTIF"
		audio_status_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600, 1.0))
		audio_toggle_btn.text = "MATIKAN BUNYI"
		_style_btn(audio_toggle_btn, Color(0.118, 0.161, 0.231, 1.0), Color(0.278, 0.333, 0.412, 1.0), 2)

func _refresh_updater_card() -> void:
	var updater: Node = get_node_or_null("/root/UpdateManager")
	if updater == null:
		var app_ver: String = str(ProjectSettings.get_setting("application/config/version", "1.0.5"))
		ver_pill_label.text = "v%s" % app_ver
		info_ver_val.text = "v%s" % app_ver
		info_code_val.text = "-"
		info_mode_val.text = "Tidak aktif"
		info_perm_val.text = "-"
		info_sha_val.text = "-"
		perm_settings_btn.disabled = true
		return

	var ver_summary: String = str(updater.call("get_installed_version_summary"))
	var apk_code: int = int(updater.get("local_apk_code"))
	var is_native: bool = bool(updater.call("has_native_updater"))
	var can_install: bool = bool(updater.call("can_request_package_installs"))

	ver_pill_label.text = "v%s" % str(updater.get("local_apk_version_name"))
	info_ver_val.text = ver_summary
	info_code_val.text = "#%d" % apk_code
	info_sha_val.text = "Aktif (APK & .pck)"
	info_sha_val.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600, 1.0))

	if is_native:
		info_mode_val.text = "RoboUpdater Natif"
		info_mode_val.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600, 1.0))
		perm_settings_btn.disabled = false
		if can_install:
			info_perm_val.text = "Dibenarkan"
			info_perm_val.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600, 1.0))
		else:
			info_perm_val.text = "Belum dibenarkan"
			info_perm_val.add_theme_color_override("font_color", Color(0.984, 0.749, 0.141, 1.0))
	else:
		info_mode_val.text = "Sandaran (Pelayar)"
		info_mode_val.add_theme_color_override("font_color", Color(0.984, 0.749, 0.141, 1.0))
		info_perm_val.text = "Binaan Android sahaja"
		info_perm_val.add_theme_color_override("font_color", Color(0.580, 0.639, 0.722, 1.0))
		perm_settings_btn.disabled = true

func _refresh_cache_card() -> void:
	var updater: Node = get_node_or_null("/root/UpdateManager")
	if updater == null or not updater.has_method("get_cache_info"):
		cache_patch_val.text = "-"
		cache_size_val.text = "0 B"
		return

	var info_var: Variant = updater.call("get_cache_info")
	if not (info_var is Dictionary):
		return
	var info: Dictionary = info_var as Dictionary
	var patch_exists: bool = bool(info.get("patch_exists", false))
	var patch_active: bool = bool(info.get("patch_active", false))
	var patch_ver: int = int(info.get("patch_version", 0))
	var total_bytes: int = int(info.get("total_bytes", 0))

	if patch_active and patch_ver > 0:
		cache_patch_val.text = "Patch #%d aktif" % patch_ver
		cache_patch_val.add_theme_color_override("font_color", Color(0.220, 0.741, 0.973, 1.0))
	elif patch_exists and patch_ver > 0:
		cache_patch_val.text = "Patch #%d sedia" % patch_ver
		cache_patch_val.add_theme_color_override("font_color", Color(0.984, 0.749, 0.141, 1.0))
	else:
		cache_patch_val.text = "Tiada patch tersimpan"
		cache_patch_val.add_theme_color_override("font_color", Color(0.580, 0.639, 0.722, 1.0))

	cache_size_val.text = _fmt_bytes(total_bytes)

func _refresh_account_card() -> void:
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	var p_name: String = "Juruterbang Robo"
	var p_avatar: String = "cyber_bot"
	var lvls_done: int = 0
	var total_lvls: int = LevelRepository.get_total_levels()
	var tot_stars: int = 0
	var t_count: int = 0
	var t_total: int = TrophyData.get_total_count()

	if profile_node != null:
		p_name = str(profile_node.get("player_name"))
		p_avatar = str(profile_node.get("avatar_id"))
		if profile_node.has_method("get_stat"):
			lvls_done = int(profile_node.call("get_stat", "levels_completed"))
			tot_stars = int(profile_node.call("get_stat", "total_stars"))
		if profile_node.has_method("get_unlocked_count"):
			t_count = int(profile_node.call("get_unlocked_count"))

	acc_name_label.text = p_name
	acc_stats_label.text = "Tahap %d/%d • ★ %d • Trofi %d/%d" % [lvls_done, total_lvls, tot_stars, t_count, t_total]
	acc_avatar_tex.texture = AvatarData.get_texture(p_avatar)

	var accent: Color = AvatarData.get_accent_color(p_avatar)
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.118, 0.161, 0.231, 1.0)
	sb.border_color = accent
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	acc_avatar_frame.add_theme_stylebox_override("panel", sb)

	reset_progress_btn.disabled = (lvls_done == 0 and tot_stars == 0)

func _set_feedback(msg: String, color: Color) -> void:
	feedback_label.text = msg
	feedback_label.add_theme_color_override("font_color", color)

func _style_btn(btn: Button, bg: Color, border: Color, border_w: int) -> void:
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(16)
	sb.content_margin_top = 16.0
	sb.content_margin_bottom = 16.0
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)

func _fmt_bytes(num_bytes: int) -> String:
	if num_bytes <= 0:
		return "0 B"
	if num_bytes < 1024:
		return "%d B" % num_bytes
	if num_bytes < 1048576:
		return "%.1f KB" % (float(num_bytes) / 1024.0)
	return "%.2f MB" % (float(num_bytes) / 1048576.0)

# --- Pengendali Butang ---

func _on_audio_toggle_pressed() -> void:
	var now_muted: bool = bool(_sfx.call("toggle_mute"))
	_refresh_audio_card()
	if now_muted:
		_set_feedback("Semua kesan bunyi permainan telah disenyapkan.", Color(0.984, 0.749, 0.141, 1.0))
	else:
		_set_feedback("Kesan bunyi permainan diaktifkan semula!", Color(0.204, 0.827, 0.600, 1.0))

func _on_audio_test_pressed() -> void:
	if bool(_sfx.get("muted")):
		_set_feedback("Bunyi sedang disenyapkan — tekan AKTIFKAN BUNYI dahulu.", Color(0.984, 0.749, 0.141, 1.0))
		return
	_sfx.call("play_sfx", "win")
	_set_feedback("Bunyi ujian dimainkan!", Color(0.220, 0.741, 0.973, 1.0))

func _on_check_update_pressed() -> void:
	_sfx.call("play_sfx", "tap")
	if _update_dialog == null or not is_instance_valid(_update_dialog):
		var packed: Resource = ResourceLoader.load("res://scenes/update_dialog.tscn")
		if packed is PackedScene:
			var inst: Node = (packed as PackedScene).instantiate()
			if inst is ColorRect:
				_update_dialog = inst as ColorRect
				if _update_dialog.has_signal("dialog_closed"):
					_update_dialog.connect("dialog_closed", _refresh_all)
				add_child(_update_dialog)
	if _update_dialog != null and _update_dialog.has_method("open_and_check"):
		_update_dialog.call("open_and_check")
	else:
		_set_feedback("Gagal membuka dialog kemas kini.", Color(0.984, 0.443, 0.522, 1.0))

func _on_perm_settings_pressed() -> void:
	_sfx.call("play_sfx", "tap")
	var updater: Node = get_node_or_null("/root/UpdateManager")
	if updater != null and updater.has_method("open_install_permission_settings"):
		updater.call("open_install_permission_settings")
		_set_feedback("Membuka tetapan kebenaran 'Pasang aplikasi tidak diketahui'.", Color(0.220, 0.741, 0.973, 1.0))

func _on_clear_cache_pressed() -> void:
	_sfx.call("play_sfx", "delete")
	var updater: Node = get_node_or_null("/root/UpdateManager")
	if updater == null or not updater.has_method("clear_update_cache"):
		return
	var res_var: Variant = updater.call("clear_update_cache")
	if res_var is Dictionary:
		var res: Dictionary = res_var as Dictionary
		var ok: bool = bool(res.get("ok", false))
		var msg: String = str(res.get("message", ""))
		_set_feedback(msg, Color(0.204, 0.827, 0.600, 1.0) if ok else Color(0.984, 0.443, 0.522, 1.0))
	_refresh_updater_card()
	_refresh_cache_card()

func _on_open_reset_modal() -> void:
	_sfx.call("play_sfx", "tap")
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	var p_name: String = str(profile_node.get("player_name")) if profile_node != null else "Akaun Aktif"
	reset_account_label.text = p_name
	reset_overlay.visible = true

func _on_close_reset_modal() -> void:
	reset_overlay.visible = false

func _on_confirm_reset() -> void:
	reset_overlay.visible = false
	var profile_node: Node = get_node_or_null("/root/PlayerProfile")
	if profile_node == null or not profile_node.has_method("reset_active_level_progress"):
		return
	var res_var: Variant = profile_node.call("reset_active_level_progress")
	if res_var is Dictionary:
		var res: Dictionary = res_var as Dictionary
		_sfx.call("play_sfx", "delete")
		_set_feedback(str(res.get("message", "Kemajuan telah di-reset.")), Color(0.984, 0.749, 0.141, 1.0))
	_refresh_account_card()

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
