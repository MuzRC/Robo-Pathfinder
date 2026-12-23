extends Node

signal check_started
signal check_completed(result: Dictionary)
signal download_progress(downloaded_bytes: int, total_bytes: int, percent: float, speed_bps: float)
signal download_finished(ok: bool, mode: String, message: String)
signal install_permission_needed(message: String)
signal apk_ready_to_install(message: String)
signal state_message(text: String)

const REMOTE_VERSION_URL: String = "https://raw.githubusercontent.com/MuzRC/Robo-Pathfinder/main/version.json"
const UPDATE_DIR: String = "user://updates"
const PATCH_PATH: String = "user://updates/active_patch.pck"
const PATCH_TMP_PATH: String = "user://updates/active_patch.pck.tmp"
const STATE_PATH: String = "user://updates/update_state.json"

const CHECK_TIMEOUT_SEC: float = 15.0
const PATCH_TIMEOUT_SEC: float = 120.0
const MIN_PCK_BYTES: int = 1024
const NATIVE_PLUGIN_NAME: String = "RoboUpdater"

var local_apk_version_name: String = "1.0.0"
var local_apk_code: int = 1
var loaded_patch_version: int = 0
var patch_active: bool = false
var last_patch_error: String = ""

var has_checked_session: bool = false
var is_checking: bool = false
var is_downloading: bool = false
var download_mode: String = ""
var patch_ready_to_restart: bool = false
var pending_patch_version: int = 0
var apk_ready_install: bool = false
var apk_permission_required: bool = false
var last_sha256_verified: bool = false

var latest_result: Dictionary = {}

var _check_http: HTTPRequest = null
var _dl_http: HTTPRequest = null
var _native_plugin: Object = null
var _silent_check: bool = false
var _expected_pck_size: int = 0
var _expected_pck_sha256: String = ""
var _target_patch_version: int = 0
var _poll_timer: float = 0.0
var _speed_timer: float = 0.0
var _last_sample_bytes: int = 0
var _last_speed_bps: float = 0.0
var _last_downloaded_bytes: int = 0
var _last_total_bytes: int = 0

func _init() -> void:
	local_apk_version_name = str(ProjectSettings.get_setting("application/config/version", "1.0.0")).strip_edges()
	var explicit_code: int = int(ProjectSettings.get_setting("application/config/build_code", -1))
	if explicit_code > 0:
		local_apk_code = explicit_code
	else:
		local_apk_code = parse_version_to_code(local_apk_version_name)

	_ensure_update_dir()
	_load_saved_patch_at_boot()

func _ready() -> void:
	if Engine.has_singleton(NATIVE_PLUGIN_NAME):
		_native_plugin = Engine.get_singleton(NATIVE_PLUGIN_NAME)
		_setup_native_plugin()

	_check_http = HTTPRequest.new()
	_check_http.use_threads = true
	_check_http.timeout = CHECK_TIMEOUT_SEC
	_check_http.max_redirects = 5
	_check_http.request_completed.connect(_on_check_request_completed)
	add_child(_check_http)

	_dl_http = HTTPRequest.new()
	_dl_http.use_threads = true
	_dl_http.timeout = PATCH_TIMEOUT_SEC
	_dl_http.max_redirects = 8
	_dl_http.download_chunk_size = 65536
	_dl_http.request_completed.connect(_on_download_request_completed)
	add_child(_dl_http)

	if patch_active:
		var boot_timer: SceneTreeTimer = get_tree().create_timer(1.5)
		boot_timer.timeout.connect(_confirm_boot_ok)

