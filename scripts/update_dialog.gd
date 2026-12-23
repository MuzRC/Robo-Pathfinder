extends ColorRect

signal dialog_closed

@onready var mode_pill_label: Label = $DialogCard/DialogMargin/DialogVBox/HeaderRow/ModePill/ModePillLabel
@onready var cur_ver_label: Label = $DialogCard/DialogMargin/DialogVBox/VersionCard/VersionMargin/VersionGrid/CurVerVal
@onready var new_ver_label: Label = $DialogCard/DialogMargin/DialogVBox/VersionCard/VersionMargin/VersionGrid/NewVerVal
@onready var size_val_label: Label = $DialogCard/DialogMargin/DialogVBox/VersionCard/VersionMargin/VersionGrid/SizeVal
@onready var date_val_label: Label = $DialogCard/DialogMargin/DialogVBox/VersionCard/VersionMargin/VersionGrid/DateVal

@onready var status_label: Label = $DialogCard/DialogMargin/DialogVBox/StatusLabel
@onready var notes_label: Label = $DialogCard/DialogMargin/DialogVBox/NotesBox/NotesMargin/NotesScroll/NotesLabel
@onready var progress_box: VBoxContainer = $DialogCard/DialogMargin/DialogVBox/ProgressBox
@onready var progress_bar: ProgressBar = $DialogCard/DialogMargin/DialogVBox/ProgressBox/DownloadBar
@onready var progress_text_label: Label = $DialogCard/DialogMargin/DialogVBox/ProgressBox/ProgressTextLabel
@onready var info_note_label: Label = $DialogCard/DialogMargin/DialogVBox/InfoNoteLabel

@onready var close_btn: Button = $DialogCard/DialogMargin/DialogVBox/BtnRow/CloseButton
@onready var action_btn: Button = $DialogCard/DialogMargin/DialogVBox/BtnRow/ActionButton

var _action_mode: String = "check"
var _last_failed_mode: String = "patch"
var _updater: Node = null

func _ready() -> void:
	_updater = get_node_or_null("/root/UpdateManager")
	close_btn.pressed.connect(_on_close_pressed)
	action_btn.pressed.connect(_on_action_pressed)

	if _updater != null:
		_updater.connect("check_started", _on_check_started)
		_updater.connect("check_completed", _on_check_completed)
		_updater.connect("download_progress", _on_download_progress)
		_updater.connect("download_finished", _on_download_finished)
		_updater.connect("install_permission_needed", _on_install_permission_needed)
		_updater.connect("apk_ready_to_install", _on_apk_ready_to_install)
		_updater.connect("state_message", _on_state_message)

	_refresh_current_version_header()

func _exit_tree() -> void:
	if _updater != null:
		if _updater.is_connected("check_started", _on_check_started):
			_updater.disconnect("check_started", _on_check_started)
		if _updater.is_connected("check_completed", _on_check_completed):
			_updater.disconnect("check_completed", _on_check_completed)
		if _updater.is_connected("download_progress", _on_download_progress):
			_updater.disconnect("download_progress", _on_download_progress)
		if _updater.is_connected("download_finished", _on_download_finished):
			_updater.disconnect("download_finished", _on_download_finished)
		if _updater.is_connected("install_permission_needed", _on_install_permission_needed):
			_updater.disconnect("install_permission_needed", _on_install_permission_needed)
		if _updater.is_connected("apk_ready_to_install", _on_apk_ready_to_install):
			_updater.disconnect("apk_ready_to_install", _on_apk_ready_to_install)
		if _updater.is_connected("state_message", _on_state_message):
			_updater.disconnect("state_message", _on_state_message)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		_on_close_pressed()

