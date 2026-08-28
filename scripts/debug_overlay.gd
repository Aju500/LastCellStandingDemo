class_name DebugOverlay
extends Control

## Backtick opens it. Context-sensitive: on the menu it buys organelles, in a
## run it fiddles with the cell. Self-documenting so there's nothing to memorise.

const PANEL := Color(0.02, 0.03, 0.06, 0.86)
const ACCENT := Color(0.45, 0.95, 0.70)

var director: Node = null      # the Game node

var _body: Label
var _title: Label
var _selection := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -430.0
	panel.offset_top = -190.0
	panel.offset_right = -24.0
	panel.offset_bottom = 190.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL
	sb.border_color = ACCENT
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 20)
	_title.add_theme_color_override("font_color", ACCENT)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_title)

	_body = Label.new()
	_body.add_theme_font_size_override("font_size", 15)
	_body.add_theme_color_override("font_color", Color(0.88, 0.92, 0.96))
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_body)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key := (event as InputEventKey).keycode

	if key == KEY_QUOTELEFT:
		visible = not visible
		_selection = 0
		_refresh()
		get_viewport().set_input_as_handled()
		return

	if not visible or director == null:
		return

	var digit := _digit(key)
	if director.state == director.State.MENU:
		_menu_keys(key, digit)
	elif director.state == director.State.PLAYING:
		_run_keys(digit)
	_refresh()


func _digit(key: int) -> int:
	if key >= KEY_1 and key <= KEY_9:
		return key - KEY_1 + 1
	return 0


func _menu_keys(key: int, digit: int) -> void:
	var list := Organelles.catalog()
	if digit >= 1 and digit <= list.size():
		_selection = digit - 1
		get_viewport().set_input_as_handled()
	elif key == KEY_ENTER or key == KEY_KP_ENTER:
		var o: Dictionary = list[_selection]
		var menu = director.menu
		if not menu.data.owned.has(o.id):
			menu.data.points = maxf(menu.data.points, float(o.cost))
			menu.buy(o.id)
		else:
			menu.equip(o.id)
		get_viewport().set_input_as_handled()


func _run_keys(digit: int) -> void:
	var p = director.player
	if p == null:
		return
	match digit:
		1: p.radius = maxf(12.0, p.radius * 0.8)
		2: p.radius = minf(900.0, p.radius * 1.25)
		3: p.dna.break_strand()
		4: p.dna.add_strand()
		5: p.evolution_points += 250.0
		6: p.energy += 50.0
		7:
			p.integrity = p.max_integrity
		8:
			# Skip the wait: jump the clock to the Cluster's arrival.
			director._run_time = maxf(director._run_time, director.BOSS_TIME)
		9:
			director.spawn_boss()
		_:
			return
	get_viewport().set_input_as_handled()


func _refresh() -> void:
	if not visible:
		return
	if director == null:
		_title.text = "DEBUG"
		_body.text = "no director"
		return

	if director.state == director.State.MENU:
		_title.text = "DEBUG  --  MENU"
		var lines := ["number keys select, ENTER buys + equips (free)", ""]
		var list := Organelles.catalog()
		for i in list.size():
			var o: Dictionary = list[i]
			var mark := ">" if i == _selection else " "
			var owned := "equipped" if director.menu.data.equipped.has(o.id) \
				else ("owned" if director.menu.data.owned.has(o.id) else "%d pts" % int(o.cost))
			lines.append("%s %d  %-14s %s" % [mark, i + 1, o.title, owned])
		_body.text = "\n".join(lines)
	elif director.state == director.State.PLAYING:
		_title.text = "DEBUG  --  RUN"
		var p = director.player
		_body.text = "\n".join([
			"1  size  -20%%      2  size  +25%%",
			"3  break a strand   4  mend a strand",
			"5  +250 evolution   6  +50 energy",
			"7  heal membrane     8  skip to boss time",
			"9  spawn the Cluster now",
			"",
			"size %.0f   dna %d   energy %.0f   ep %.0f" % [
				p.radius, p.strands_left(), p.energy, p.evolution_points],
			"clock %s   boss %s   N %d" % [
				Hud.clock(director._run_time),
				"yes" if is_instance_valid(director.boss) else "no",
				director.run_nitrogen],
		])
	else:
		_title.text = "DEBUG"
		_body.text = "open the menu or start a run"


func _process(_delta: float) -> void:
	if visible and director != null and director.state == director.State.PLAYING:
		_refresh()