func _setup_native_plugin() -> void:
	if _native_plugin == null:
		return
	if _native_plugin.has_signal("updater_event"):
		_native_plugin.connect("updater_event", _on_native_updater_event)

	if _native_plugin.has_method("getInstalledVersionInfo"):
		var raw_info: String = str(_native_plugin.call("getInstalledVersionInfo"))
		var parsed_info: Variant = JSON.parse_string(raw_info)
		if parsed_info is Dictionary:
			var info: Dictionary = parsed_info as Dictionary
			var v_name: String = str(info.get("versionName", "")).strip_edges()
			var v_code: int = int(info.get("versionCode", 0))
			if v_name != "":
				local_apk_version_name = v_name
			if v_code > 0:
				local_apk_code = v_code

	if patch_active or FileAccess.file_exists(PATCH_PATH):
		var st: Dictionary = _read_state()
		var saved_base: int = int(st.get("base_apk_code", -1))
		if saved_base > 0 and saved_base != local_apk_code:
			_remove_file_if_exists(PATCH_PATH)
			patch_active = false
			loaded_patch_version = 0
			_save_state({
				"base_apk_code": local_apk_code,
				"base_apk_version": local_apk_version_name,
				"patch_version": 0,
				"patch_sha256": "",
				"boot_pending": false,
				"last_error": ""
			})

	if _native_plugin.has_method("cleanOldApks"):
		_native_plugin.call("cleanOldApks")

	_sync_native_state()

func _sync_native_state() -> void:
	if _native_plugin == null or not _native_plugin.has_method("getUpdaterState"):
		return
	var raw_state: String = str(_native_plugin.call("getUpdaterState"))
	var parsed: Variant = JSON.parse_string(raw_state)
	if not (parsed is Dictionary):
		return
	var st: Dictionary = parsed as Dictionary
	var native_dl: bool = bool(st.get("is_downloading", false))
	var has_pending_apk: bool = bool(st.get("has_pending_apk", false))
	var pending_code: int = int(st.get("pending_apk_code", 0))
	var can_install: bool = bool(st.get("can_install", true))

	if st.has("sha256_verified"):
		last_sha256_verified = bool(st.get("sha256_verified", false))

	if native_dl:
		is_downloading = true
		download_mode = "apk"
		_last_downloaded_bytes = int(st.get("downloaded", 0))
		_last_total_bytes = int(st.get("total", 0))
		_last_speed_bps = float(st.get("speed_bps", 0.0))
	elif has_pending_apk and (pending_code <= 0 or pending_code > local_apk_code):
		apk_ready_install = true
		apk_permission_required = not can_install

func _process(delta: float) -> void:
	if not is_downloading or download_mode != "patch" or _dl_http == null:
		return

	_poll_timer += delta
	_speed_timer += delta
	if _poll_timer < 0.12:
		return
	_poll_timer = 0.0

	var downloaded: int = _dl_http.get_downloaded_bytes()
	var body_size: int = _dl_http.get_body_size()
	var total: int = body_size if body_size > 0 else _expected_pck_size

	if _speed_timer >= 0.4:
		var delta_bytes: int = maxi(0, downloaded - _last_sample_bytes)
		_last_speed_bps = float(delta_bytes) / _speed_timer
		_last_sample_bytes = downloaded
		_speed_timer = 0.0

	_last_downloaded_bytes = downloaded
	_last_total_bytes = total

	var pct: float = -1.0
	if total > 0:
		pct = clampf((float(downloaded) / float(total)) * 100.0, 0.0, 100.0)

	download_progress.emit(downloaded, total, pct, _last_speed_bps)

# --- API Awam ---

func has_native_updater() -> bool:
	return _native_plugin != null

func can_request_package_installs() -> bool:
	if has_native_updater() and _native_plugin.has_method("canRequestPackageInstalls"):
		return bool(_native_plugin.call("canRequestPackageInstalls"))
	return false

func get_effective_patch_code() -> int:
	return maxi(local_apk_code, loaded_patch_version)

func get_installed_version_summary() -> String:
	if patch_active and loaded_patch_version > 0:
		return "v%s (Patch #%d)" % [local_apk_version_name, loaded_patch_version]
	return "v%s" % local_apk_version_name

func get_cache_info() -> Dictionary:
	var patch_bytes: int = _get_file_size(PATCH_PATH)
	var tmp_bytes: int = _get_file_size(PATCH_TMP_PATH)
	return {
		"patch_exists": FileAccess.file_exists(PATCH_PATH),
		"patch_bytes": patch_bytes,
		"patch_active": patch_active,
		"patch_version": loaded_patch_version,
		"tmp_exists": FileAccess.file_exists(PATCH_TMP_PATH),
		"tmp_bytes": tmp_bytes,
		"total_bytes": patch_bytes + tmp_bytes,
		"has_native": has_native_updater(),
		"has_pending_apk": apk_ready_install,
		"last_error": last_patch_error
	}

