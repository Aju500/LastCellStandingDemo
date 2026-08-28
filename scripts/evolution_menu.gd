class_name EvolutionMenu
extends Control

## Between-run hub: spend evolution points on organelles, slot them into the
## base cell, then dive back in. Built in code because the shop contents are
## driven entirely by the catalogue.

signal start_requested
signal data_changed          # something was bought or slotted; persist it

const CARD_SIZE := Vector2(190, 132)
const SLOT_SIZE := Vector2(84, 84)
const PANEL_BG := Color(0.03, 0.05, 0.09, 0.42)

var data := SaveGame.blank()

var _tab := Organelles.Category.MOBILITY
var _preview: CellPreview
var _points_label: Label
var _nitrogen_label: Label
var _quest_label: Label
var _shop_row: HBoxContainer
var _tab_row: HBoxContainer
var _slot_row: GridContainer
var _slot_label: Label
var _notice: Label
var _notice_timer := 0.0
var _info: PanelContainer
var _info_body: VBoxContainer


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func configure(save: Dictionary) -> void:
	data = save
	refresh()


# ---------------------------------------------------------------- layout

func _build() -> void:
	# --- points, top left ---
	var points_box := HBoxContainer.new()
	points_box.position = Vector2(28, 22)
	points_box.add_theme_constant_override("separation", 10)
	points_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(points_box)

	var icon := DnaIcon.new()
	icon.custom_minimum_size = Vector2(34, 34)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	points_box.add_child(icon)

	_points_label = Label.new()
	_points_label.add_theme_font_size_override("font_size", 26)
	_points_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_points_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	points_box.add_child(_points_label)

	_nitrogen_label = Label.new()
	_nitrogen_label.add_theme_font_size_override("font_size", 22)
	_nitrogen_label.add_theme_color_override("font_color", Color(0.20, 0.72, 0.38))
	_nitrogen_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_nitrogen_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	points_box.add_child(_nitrogen_label)

	_notice = Label.new()
	_notice.position = Vector2(28, 64)
	_notice.add_theme_font_size_override("font_size", 16)
	_notice.add_theme_color_override("font_color", Color(0.86, 0.44, 0.40))
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notice)

	# --- the cell, left of centre so the slot panel has room ---
	_preview = CellPreview.new()
	_preview.set_anchors_preset(Control.PRESET_FULL_RECT)
	_preview.offset_left = 120.0
	_preview.offset_top = 70.0
	_preview.offset_right = -340.0
	_preview.offset_bottom = -280.0
	add_child(_preview)

	# --- equipped slots, right side ---
	var right := VBoxContainer.new()
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.anchor_left = 1.0
	right.anchor_right = 1.0
	right.offset_left = -268.0
	right.offset_top = 84.0
	right.offset_right = -32.0
	right.offset_bottom = 400.0
	right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	right.add_theme_constant_override("separation", 14)
	add_child(right)

	_slot_label = Label.new()
	_slot_label.add_theme_font_size_override("font_size", 16)
	_slot_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_slot_label)

	_slot_row = GridContainer.new()
	_slot_row.columns = 2
	_slot_row.add_theme_constant_override("h_separation", 12)
	_slot_row.add_theme_constant_override("v_separation", 12)
	right.add_child(_slot_row)

	var start := Button.new()
	start.text = "START"
	start.custom_minimum_size = Vector2(236, 68)
	start.pressed.connect(func() -> void: start_requested.emit())
	right.add_child(start)

	var quest_head := Label.new()
	quest_head.text = "OBJECTIVE"
	quest_head.add_theme_font_size_override("font_size", 14)
	quest_head.add_theme_color_override("font_color", Color(0.45, 0.52, 0.62))
	quest_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(quest_head)

	_quest_label = Label.new()
	_quest_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_label.custom_minimum_size = Vector2(236, 0)
	_quest_label.add_theme_font_size_override("font_size", 16)
	_quest_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(_quest_label)

	# --- shop along the bottom ---
	var shop := VBoxContainer.new()
	shop.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	shop.anchor_top = 1.0
	shop.offset_left = 28.0
	shop.offset_top = -244.0
	shop.offset_right = -300.0
	shop.offset_bottom = -74.0
	shop.grow_vertical = Control.GROW_DIRECTION_BEGIN
	shop.add_theme_constant_override("separation", 12)
	add_child(shop)

	_tab_row = HBoxContainer.new()
	_tab_row.add_theme_constant_override("separation", 10)
	shop.add_child(_tab_row)
	for category in [Organelles.Category.MOBILITY, Organelles.Category.COMBAT,
			Organelles.Category.ENERGY]:
		var tab := Button.new()
		tab.text = Organelles.CATEGORY_NAMES[category]
		tab.custom_minimum_size = Vector2(150, 40)
		tab.add_theme_font_size_override("font_size", 16)
		tab.pressed.connect(func() -> void:
			_tab = category
			refresh())
		_tab_row.add_child(tab)

	_shop_row = HBoxContainer.new()
	_shop_row.add_theme_constant_override("separation", 14)
	shop.add_child(_shop_row)

	# --- wipe, bottom left ---
	var wipe := Button.new()
	wipe.text = "WIPE PROGRESS"
	wipe.custom_minimum_size = Vector2(200, 40)
	wipe.add_theme_font_size_override("font_size", 14)
	wipe.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	wipe.anchor_top = 1.0
	wipe.anchor_bottom = 1.0
	wipe.offset_left = 28.0
	wipe.offset_top = -58.0
	wipe.offset_right = 228.0
	wipe.offset_bottom = -18.0
	wipe.grow_vertical = Control.GROW_DIRECTION_BEGIN
	wipe.pressed.connect(_on_wipe)
	add_child(wipe)

	_build_info()


