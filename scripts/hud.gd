class_name Hud
extends Control

## Run readout: a stat panel top-left, the clock and the boss bar centred,
## quests and the pause button top-right.

signal pause_pressed

const LOW_ENERGY := 10.0

@onready var _energy: Label = $Panel/Rows/Top/Energy
@onready var _timer: Label = $Clock
@onready var _membrane: ProgressBar = $Panel/Rows/Membrane
@onready var _stats: Label = $Panel/Rows/Stats
@onready var _extras: Label = $Panel/Rows/Extras
@onready var _quest: Label = $Quest
@onready var _boss_box: VBoxContainer = $Boss
@onready var _boss_bar: ProgressBar = $Boss/Bar
@onready var _pause: Button = $Pause


func _ready() -> void:
	visible = false
	_pause.pressed.connect(func() -> void: pause_pressed.emit())
	_boss_box.visible = false
	_style_bar(_membrane, Color(0.42, 0.78, 0.72))
	_style_bar(_boss_bar, Color(0.86, 0.34, 0.32))


func _style_bar(bar: ProgressBar, fill: Color) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.07, 0.11, 0.55)
	bg.set_corner_radius_all(5)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	fg.set_corner_radius_all(5)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fg)


static func clock(seconds: float) -> String:
	var total := int(maxf(0.0, seconds))
	return "%d:%02d" % [total / 60, total % 60]


func set_readout(cell_size: int, points: int, energy: float, strands: int,
		elapsed: float) -> void:
	_energy.text = "%d" % int(energy)
	_energy.modulate = Color(1.0, 0.45, 0.35) if energy <= LOW_ENERGY else Color.WHITE
	_timer.text = clock(elapsed)
	_stats.text = "SIZE %d     DNA %d     EVO %d" % [cell_size, strands, points]


func set_vitals(integrity: float, max_integrity: float, phosphorus: int,
		per_repair: int, drain: float, dash := "") -> void:
	_membrane.max_value = maxf(max_integrity, 0.01)
	_membrane.value = clampf(integrity, 0.0, max_integrity)
	_extras.text = "MEMBRANE %d%%    P %d/%d    BURN %.1f/s    %s" % [
		int(round(integrity / maxf(max_integrity, 0.01) * 100.0)),
		phosphorus, per_repair, drain, dash]


func set_quest(text: String, progress: int, target: int) -> void:
	_quest.text = "%s   %d/%d" % [text, progress, target] if text != "" else ""


func set_boss(active: bool, health := 0.0) -> void:
	_boss_box.visible = active
	if active:
		_boss_bar.value = clampf(health, 0.0, 1.0)