func open_and_check() -> void:
	visible = true
	_refresh_current_version_header()
	if _updater == null:
		status_label.text = "Ralat: UpdateManager tidak ditemui."
		status_label.add_theme_color_override("font_color", Color(0.984, 0.443, 0.522, 1.0))
		return

	if bool(_updater.get("patch_ready_to_restart")):
		var p_ver: int = int(_updater.get("pending_patch_version"))
		_show_patch_ready_state("Patch #%d siap! Tutup dan buka semula aplikasi untuk mengaktifkannya." % p_ver)
		return

	if bool(_updater.get("is_downloading")):
		var mode_str: String = str(_updater.get("download_mode"))
		_enter_downloading_ui(mode_str)
		var snap_var: Variant = _updater.call("get_download_snapshot")
		if snap_var is Dictionary:
			var snap: Dictionary = snap_var as Dictionary
			_on_download_progress(
				int(snap.get("downloaded", 0)),
				int(snap.get("total", 0)),
				float(snap.get("percent", -1.0)),
				float(snap.get("speed_bps", 0.0))
			)
		return

	if bool(_updater.get("apk_permission_required")):
		_show_permission_needed_state("APK siap dimuat turun! Benarkan 'Pasang aplikasi tidak diketahui' untuk memasang secara automatik.")
		return

	if bool(_updater.get("apk_ready_install")):
		_show_apk_ready_state("APK sudah sedia untuk dipasang. Tekan 'PASANG SEKARANG' jika tetingkap pemasangan belum muncul.")
		return

	_updater.call("check_for_updates", false)

func _refresh_current_version_header() -> void:
	if _updater != null and _updater.has_method("get_installed_version_summary"):
		cur_ver_label.text = str(_updater.call("get_installed_version_summary"))
	else:
		cur_ver_label.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "1.0.5"))

	var patch_err: String = ""
	var is_native: bool = false
	if _updater != null:
		patch_err = str(_updater.get("last_patch_error"))
		is_native = bool(_updater.call("has_native_updater"))

	if patch_err != "":
		info_note_label.text = patch_err
		info_note_label.add_theme_color_override("font_color", Color(0.984, 0.749, 0.141, 1.0))
	elif is_native:
		info_note_label.text = "Muat turun APK latar belakang aktif — kekal jalan walau skrin off, disahkan SHA-256 & auto-install apabila siap."
		info_note_label.add_theme_color_override("font_color", Color(0.580, 0.639, 0.722, 1.0))
	else:
		info_note_label.text = "Mod sandaran aktif: APK dibuka melalui pelayar sistem, manakala patch .pck disahkan SHA-256 dalam aplikasi."
		info_note_label.add_theme_color_override("font_color", Color(0.580, 0.639, 0.722, 1.0))

func _on_check_started() -> void:
	mode_pill_label.text = "SEMAK"
	new_ver_label.text = "Menyemak..."
	size_val_label.text = "-"
	date_val_label.text = "-"
	notes_label.text = "Menghubungi GitHub untuk menyemak versi terkini..."
	status_label.text = "Menyemak kemas kini..."
	status_label.add_theme_color_override("font_color", Color(0.220, 0.741, 0.973, 1.0))
	progress_box.visible = false
	_set_action_button("check", "MENYEMAK...", true, Color(0.16, 0.22, 0.32, 1.0))