func clear_update_cache() -> Dictionary:
	if is_downloading:
		return {
			"ok": false,
			"freed_bytes": 0,
			"needs_restart": false,
			"message": "Tidak dapat memadam cache semasa muat turun sedang berjalan."
		}

	var freed: int = _get_file_size(PATCH_PATH) + _get_file_size(PATCH_TMP_PATH)
	var had_active_patch: bool = patch_active

	_remove_file_if_exists(PATCH_PATH)
	_remove_file_if_exists(PATCH_TMP_PATH)

	_save_state({
		"base_apk_code": local_apk_code,
		"base_apk_version": local_apk_version_name,
		"patch_version": 0,
		"patch_sha256": "",
		"boot_pending": false,
		"last_error": ""
	})

	loaded_patch_version = 0
	pending_patch_version = 0
	patch_ready_to_restart = false
	last_sha256_verified = false
	last_patch_error = ""

	if has_native_updater() and _native_plugin.has_method("cleanOldApks"):
		_native_plugin.call("cleanOldApks")

	var msg: String = "Cache kemas kini dibersihkan."
	if freed > 0:
		msg = "Cache patch (%s) & APK lama dibersihkan." % format_bytes(freed)
	if had_active_patch:
		msg += " Tutup & buka semula aplikasi untuk kembali ke fail APK asal."

	return {
		"ok": true,
		"freed_bytes": freed,
		"needs_restart": had_active_patch,
		"message": msg
	}

func get_download_snapshot() -> Dictionary:
	var pct: float = -1.0
	if _last_total_bytes > 0:
		pct = clampf((float(_last_downloaded_bytes) / float(_last_total_bytes)) * 100.0, 0.0, 100.0)
	return {
		"is_downloading": is_downloading,
		"mode": download_mode,
		"downloaded": _last_downloaded_bytes,
		"total": _last_total_bytes,
		"percent": pct,
		"speed_bps": _last_speed_bps,
		"apk_ready_install": apk_ready_install,
		"apk_permission_required": apk_permission_required,
		"sha256_verified": last_sha256_verified
	}

func normalize_sha256(raw_hash: String) -> String:
	return raw_hash.strip_edges().to_lower()

func is_valid_sha256(raw_hash: String) -> bool:
	var h: String = normalize_sha256(raw_hash)
	if h.length() != 64:
		return false
	for i: int in range(64):
		var c: String = h.substr(i, 1)
		if not ("0123456789abcdef".contains(c)):
			return false
	return true

func check_for_updates(silent: bool = false) -> void:
	if is_downloading:
		state_message.emit("Muat turun sedang berjalan...")
		return
	if is_checking:
		if not silent:
			_silent_check = false
			check_started.emit()
		return

	_sync_native_state()
	if is_downloading:
		state_message.emit("Muat turun APK latar belakang sedang berjalan...")
		return

	_silent_check = silent
	is_checking = true
	if not silent:
		check_started.emit()

	var cache_bust: String = "%s?t=%d" % [REMOTE_VERSION_URL, int(Time.get_unix_time_from_system())]
	var headers: PackedStringArray = PackedStringArray([
		"Cache-Control: no-cache",
		"User-Agent: RoboPathfinder-Updater/1.1"
	])
	var err: int = _check_http.request(cache_bust, headers)
	if err != OK:
		is_checking = false
		has_checked_session = true
		var fail_res: Dictionary = {
			"ok": false,
			"status": "error",
			"silent": _silent_check,
			"message": "Tidak dapat memulakan semakan kemas kini (kod %d)." % err
		}
		latest_result = fail_res
		check_completed.emit(fail_res)