## Black card that follows the cursor and spells out exactly what an organelle
## does, rather than making the player infer it from a one-line blurb.
func _build_info() -> void:
	_info = PanelContainer.new()
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.01, 0.01, 0.02, 0.72)
	sb.border_color = Color(0.55, 0.60, 0.70, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(10)
	_info.add_theme_stylebox_override("panel", sb)
	add_child(_info)

	_info_body = VBoxContainer.new()
	_info_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_body.add_theme_constant_override("separation", 4)
	_info.add_child(_info_body)


func _info_line(text: String, size: int, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(238, 0)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_body.add_child(l)


func _show_info(o: Dictionary) -> void:
	if o.is_empty():
		return
	for c in _info_body.get_children():
		c.queue_free()

	var accent: Color = Organelles.CATEGORY_COLORS[o.category]
	_info_line(o.title, 20, Color(0.97, 0.98, 1.0))
	_info_line(Organelles.CATEGORY_NAMES[o.category], 12, accent)
	for line in o.get("details", []):
		_info_line("- " + str(line), 15, Color(0.86, 0.89, 0.95))
	var unlocks: Array = o.get("unlocks", [])
	if not unlocks.is_empty():
		_info_line("Unlocks in-run: " + ", ".join(unlocks), 13,
			Color(0.66, 0.70, 0.80))
	if not data.owned.has(o.id):
		_info_line("Cost: %d evolution points" % int(o.cost), 14,
			Color(0.85, 0.78, 0.45))
	_info.visible = true
	_info.reset_size()


func _hide_info() -> void:
	_info.visible = false


func _process_info() -> void:
	if not _info.visible:
		return
	# Keep the card beside the cursor and fully on screen.
	var at := get_local_mouse_position() + Vector2(20, 20)
	at.x = minf(at.x, size.x - _info.size.x - 12.0)
	at.y = minf(at.y, size.y - _info.size.y - 12.0)
	_info.position = at.max(Vector2(12, 12))


# ---------------------------------------------------------------- state

func refresh() -> void:
	_points_label.text = "%d" % int(data.points)
	_nitrogen_label.text = "N %d" % int(data.nitrogen)
	_slot_label.text = "EQUIPPED   %d / %d" % [data.equipped.size(), data.slots]
	var q := Objectives.make(int(data.quest_index))
	_quest_label.text = "%s\n%d / %d   ->   %d N, %d evo" % [
		q.text, int(data.quest_progress), int(q.target), int(q.nitrogen), int(q.points)]
	_preview.equipped = data.equipped

	for i in _tab_row.get_child_count():
		var tab: Button = _tab_row.get_child(i)
		tab.modulate = Color.WHITE if i == _tab else Color(1, 1, 1, 0.5)

	for c in _shop_row.get_children():
		c.queue_free()
	for o in Organelles.in_category(_tab):
		_shop_row.add_child(_make_shop_card(o))

	for c in _slot_row.get_children():
		c.queue_free()
	for i in int(data.slots):
		_slot_row.add_child(_make_slot(i))


func _make_shop_card(o: Dictionary) -> Button:
	var owned: bool = data.owned.has(o.id)
	var equipped: bool = data.equipped.has(o.id)
	var accent: Color = Organelles.CATEGORY_COLORS[o.category]

	var card := Button.new()
	card.custom_minimum_size = CARD_SIZE
	card.focus_mode = Control.FOCUS_NONE
	card.mouse_entered.connect(func() -> void: _show_info(o))
	card.mouse_exited.connect(_hide_info)
	card.add_theme_stylebox_override("normal", _panel(accent, 2, PANEL_BG))
	card.add_theme_stylebox_override("hover", _panel(accent, 3, Color(0.08, 0.10, 0.16, 0.6)))
	card.add_theme_stylebox_override("pressed", _panel(accent, 3, Color(0.08, 0.10, 0.16, 0.7)))
	card.pressed.connect(func() -> void: _on_card(o))

	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 10.0
	box.offset_top = 8.0
	box.offset_right = -10.0
	box.offset_bottom = -8.0
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 4)
	card.add_child(box)

	var art := OrganelleIcon.new()
	art.organelle_id = o.id
	art.custom_minimum_size = Vector2(0, 52)
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(art)

	var title := Label.new()
	title.text = o.title
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 17)
	title.add_theme_color_override("font_color", Color(0.95, 0.96, 1.0))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(title)

	var state := Label.new()
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	state.add_theme_font_size_override("font_size", 14)
	state.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if equipped:
		state.text = "EQUIPPED  (click to remove)"
		state.add_theme_color_override("font_color", accent)
	elif owned:
		state.text = "OWNED  (click to equip)"
		state.add_theme_color_override("font_color", Color(0.78, 0.82, 0.9))
	else:
		var need_n: int = int(o.get("nitrogen", 0))
		state.text = "%d pts" % int(o.cost) if need_n <= 0 \
			else "%d pts + %d N" % [int(o.cost), need_n]
		var affordable: bool = data.points >= o.cost and int(data.nitrogen) >= need_n
		state.add_theme_color_override("font_color",
			Color(0.85, 0.78, 0.45) if affordable else Color(0.62, 0.42, 0.42))
	box.add_child(state)

	return card