func _on_check_completed(result: Dictionary) -> void:
	if bool(_updater.get("is_downloading")):
		return

	_refresh_current_version_header()
	var ok: bool = bool(result.get("ok", false))
	var status: String = str(result.get("status", "error"))
	var msg: String = str(result.get("message", ""))

	if not ok:
		mode_pill_label.text = "RALAT"
		new_ver_label.text = "-"
		size_val_label.text = "-"
		date_val_label.text = "-"
		notes_label.text = "Pastikan telefon mempunyai sambungan internet dan cuba semula."
		status_label.text = msg
		status_label.add_theme_color_override("font_color", Color(0.984, 0.443, 0.522, 1.0))
		progress_box.visible = false
		_set_action_button("check", "SEMAK SEMULA", false, Color(0.055, 0.647, 0.914, 1.0))
		return

	notes_label.text = str(result.get("release_notes", "Tiada nota kemas kini tambahan."))
	var upd_date: String = str(result.get("updated_at", ""))
	date_val_label.text = upd_date if upd_date != "" else "-"

	if status == "apk_update":
		var r_name: String = str(result.get("remote_apk_name", result.get("remote_latest", "")))
		var apk_sz: int = int(result.get("apk_size", 0))
		var apk_sha: String = str(result.get("apk_sha256", "")).strip_edges()
		mode_pill_label.text = "APK PENUH"
		new_ver_label.text = "v%s" % r_name
		size_val_label.text = _fmt_bytes(apk_sz)
		status_label.text = msg
		status_label.add_theme_color_override("font_color", Color(0.984, 0.749, 0.141, 1.0))
		if apk_sha != "" and str(_updater.get("last_patch_error")) == "":
			info_note_label.text = "Dilindungi SHA-256 (%s…) • Muat turun latar belakang & auto-install." % apk_sha.substr(0, 12)
			info_note_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600, 1.0))
		progress_box.visible = false
		_set_action_button("download_apk", "MUAT TURUN APK", false, Color(0.055, 0.647, 0.914, 1.0))
	elif status == "patch_update":
		var p_ver_str: String = str(result.get("remote_latest", str(result.get("remote_patch_code", 0))))
		var p_sz: int = int(result.get("pck_size", 0))
		var p_sha: String = str(result.get("pck_sha256", "")).strip_edges()
		mode_pill_label.text = "PATCH .PCK"
		new_ver_label.text = "Patch v%s" % p_ver_str
		size_val_label.text = _fmt_bytes(p_sz)
		status_label.text = msg
		status_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600, 1.0))
		if p_sha != "" and str(_updater.get("last_patch_error")) == "":
			info_note_label.text = "Patch dilindungi SHA-256 (%s…) • Muat turun pantas dalam aplikasi." % p_sha.substr(0, 12)
			info_note_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600, 1.0))
		progress_box.visible = false
		_set_action_button("download_patch", "MUAT TURUN PATCH", false, Color(0.063, 0.725, 0.506, 1.0))
	else:
		var latest_s: String = str(result.get("remote_latest", result.get("local_apk_name", "")))
		mode_pill_label.text = "TERKINI"
		new_ver_label.text = "v%s" % latest_s
		size_val_label.text = _fmt_bytes(int(result.get("apk_size", 0)))
		status_label.text = msg
		status_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600, 1.0))
		progress_box.visible = false
		_set_action_button("check", "SEMAK SEMULA", false, Color(0.118, 0.161, 0.231, 1.0))

func _enter_downloading_ui(mode_str: String) -> void:
	mode_pill_label.text = "MUAT TURUN"
	progress_box.visible = true
	if mode_str == "apk":
		status_label.text = "Memuat turun APK (kekal jalan walaupun skrin padam)..."
	else:
		status_label.text = "Sedang memuat turun patch .pck..."
	status_label.add_theme_color_override("font_color", Color(0.220, 0.741, 0.973, 1.0))
	_set_action_button("cancel", "BATAL MUAT TURUN", false, Color(0.882, 0.114, 0.282, 1.0))

func _on_download_progress(downloaded_bytes: int, total_bytes: int, percent: float, speed_bps: float) -> void:
	progress_box.visible = true
	var dl_txt: String = _fmt_bytes(downloaded_bytes)
	var spd_txt: String = ""
	if speed_bps > 10.0:
		spd_txt = " • %s/s" % _fmt_bytes(int(speed_bps))

	if total_bytes > 0 and percent >= 0.0:
		progress_bar.max_value = 100.0
		progress_bar.value = percent
		progress_text_label.text = "%d%% • %s / %s%s" % [int(round(percent)), dl_txt, _fmt_bytes(total_bytes), spd_txt]
	else:
		progress_bar.max_value = 100.0
		progress_bar.value = 50.0
		progress_text_label.text = "%s dimuat turun%s" % [dl_txt, spd_txt]

func _on_download_finished(ok: bool, mode: String, message: String) -> void:
	if mode == "apk_permission":
		_show_permission_needed_state(message)
		return
	if ok:
		if mode == "apk":
			_show_apk_ready_state(message)
		else:
			_show_patch_ready_state(message)
	else:
		_last_failed_mode = "apk" if mode == "apk" else "patch"
		progress_box.visible = false
		status_label.text = message
		status_label.add_theme_color_override("font_color", Color(0.984, 0.443, 0.522, 1.0))
		var retry_mode: String = "download_apk" if _last_failed_mode == "apk" else "download_patch"
		var retry_col: Color = Color(0.055, 0.647, 0.914, 1.0) if _last_failed_mode == "apk" else Color(0.063, 0.725, 0.506, 1.0)
		_set_action_button(retry_mode, "CUBA LAGI", false, retry_col)

func _on_install_permission_needed(message: String) -> void:
	_show_permission_needed_state(message)