func start_patch_download() -> bool:
	if is_downloading:
		return false
	if latest_result.is_empty():
		state_message.emit("Sila semak kemas kini terlebih dahulu.")
		return false

	var pck_url: String = str(latest_result.get("pck_url", "")).strip_edges()
	var patch_ver: int = int(latest_result.get("remote_patch_code", 0))
	var pck_size: int = int(latest_result.get("pck_size", 0))
	var pck_sha256: String = normalize_sha256(str(latest_result.get("pck_sha256", "")))

	if not is_valid_https_url(pck_url):
		var bad_msg: String = "Pautan patch .pck tidak sah atau tidak selamat."
		state_message.emit(bad_msg)
		download_finished.emit(false, "patch", bad_msg)
		return false

	if pck_sha256 != "" and not is_valid_sha256(pck_sha256):
		var bad_sha_msg: String = "Format hash SHA-256 patch dalam version.json tidak sah."
		state_message.emit(bad_sha_msg)
		download_finished.emit(false, "patch", bad_sha_msg)
		return false

	_ensure_update_dir()
	_remove_file_if_exists(PATCH_TMP_PATH)

	_expected_pck_size = pck_size
	_expected_pck_sha256 = pck_sha256
	_target_patch_version = patch_ver
	last_sha256_verified = false
	_poll_timer = 0.0
	_speed_timer = 0.0
	_last_sample_bytes = 0
	_last_speed_bps = 0.0
	_last_downloaded_bytes = 0
	_last_total_bytes = pck_size

	_dl_http.download_file = PATCH_TMP_PATH
	var headers: PackedStringArray = PackedStringArray([
		"User-Agent: RoboPathfinder-Updater/1.1"
	])
	var err: int = _dl_http.request(pck_url, headers)
	if err != OK:
		_dl_http.download_file = ""
		var err_msg: String = "Gagal memulakan muat turun patch (kod %d)." % err
		download_finished.emit(false, "patch", err_msg)
		return false

	is_downloading = true
	download_mode = "patch"
	download_progress.emit(0, pck_size, 0.0 if pck_size > 0 else -1.0, 0.0)
	state_message.emit("Memuat turun patch .pck...")
	return true

func cancel_download() -> void:
	if not is_downloading:
		return
	if download_mode == "apk" and has_native_updater():
		if _native_plugin.has_method("cancelApkUpdate"):
			_native_plugin.call("cancelApkUpdate")
		return
	if download_mode == "patch" and _dl_http != null:
		_dl_http.cancel_request()
		_dl_http.download_file = ""
		_remove_file_if_exists(PATCH_TMP_PATH)
	is_downloading = false
	download_mode = ""
	_expected_pck_sha256 = ""
	_last_speed_bps = 0.0
	download_finished.emit(false, "patch", "Muat turun dibatalkan.")

func start_apk_update() -> Dictionary:
	if latest_result.is_empty():
		return {"ok": false, "mode": "none", "message": "Sila semak kemas kini terlebih dahulu."}

	var apk_url: String = str(latest_result.get("apk_url", "")).strip_edges()
	var apk_name: String = str(latest_result.get("remote_apk_name", "")).strip_edges()
	var apk_size: int = int(latest_result.get("apk_size", 0))
	var apk_code: int = int(latest_result.get("remote_apk_code", 0))
	var apk_sha256: String = normalize_sha256(str(latest_result.get("apk_sha256", "")))

	if not is_valid_https_url(apk_url):
		return {"ok": false, "mode": "error", "message": "Pautan APK tidak sah atau tidak tersedia."}

	if apk_sha256 != "" and not is_valid_sha256(apk_sha256):
		return {"ok": false, "mode": "error", "message": "Format hash SHA-256 APK dalam version.json tidak sah."}

	if has_native_updater():
		var file_name: String = "RoboPathfinder-v%s-signed.apk" % (apk_name if apk_name != "" else "latest")
		_last_downloaded_bytes = 0
		_last_total_bytes = apk_size
		_last_speed_bps = 0.0
		last_sha256_verified = false
		apk_ready_install = false
		apk_permission_required = false
		var started: bool = bool(_native_plugin.call("startApkUpdate", apk_url, file_name, str(apk_size), str(apk_code), apk_sha256))
		if started:
			is_downloading = true
			download_mode = "apk"
			download_progress.emit(0, apk_size, 0.0 if apk_size > 0 else -1.0, 0.0)
			return {
				"ok": true,
				"mode": "native",
				"message": "Muat turun APK latar belakang bermula. Terus berjalan walaupun skrin padam, disahkan SHA-256 & auto-install apabila siap."
			}
		return {"ok": false, "mode": "error", "message": "Gagal memulakan servis muat turun latar belakang."}

	var shell_err: int = OS.shell_open(apk_url)
	if shell_err == OK:
		return {
			"ok": true,
			"mode": "browser",
			"message": "Pelayar dibuka untuk memuat turun APK (plugin natif belum aktif dalam binaan ini)."
		}
	return {"ok": false, "mode": "error", "message": "Gagal membuka pautan muat turun APK (kod %d)." % shell_err}

