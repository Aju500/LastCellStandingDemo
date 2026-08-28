class_name PauseScreen
extends Control

## Mid-run pause: shows the active objective and offers a way out.

signal resumed
signal quit_run

@onready var _quest: Label = $Center/Box/Quest
@onready var _detail: Label = $Center/Box/Detail
@onready var _resume: Button = $Center/Box/Buttons/Resume
@onready var _quit: Button = $Center/Box/Buttons/Quit


func _ready() -> void:
	visible = false
	_resume.pressed.connect(func() -> void: resumed.emit())
	_quit.pressed.connect(func() -> void: quit_run.emit())


func show_paused(quest: Dictionary, progress: int, banked_n: int, elapsed: float) -> void:
	if quest.is_empty():
		_quest.text = "No active objective"
		_detail.text = ""
	else:
		_quest.text = quest.text
		_detail.text = "%d / %d      reward  %d nitrogen  +  %d evolution" % [
			progress, quest.target, quest.nitrogen, quest.points]
	$Center/Box/Banked.text = "Run time %s      Nitrogen carried %d" % [
		Hud.clock(elapsed), banked_n]
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.18)


func dismiss() -> void:
	visible = false