func _make_slot(index: int) -> Button:
	var filled: bool = index < data.equipped.size()
	var slot := Button.new()
	slot.custom_minimum_size = SLOT_SIZE
	slot.focus_mode = Control.FOCUS_NONE
	var accent := Color(0.55, 0.62, 0.75, 0.7)
	if filled:
		var o := Organelles.by_id(data.equipped[index])
		if not o.is_empty():
			accent = Organelles.CATEGORY_COLORS[o.category]
			slot.mouse_entered.connect(func() -> void: _show_info(o))
			slot.mouse_exited.connect(_hide_info)
	slot.add_theme_stylebox_override("normal", _panel(accent, 2, PANEL_BG))
	slot.add_theme_stylebox_override("hover", _panel(accent, 3, Color(0.08, 0.1, 0.16, 0.6)))
	slot.add_theme_stylebox_override("pressed", _panel(accent, 3, Color(0.08, 0.1, 0.16, 0.7)))

	if filled:
		var id: String = data.equipped[index]
		var art := OrganelleIcon.new()
		art.organelle_id = id
		art.set_anchors_preset(Control.PRESET_FULL_RECT)
		art.offset_left = 10.0
		art.offset_top = 10.0
		art.offset_right = -10.0
		art.offset_bottom = -10.0
		slot.add_child(art)
		slot.pressed.connect(func() -> void: _unequip(id))
	else:
		var plus := Label.new()
		plus.text = "+"
		plus.set_anchors_preset(Control.PRESET_FULL_RECT)
		plus.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plus.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		plus.add_theme_font_size_override("font_size", 30)
		plus.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85, 0.5))
		plus.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(plus)
	return slot


func _panel(accent: Color, width: int, bg: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = accent
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 0.0
	sb.content_margin_right = 0.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	return sb


# ---------------------------------------------------------------- actions

func _on_card(o: Dictionary) -> void:
	if data.equipped.has(o.id):
		_unequip(o.id)
	elif data.owned.has(o.id):
		equip(o.id)
	else:
		buy(o.id)


func buy(id: String) -> bool:
	var o := Organelles.by_id(id)
	if o.is_empty() or data.owned.has(id):
		return false
	var need_n: int = int(o.get("nitrogen", 0))
	if data.points < o.cost:
		_flash("Not enough evolution points for %s." % o.title)
		return false
	if int(data.nitrogen) < need_n:
		_flash("%s needs %d nitrogen -- crack a nitro-crystal." % [o.title, need_n])
		return false
	data.points -= o.cost
	data.nitrogen = int(data.nitrogen) - need_n
	data.owned.append(id)
	equip(id)          # buying slots it straight in if there's room
	_commit()
	return true


func equip(id: String) -> bool:
	if not data.owned.has(id) or data.equipped.has(id):
		return false
	if data.equipped.size() >= int(data.slots):
		_flash("All %d slots are full -- unequip something first." % int(data.slots))
		refresh()
		return false
	data.equipped.append(id)
	_commit()
	return true


func _unequip(id: String) -> void:
	data.equipped.erase(id)
	_commit()


func _on_wipe() -> void:
	data = SaveGame.wipe()
	_flash("Progress wiped.")
	refresh()
	data_changed.emit()


func _commit() -> void:
	refresh()
	data_changed.emit()


func _flash(text: String) -> void:
	_notice.text = text
	_notice_timer = 3.0


func _process(delta: float) -> void:
	_process_info()
	if _notice_timer > 0.0:
		_notice_timer -= delta
		if _notice_timer <= 0.0:
			_notice.text = ""