func _on_apk_ready_to_install(message: String) -> void:
	_show_apk_ready_state(message)

func _show_permission_needed_state(message: String) -> void:
	mode_pill_label.text = "KEBENARAN"
	progress_box.visible = true
	progress_bar.max_value = 100.0
	progress_bar.value = 100.0
	progress_text_label.text = "100% • Menunggu kebenaran pemasangan"
	status_label.text = message
	status_label.add_theme_color_override("font_color", Color(0.984, 0.749, 0.141, 1.0))
	_set_action_button("grant_permission", "BENARKAN PASANG", false, Color(0.851, 0.467, 0.024, 1.0))

func _show_apk_ready_state(message: String) -> void:
	var sha_ok: bool = _updater != null and bool(_updater.get("last_sha256_verified"))
	mode_pill_label.text = "SIAP PASANG"
	progress_box.visible = true
	progress_bar.max_value = 100.0
	progress_bar.value = 100.0
	progress_text_label.text = "100% • APK disahkan (SHA-256 ✓)" if sha_ok else "100% • Fail APK disahkan"
	status_label.text = message
	status_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600, 1.0))
	_set_action_button("install_apk", "PASANG SEKARANG", false, Color(0.063, 0.725, 0.506, 1.0))

func _show_patch_ready_state(message: String) -> void:
	var sha_ok: bool = _updater != null and bool(_updater.get("last_sha256_verified"))
	mode_pill_label.text = "SIAP"
	progress_box.visible = true
	progress_bar.max_value = 100.0
	progress_bar.value = 100.0
	progress_text_label.text = "100% • Disahkan (GDPC + SHA-256 ✓)" if sha_ok else "100% • Disahkan (header GDPC)"
	status_label.text = message
	status_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600, 1.0))
	_set_action_button("restart_quit", "TUTUP & GUNA PATCH", false, Color(0.063, 0.725, 0.506, 1.0))

func _on_state_message(text: String) -> void:
	status_label.text = text

func _on_action_pressed() -> void:
	if _updater == null:
		return
	match _action_mode:
		"check":
			_updater.call("check_for_updates", false)
		"download_patch":
			var started: bool = bool(_updater.call("start_patch_download"))
			if started:
				_enter_downloading_ui("patch")
		"download_apk":
			var res_var: Variant = _updater.call("start_apk_update")
			if res_var is Dictionary:
				var res: Dictionary = res_var as Dictionary
				var mode_used: String = str(res.get("mode", ""))
				if mode_used == "native" and bool(res.get("ok", false)):
					_enter_downloading_ui("apk")
				status_label.text = str(res.get("message", ""))
				if bool(res.get("ok", false)):
					status_label.add_theme_color_override("font_color", Color(0.204, 0.827, 0.600, 1.0))
				else:
					status_label.add_theme_color_override("font_color", Color(0.984, 0.443, 0.522, 1.0))
		"grant_permission":
			_updater.call("open_install_permission_settings")
		"install_apk":
			_updater.call("trigger_pending_install")
		"cancel":
			_updater.call("cancel_download")
		"restart_quit":
			get_tree().quit()

func _on_close_pressed() -> void:
	visible = false
	dialog_closed.emit()

func _set_action_button(mode: String, text_val: String, disabled: bool, bg_col: Color) -> void:
	_action_mode = mode
	action_btn.text = text_val
	action_btn.disabled = disabled
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.set_corner_radius_all(18)
	sb.content_margin_top = 18.0
	sb.content_margin_bottom = 18.0
	if bg_col == Color(0.118, 0.161, 0.231, 1.0):
		sb.border_color = Color(0.278, 0.333, 0.412, 1.0)
		sb.set_border_width_all(2)
	action_btn.add_theme_stylebox_override("normal", sb)
	action_btn.add_theme_stylebox_override("hover", sb)
	action_btn.add_theme_stylebox_override("pressed", sb)
	action_btn.add_theme_stylebox_override("disabled", sb)

func _fmt_bytes(num_bytes: int) -> String:
	if num_bytes <= 0:
		return "Saiz tidak diketahui"
	if num_bytes < 1024:
		return "%d B" % num_bytes
	if num_bytes < 1048576:
		return "%.1f KB" % (float(num_bytes) / 1024.0)
	return "%.2f MB" % (float(num_bytes) / 1048576.0)
