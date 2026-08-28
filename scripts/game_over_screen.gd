class_name GameOverScreen
extends Control

## Results panel. The evolution points earned fly off the cell as little DNA
## helices and land on the counter, which ticks up as they arrive.

signal restart_pressed
signal menu_pressed

const FLIGHT_ICONS := 12
const FLIGHT_TIME := 0.55
const ICON_SIZE := 26.0

@onready var _title: Label = $Center/Box/Title
@onready var _points: Label = $Center/Box/Banked/Amount
@onready var _counter_icon: Control = $Center/Box/Banked/Icon
@onready var _again: Button = $Center/Box/Buttons/AgainButton
@onready var _menu: Button = $Center/Box/Buttons/MenuButton

var _flight: Control
var _shown := 0
var _target := 0


func _ready() -> void:
	_again.pressed.connect(func() -> void: restart_pressed.emit())
	_menu.pressed.connect(func() -> void: menu_pressed.emit())
	_flight = Control.new()
	_flight.name = "Flight"
	_flight.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flight)
	visible = false


func show_result(points: int, title := "ABSORBED", from_screen := Vector2.INF) -> void:
	_title.text = title
	_target = points
	_shown = 0
	_points.text = "0"
	modulate.a = 0.0
	visible = true
	create_tween().tween_property(self, "modulate:a", 1.0, 0.4)

	if points > 0:
		# Wait a frame so the counter has a real position to fly toward.
		_launch.call_deferred(from_screen)


func _launch(from_screen: Vector2) -> void:
	for c in _flight.get_children():
		c.queue_free()

	var origin := from_screen
	if origin == Vector2.INF:
		origin = size * 0.5
	var destination: Vector2 = _counter_icon.global_position \
		+ _counter_icon.size * 0.5 - Vector2(ICON_SIZE, ICON_SIZE) * 0.5

	var per_icon := int(ceil(float(_target) / float(FLIGHT_ICONS)))
	for i in FLIGHT_ICONS:
		var icon := DnaIcon.new()
		icon.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		icon.size = Vector2(ICON_SIZE, ICON_SIZE)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Scatter them off the cell so they don't fly as one blob.
		var spread := Vector2(randf_range(-46.0, 46.0), randf_range(-46.0, 46.0))
		icon.position = origin - Vector2(ICON_SIZE, ICON_SIZE) * 0.5 + spread
		_flight.add_child(icon)

		var delay := float(i) * 0.055
		var t := icon.create_tween()
		t.set_parallel(true)
		t.tween_property(icon, "position", destination, FLIGHT_TIME) \
			.set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		t.tween_property(icon, "scale", Vector2(0.55, 0.55), FLIGHT_TIME) \
			.set_delay(delay)
		t.chain().tween_callback(func() -> void:
			_credit(per_icon)
			icon.queue_free())


func _credit(amount: int) -> void:
	_shown = mini(_target, _shown + amount)
	_points.text = "%d" % _shown
	var pop := create_tween()
	pop.tween_property(_counter_icon, "scale", Vector2(1.16, 1.16), 0.07)
	pop.tween_property(_counter_icon, "scale", Vector2.ONE, 0.12)


func dismiss() -> void:
	visible = false
	for c in _flight.get_children():
		c.queue_free()