func open_install_permission_settings() -> void:
	if has_native_updater() and _native_plugin.has_method("openInstallPermissionSettings"):
		_native_plugin.call("openInstallPermissionSettings")

func trigger_pending_install() -> bool:
	if has_native_updater() and _native_plugin.has_method("triggerPendingInstall"):
		return bool(_native_plugin.call("triggerPendingInstall"))
	return false

func is_valid_https_url(url: String) -> bool:
	var trimmed: String = url.strip_edges()
	if not trimmed.begins_with("https://"):
		return false
	var rest: String = trimmed.substr(8)
	var slash_pos: int = rest.find("/")
	var q_pos: int = rest.find("?")
	var end_pos: int = rest.length()
	if slash_pos >= 0 and slash_pos < end_pos:
		end_pos = slash_pos
	if q_pos >= 0 and q_pos < end_pos:
		end_pos = q_pos
	var host: String = rest.substr(0, end_pos).to_lower()
	if host == "github.com" or host == "raw.githubusercontent.com":
		return true
	if host.ends_with(".github.com") or host.ends_with(".githubusercontent.com"):
		return true
	return false

func parse_version_to_code(ver_str: String) -> int:
	var cleaned: String = ver_str.strip_edges().to_lower()
	cleaned = cleaned.trim_prefix("patch-v")
	cleaned = cleaned.trim_prefix("v")
	var parts: PackedStringArray = cleaned.split(".")
	if parts.size() < 3:
		return 1
	var maj: int = int(parts[0])
	var min_v: int = int(parts[1])
	var pat: int = int(parts[2])
	if maj == 1 and min_v == 0:
		return 100 if pat == 0 else maxi(1, pat)
	return maxi(1, maj * 100 + min_v * 10 + pat)

static func format_bytes(num_bytes: int) -> String:
	if num_bytes <= 0:
		return "0 B"
	if num_bytes < 1024:
		return "%d B" % num_bytes
	if num_bytes < 1048576:
		return "%.1f KB" % (float(num_bytes) / 1024.0)
	return "%.2f MB" % (float(num_bytes) / 1048576.0)

# --- Pengendali Event Native Android (RoboUpdater) ---

func _on_native_updater_event(payload_json: String) -> void:
	var parsed: Variant = JSON.parse_string(payload_json)
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed as Dictionary
	var ev: String = str(data.get("event", ""))
	var msg: String = str(data.get("message", ""))

	match ev:
		"progress":
			is_downloading = true
			download_mode = "apk"
			apk_ready_install = false
			apk_permission_required = false
			var dl: int = int(data.get("downloaded", 0))
			var tot: int = int(data.get("total", 0))
			var pct: float = float(data.get("percent", -1.0))
			var spd: float = float(data.get("speed_bps", 0.0))
			_last_downloaded_bytes = dl
			_last_total_bytes = tot
			_last_speed_bps = spd
			download_progress.emit(dl, tot, pct, spd)
		"verifying":
			is_downloading = true
			download_mode = "apk"
			state_message.emit(msg if msg != "" else "Mengesahkan integriti & SHA-256 fail APK...")
		"permission_needed":
			is_downloading = false
			download_mode = ""
			apk_ready_install = true
			apk_permission_required = true
			last_sha256_verified = bool(data.get("sha256_verified", last_sha256_verified))
			install_permission_needed.emit(msg)
			download_finished.emit(false, "apk_permission", msg)
		"installing":
			is_downloading = false
			download_mode = ""
			apk_ready_install = true
			apk_permission_required = false
			apk_ready_to_install.emit(msg if msg != "" else "Membuka pemasang APK sistem...")
		"ready_background":
			is_downloading = false
			download_mode = ""
			apk_ready_install = true
			apk_permission_required = false
			last_sha256_verified = bool(data.get("sha256_verified", false))
			apk_ready_to_install.emit(msg if msg != "" else "APK siap dipasang!")
			download_finished.emit(true, "apk", msg)
		"completed":
			is_downloading = false
			download_mode = ""
			apk_ready_install = true
			apk_permission_required = false
			last_sha256_verified = bool(data.get("sha256_verified", false))
			download_progress.emit(_last_total_bytes, _last_total_bytes, 100.0, _last_speed_bps)
			download_finished.emit(true, "apk", msg)
		"cancelled":
			is_downloading = false
			download_mode = ""
			_last_speed_bps = 0.0
			download_finished.emit(false, "apk", msg if msg != "" else "Muat turun APK dibatalkan.")
		"error":
			is_downloading = false
			download_mode = ""
			_last_speed_bps = 0.0
			download_finished.emit(false, "apk", msg if msg != "" else "Ralat memuat turun APK.")

