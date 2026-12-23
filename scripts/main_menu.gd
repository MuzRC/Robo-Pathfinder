extends Control

@onready var version_label: Label = $SafeArea/VBoxContainer/Footer/VersionLabel
@onready var status_label: Label = $SafeArea/VBoxContainer/StatusLabel
@onready var btn_play: Button = $SafeArea/VBoxContainer/ButtonsBox/PlayButton
@onready var btn_levels: Button = $SafeArea/VBoxContainer/ButtonsBox/LevelsButton
@onready var btn_update: Button = $SafeArea/VBoxContainer/ButtonsBox/UpdateButton
@onready var btn_exit: Button = $SafeArea/VBoxContainer/ButtonsBox/ExitButton

var _bob_time: float = 0.0
@onready var robot_card: Control = $SafeArea/VBoxContainer/HeroBox/RobotBadge

func _ready() -> void:
	var app_ver: String = str(ProjectSettings.get_setting("application/config/version", "1.0.0"))
	version_label.text = "v%s • MuzRC" % app_ver
	status_label.text = "Sedia untuk memulakan misi!"

	btn_play.pressed.connect(_on_play_pressed)
	btn_levels.pressed.connect(_on_levels_pressed)
	btn_update.pressed.connect(_on_update_pressed)
	btn_exit.pressed.connect(_on_exit_pressed)

func _process(delta: float) -> void:
	_bob_time += delta
	if robot_card != null:
		robot_card.position.y = sin(_bob_time * 2.4) * 6.0

func _on_play_pressed() -> void:
	status_label.text = "Paparan permainan (Fasa 2) sedang dibangunkan."

func _on_levels_pressed() -> void:
	status_label.text = "Senarai tahap (levels.json) akan disambungkan pada Fasa 2."

func _on_update_pressed() -> void:
	status_label.text = "Sistem kemas kini manual & auto-install akan disambung pada Fasa 3."

func _on_exit_pressed() -> void:
	get_tree().quit()
