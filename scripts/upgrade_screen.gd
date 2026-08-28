class_name UpgradeScreen
extends Control

## Three cards: slightly opaque black, border coloured by category.

signal chosen(id: String)

const CARD_SIZE := Vector2(268, 300)
const CARD_BG := Color(0.02, 0.02, 0.04, 0.78)
const CARD_BG_HOVER := Color(0.08, 0.08, 0.12, 0.88)

@onready var _cards: HBoxContainer = $Center/Cards


func _ready() -> void:
	visible = false


func present(offer: Array) -> void:
	for c in _cards.get_children():
		c.queue_free()
	for u in offer:
		_cards.add_child(_make_card(u))
	visible = true
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.25)


func dismiss() -> void:
	visible = false
	for c in _cards.get_children():
		c.queue_free()


func _make_card(u: Dictionary) -> Button:
	var accent: Color = Upgrades.COLORS[u.category]

	var card := Button.new()
	card.custom_minimum_size = CARD_SIZE
	card.focus_mode = Control.FOCUS_NONE
	card.add_theme_stylebox_override("normal", _card_style(accent, CARD_BG, 2))
	card.add_theme_stylebox_override("hover", _card_style(accent, CARD_BG_HOVER, 3))
	card.add_theme_stylebox_override("pressed", _card_style(accent, CARD_BG_HOVER, 3))
	card.add_theme_stylebox_override("focus", _card_style(accent, CARD_BG, 2))
	card.pressed.connect(func() -> void: chosen.emit(u.id))

	var box := VBoxContainer.new()
	box.name = "Body"
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 20.0
	box.offset_top = 20.0
	box.offset_right = -20.0
	box.offset_bottom = -20.0
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)

	var tag := Label.new()
	tag.name = "Tag"
	tag.text = Upgrades.LABELS[u.category]
	tag.add_theme_font_size_override("font_size", 13)
	tag.add_theme_color_override("font_color", accent)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tag)

	var title := Label.new()
	title.name = "Title"
	title.text = u.title
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.96, 0.97, 1.0))
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(title)

	var desc := Label.new()
	desc.text = u.desc
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	desc.add_theme_font_size_override("font_size", 16)
	desc.add_theme_color_override("font_color", Color(0.78, 0.81, 0.88))
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(desc)

	return card


func _card_style(accent: Color, bg: Color, width: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = accent
	sb.set_border_width_all(width)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 0.0
	sb.content_margin_right = 0.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	return sb