# --- Pengendali HTTP ---

func _on_check_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	is_checking = false
	has_checked_session = true

	if result != HTTPRequest.RESULT_SUCCESS:
		var net_msg: String = "Tiada sambungan internet atau pelayan tidak dapat dicapai."
		if result == HTTPRequest.RESULT_TIMEOUT:
			net_msg = "Semakan tamat masa. Sila cuba semula apabila rangkaian stabil."
		var err_res: Dictionary = {
			"ok": false,
			"status": "error",
			"silent": _silent_check,
			"message": net_msg
		}
		latest_result = err_res
		check_completed.emit(err_res)
		return

	if response_code != 200:
		var http_res: Dictionary = {
			"ok": false,
			"status": "error",
			"silent": _silent_check,
			"message": "Gagal membaca version.json dari GitHub (HTTP %d)." % response_code
		}
		latest_result = http_res
		check_completed.emit(http_res)
		return

	var text: String = body.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		var parse_res: Dictionary = {
			"ok": false,
			"status": "error",
			"silent": _silent_check,
			"message": "Format fail version.json di GitHub tidak sah."
		}
		latest_result = parse_res
		check_completed.emit(parse_res)
		return

	var remote: Dictionary = parsed as Dictionary
	var remote_apk_code: int = int(remote.get("apkVersionCode", remote.get("versionCode", 0)))
	var remote_apk_name: String = str(remote.get("apkVersionName", remote.get("versionName", ""))).strip_edges()
	var remote_latest: String = str(remote.get("latestVersion", remote_apk_name)).strip_edges()
	var apk_url: String = str(remote.get("apkUrl", remote.get("downloadUrl", ""))).strip_edges()
	var apk_size: int = int(remote.get("size", 0))
	var apk_sha256: String = normalize_sha256(str(remote.get("apkSha256", "")))
	var remote_patch_code: int = int(remote.get("patchVersion", 0))
	var pck_url: String = str(remote.get("pckUrl", "")).strip_edges()
	var pck_size: int = int(remote.get("pckSize", 0))
	var pck_sha256: String = normalize_sha256(str(remote.get("pckSha256", "")))
	var release_notes: String = str(remote.get("releaseNotes", "")).strip_edges()
	var updated_at: String = str(remote.get("updatedAt", "")).strip_edges()

	var effective_patch: int = get_effective_patch_code()
	var status: String = "up_to_date"
	var msg: String = "Aplikasi anda sudah berada pada versi terkini."

	if remote_apk_code > local_apk_code and apk_url != "":
		status = "apk_update"
		msg = "Versi APK baharu tersedia: v%s" % (remote_apk_name if remote_apk_name != "" else remote_latest)
	elif pck_url != "" and remote_patch_code > effective_patch:
		status = "patch_update"
		msg = "Kemas kini kecil (.pck) baharu tersedia: Patch v%s" % (remote_latest if remote_latest != "" else str(remote_patch_code))

	var final_res: Dictionary = {
		"ok": true,
		"status": status,
		"silent": _silent_check,
		"message": msg,
		"local_apk_name": local_apk_version_name,
		"local_apk_code": local_apk_code,
		"loaded_patch_version": loaded_patch_version,
		"remote_apk_code": remote_apk_code,
		"remote_apk_name": remote_apk_name,
		"remote_latest": remote_latest,
		"apk_url": apk_url,
		"apk_size": apk_size,
		"apk_sha256": apk_sha256,
		"remote_patch_code": remote_patch_code,
		"pck_url": pck_url,
		"pck_size": pck_size,
		"pck_sha256": pck_sha256,
		"release_notes": release_notes if release_notes != "" else "Penambahbaikan kestabilan dan prestasi permainan.",
		"updated_at": updated_at
	}
	latest_result = final_res
	check_completed.emit(final_res)

