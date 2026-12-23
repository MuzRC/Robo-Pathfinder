extends Node

const SAMPLE_RATE: int = 22050
const SETTINGS_PATH: String = "user://audio_settings.json"
const POOL_SIZE: int = 4

var muted: bool = false

var _players: Array[AudioStreamPlayer] = []
var _pool_index: int = 0
var _streams: Dictionary = {}

func _ready() -> void:
	_load_settings()
	for i: int in range(POOL_SIZE):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_players.append(p)
	_build_streams()

func _load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		return
	var file: FileAccess = FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		muted = bool((parsed as Dictionary).get("muted", false))

func _save_settings() -> void:
	var file: FileAccess = FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify({"muted": muted}))
	file.close()

func toggle_mute() -> bool:
	muted = not muted
	_save_settings()
	if not muted:
		play_sfx("tap")
	return muted

func play_sfx(sfx_name: String) -> void:
	if muted:
		return
	if not _streams.has(sfx_name):
		return
	if _players.is_empty():
		return
	var player: AudioStreamPlayer = _players[_pool_index]
	_pool_index = (_pool_index + 1) % _players.size()
	player.stream = _streams[sfx_name] as AudioStreamWAV
	player.play()

func _build_streams() -> void:
	_streams["tap"] = _make_tone(640.0, 680.0, 0.055, 0.22, "sine")
	_streams["step"] = _make_tone(240.0, 390.0, 0.095, 0.26, "triangle")
	_streams["turn"] = _make_tone(420.0, 320.0, 0.07, 0.20, "sine")
	_streams["star"] = _make_sequence([
		{"f0": 784.0, "f1": 880.0, "dur": 0.08, "amp": 0.28, "wave": "sine"},
		{"f0": 1046.5, "f1": 1174.6, "dur": 0.14, "amp": 0.30, "wave": "sine"}
	])
	_streams["switch_on"] = _make_sequence([
		{"f0": 523.25, "f1": 659.25, "dur": 0.07, "amp": 0.25, "wave": "triangle"},
		{"f0": 783.99, "f1": 987.77, "dur": 0.13, "amp": 0.28, "wave": "sine"}
	])
	_streams["bump"] = _make_tone(175.0, 75.0, 0.22, 0.36, "saw")
	_streams["crumble"] = _make_sequence([
		{"f0": 260.0, "f1": 150.0, "dur": 0.07, "amp": 0.26, "wave": "saw"},
		{"f0": 135.0, "f1": 68.0, "dur": 0.16, "amp": 0.28, "wave": "triangle"}
	])
	_streams["teleport"] = _make_sequence([
		{"f0": 320.0, "f1": 980.0, "dur": 0.12, "amp": 0.24, "wave": "sine"},
		{"f0": 980.0, "f1": 520.0, "dur": 0.13, "amp": 0.22, "wave": "triangle"}
	])
	_streams["hint"] = _make_sequence([
		{"f0": 659.25, "f1": 783.99, "dur": 0.075, "amp": 0.22, "wave": "sine"},
		{"f0": 987.77, "f1": 1046.5, "dur": 0.11, "amp": 0.24, "wave": "sine"}
	])
	_streams["win"] = _make_sequence([
		{"f0": 523.25, "f1": 523.25, "dur": 0.10, "amp": 0.28, "wave": "triangle"},
		{"f0": 659.25, "f1": 659.25, "dur": 0.10, "amp": 0.28, "wave": "triangle"},
		{"f0": 783.99, "f1": 783.99, "dur": 0.11, "amp": 0.30, "wave": "triangle"},
		{"f0": 1046.5, "f1": 1046.5, "dur": 0.30, "amp": 0.32, "wave": "sine"}
	])
	_streams["delete"] = _make_tone(330.0, 210.0, 0.065, 0.18, "triangle")

func _sample_wave(phase: float, wave: String) -> float:
	var s: float = sin(phase)
	match wave:
		"triangle":
			return (2.0 / PI) * asin(clampf(s, -1.0, 1.0))
		"saw":
			var frac: float = fmod(phase / TAU, 1.0)
			if frac < 0.0:
				frac += 1.0
			return (frac * 2.0) - 1.0
		_:
			return s

func _make_tone(f0: float, f1: float, duration: float, amp: float, wave: String) -> AudioStreamWAV:
	return _make_sequence([{"f0": f0, "f1": f1, "dur": duration, "amp": amp, "wave": wave}])

func _make_sequence(segments: Array[Dictionary]) -> AudioStreamWAV:
	var pcm_bytes: PackedByteArray = PackedByteArray()
	var phase: float = 0.0

	for seg: Dictionary in segments:
		var f0: float = float(seg.get("f0", 440.0))
		var f1: float = float(seg.get("f1", f0))
		var dur: float = float(seg.get("dur", 0.1))
		var amp: float = float(seg.get("amp", 0.25))
		var wave: String = str(seg.get("wave", "sine"))
		var count: int = maxi(1, int(round(dur * float(SAMPLE_RATE))))
		var attack: int = maxi(1, int(float(count) * 0.08))
		var release: int = maxi(1, int(float(count) * 0.22))

		for i: int in range(count):
			var t: float = float(i) / float(maxi(1, count - 1))
			var freq: float = lerpf(f0, f1, t)
			phase += TAU * freq / float(SAMPLE_RATE)

			var env: float = 1.0
			if i < attack:
				env = float(i) / float(attack)
			elif i > count - release:
				env = float(count - i) / float(release)

			var sample_f: float = _sample_wave(phase, wave) * amp * env
			var sample_i: int = int(clampf(sample_f * 32767.0, -32767.0, 32767.0))
			if sample_i < 0:
				sample_i += 65536
			pcm_bytes.append(sample_i & 0xFF)
			pcm_bytes.append((sample_i >> 8) & 0xFF)

	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.stereo = false
	stream.loop_mode = AudioStreamWAV.LOOP_DISABLED
	stream.data = pcm_bytes
	return stream