func _on_download_request_completed(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	is_downloading = false
	download_mode = ""
	if _dl_http != null:
		_dl_http.download_file = ""

	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_remove_file_if_exists(PATCH_TMP_PATH)
		_expected_pck_sha256 = ""
		var fail_msg: String = "Muat turun patch gagal (HTTP %d)." % response_code
		if result == HTTPRequest.RESULT_TIMEOUT:
			fail_msg = "Muat turun patch tamat masa. Sila cuba lagi."
		elif result != HTTPRequest.RESULT_SUCCESS:
			fail_msg = "Muat turun patch terputus (kod %d). Sila cuba semula." % result
		download_finished.emit(false, "patch", fail_msg)
		return

	if not _is_valid_pck_file(PATCH_TMP_PATH, _expected_pck_size):
		_remove_file_if_exists(PATCH_TMP_PATH)
		_expected_pck_sha256 = ""
		download_finished.emit(false, "patch", "Fail patch yang dimuat turun tidak lengkap atau rosak.")
		return

	state_message.emit("Mengesahkan integriti SHA-256 patch .pck...")
	var actual_sha: String = normalize_sha256(FileAccess.get_sha256(PATCH_TMP_PATH))
	var sha_verified: bool = false
	if _expected_pck_sha256 != "":
		if actual_sha == "" or actual_sha != _expected_pck_sha256:
			_remove_file_if_exists(PATCH_TMP_PATH)
			_expected_pck_sha256 = ""
			download_finished.emit(false, "patch", "Pengesahan SHA-256 patch gagal! Fail dipadam demi keselamatan.")
			return
		sha_verified = true

	_remove_file_if_exists(PATCH_PATH)
	var abs_tmp: String = ProjectSettings.globalize_path(PATCH_TMP_PATH)
	var abs_dst: String = ProjectSettings.globalize_path(PATCH_PATH)
	var rename_err: int = DirAccess.rename_absolute(abs_tmp, abs_dst)
	if rename_err != OK:
		_remove_file_if_exists(PATCH_TMP_PATH)
		_expected_pck_sha256 = ""
		download_finished.emit(false, "patch", "Gagal menyimpan fail patch ke storan (kod %d)." % rename_err)
		return

	loaded_patch_version = _target_patch_version
	pending_patch_version = _target_patch_version
	patch_ready_to_restart = true
	last_sha256_verified = sha_verified
	last_patch_error = ""
	_expected_pck_sha256 = ""

	var new_state: Dictionary = {
		"base_apk_code": local_apk_code,
		"base_apk_version": local_apk_version_name,
		"patch_version": _target_patch_version,
		"patch_sha256": actual_sha,
		"boot_pending": false,
		"last_error": ""
	}
	_save_state(new_state)

	download_progress.emit(_last_total_bytes, _last_total_bytes, 100.0, _last_speed_bps)
	var ok_msg: String = "Patch #%d disahkan (SHA-256 ✓)! Tutup dan buka semula aplikasi untuk mengaktifkannya." % _target_patch_version
	if not sha_verified:
		ok_msg = "Patch #%d siap dimuat turun! Tutup dan buka semula aplikasi untuk mengaktifkannya." % _target_patch_version
	download_finished.emit(true, "patch", ok_msg)

# --- Pengurusan Patch Permulaan & Keselamatan ---

func _load_saved_patch_at_boot() -> void:
	if not FileAccess.file_exists(PATCH_PATH):
		return

	var state: Dictionary = _read_state()
	var saved_base_code: int = int(state.get("base_apk_code", -1))

	if saved_base_code != local_apk_code:
		_remove_file_if_exists(PATCH_PATH)
		_save_state({
			"base_apk_code": local_apk_code,
			"base_apk_version": local_apk_version_name,
			"patch_version": 0,
			"patch_sha256": "",
			"boot_pending": false,
			"last_error": ""
		})
		return

	if bool(state.get("boot_pending", false)):
		_remove_file_if_exists(PATCH_PATH)
		last_patch_error = "Patch sebelum ini gagal dimuatkan dan telah dipulihkan ke versi asal."
		_save_state({
			"base_apk_code": local_apk_code,
			"base_apk_version": local_apk_version_name,
			"patch_version": 0,
			"patch_sha256": "",
			"boot_pending": false,
			"last_error": last_patch_error
		})
		return

	if not _is_valid_pck_file(PATCH_PATH, 0):
		_remove_file_if_exists(PATCH_PATH)
		_save_state({
			"base_apk_code": local_apk_code,
			"base_apk_version": local_apk_version_name,
			"patch_version": 0,
			"patch_sha256": "",
			"boot_pending": false,
			"last_error": ""
		})
		return

	var saved_sha: String = normalize_sha256(str(state.get("patch_sha256", "")))
	if saved_sha != "" and is_valid_sha256(saved_sha):
		var actual_boot_sha: String = normalize_sha256(FileAccess.get_sha256(PATCH_PATH))
		if actual_boot_sha == "" or actual_boot_sha != saved_sha:
			_remove_file_if_exists(PATCH_PATH)
			last_patch_error = "Integriti SHA-256 patch rosak dan telah dipulihkan ke versi asal."
			_save_state({
				"base_apk_code": local_apk_code,
				"base_apk_version": local_apk_version_name,
				"patch_version": 0,
				"patch_sha256": "",
				"boot_pending": false,
				"last_error": last_patch_error
			})
			return

	state["boot_pending"] = true
	_save_state(state)

	var ok: bool = ProjectSettings.load_resource_pack(PATCH_PATH, true)
	if ok:
		patch_active = true
		loaded_patch_version = int(state.get("patch_version", 0))
	else:
		_remove_file_if_exists(PATCH_PATH)
		last_patch_error = "Fail patch tidak serasi dan telah dinyahaktifkan."
		_save_state({
			"base_apk_code": local_apk_code,
			"base_apk_version": local_apk_version_name,
			"patch_version": 0,
			"patch_sha256": "",
			"boot_pending": false,
			"last_error": last_patch_error
		})

func _confirm_boot_ok() -> void:
	if not patch_active:
		return
	var state: Dictionary = _read_state()
	if bool(state.get("boot_pending", false)):
		state["boot_pending"] = false
		_save_state(state)

func _is_valid_pck_file(path: String, expected_size: int) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var f_len: int = f.get_length()
	if f_len < MIN_PCK_BYTES:
		f.close()
		return false
	if expected_size > 0 and f_len != expected_size:
		f.close()
		return false
	var magic: PackedByteArray = f.get_buffer(4)
	f.close()
	if magic.size() < 4:
		return false
	return magic[0] == 71 and magic[1] == 68 and magic[2] == 80 and magic[3] == 67

func _get_file_size(path: String) -> int:
	if not FileAccess.file_exists(path):
		return 0
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var sz: int = f.get_length()
	f.close()
	return maxi(0, sz)

func _ensure_update_dir() -> void:
	var abs_dir: String = ProjectSettings.globalize_path(UPDATE_DIR)
	if not DirAccess.dir_exists_absolute(abs_dir):
		DirAccess.make_dir_recursive_absolute(abs_dir)

func _remove_file_if_exists(path: String) -> void:
	if FileAccess.file_exists(path):
		var abs_p: String = ProjectSettings.globalize_path(path)
		DirAccess.remove_absolute(abs_p)

func _read_state() -> Dictionary:
	if not FileAccess.file_exists(STATE_PATH):
		return {}
	var f: FileAccess = FileAccess.open(STATE_PATH, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}

func _save_state(data: Dictionary) -> void:
	_ensure_update_dir()
	var f: FileAccess = FileAccess.open(STATE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data, "  "))
	f.close()
