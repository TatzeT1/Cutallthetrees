class_name HotbarSlotView
extends PanelContainer
## Ein Platz der Schnellleiste im Q-Menü, im Inventar und in der Gegenstands-Leiste (Playtest W6):
## Tastenkappe, Bild (Bauteil-Vorschau oder Gegenstands-Symbol), Name und bei Gegenständen die
## Anzahl. Nimmt Ziehen-und-Ablegen an (Bauteil-Karte, Gegenstands-Kachel oder ein anderer Platz)
## und lässt sich selbst ziehen. Die Daten setzt [HotbarStrip]; der Platz kennt keine Spiellogik.

## Linksklick bzw. Rechtsklick auf den Platz.
signal clicked(slot: int, button: int)
## Etwas wurde auf den Platz gelegt ([param from_slot] = −1: aus Menü oder Inventar).
signal dropped(slot: int, key: String, from_slot: int)

const WIDTH: float = 78.0
const THUMB_PX: float = 42.0
## Schlüssel der Ziehen-Nutzlast ([method DragTile.payload]).
const PAYLOAD_KEY: String = "hotbar_key"
const PAYLOAD_FROM: String = "from_slot"

var slot: int = 0
## Eintrag des Platzes ("" = frei).
var key: String = ""
## Platz ist das Ziel eines wartenden Klicks (Gegenstand oder Teil „in der Hand“).
var armed: bool = false

var _hover: bool = false
var _label: String = ""


func _init(p_slot: int = 0) -> void:
	slot = p_slot
	custom_minimum_size = Vector2(WIDTH, 0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(_on_hover.bind(true))
	mouse_exited.connect(_on_hover.bind(false))


## Zeigt den Eintrag [param p_key] ([param e] = sein Eintrag oder null bei freiem Platz).
func show_entry(
	p_key: String,
	e: BuildPalette.Entry,
	tex: Texture2D,
	count_text: String,
	grey: bool,
	cap_text: String
) -> void:
	key = p_key
	for c: Node in get_children():
		remove_child(c)
		c.queue_free()
	var empty: bool = e == null or p_key == ""
	_label = "" if empty else (e.label if e.label != "" else tr(e.name_key))
	tooltip_text = _label
	var shown: String = "" if empty else (e.label if e.label != "" else _short_name(e))
	_apply_style(empty, grey)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var cap_row: HBoxContainer = HBoxContainer.new()
	cap_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_row.add_child(ToonTheme.key_cap(cap_text, 12))
	col.add_child(cap_row)
	var holder: CenterContainer = CenterContainer.new()
	holder.custom_minimum_size = Vector2(THUMB_PX, THUMB_PX)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(holder)
	if not empty and tex != null:
		var r: TextureRect = TextureRect.new()
		r.texture = tex
		r.custom_minimum_size = Vector2(THUMB_PX, THUMB_PX)
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if grey:
			r.modulate = Color(0.62, 0.62, 0.68, 0.85)
		holder.add_child(r)
	elif not empty:
		holder.add_child(BuildGlyph.new(BuildText.GLYPH_BLOCK, ToonTheme.COLOR_LOCKED, 18.0))
	var name_label: Label = ToonTheme.label(
		11, ToonTheme.COLOR_LOCKED if grey or empty else ToonTheme.COLOR_INK, true, 700
	)
	# Zweizeiliger Umbruch statt Auslassungspunkten (R4-09).
	name_label.text = shown
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.max_lines_visible = 2
	name_label.custom_minimum_size = Vector2(WIDTH - 14.0, 28.0)
	col.add_child(name_label)
	if not empty and count_text != "":
		var count: Label = ToonTheme.label(
			14, ToonTheme.COLOR_LOCKED if grey else ToonTheme.COLOR_INK, false, 700
		)
		count.text = count_text
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(count)


## Kurzname: eigener Key `<NAME>_SHORT`, falls vorhanden.
func _short_name(e: BuildPalette.Entry) -> String:
	var short_key: String = e.name_key + "_SHORT"
	var short_text: String = tr(short_key)
	return short_text if short_text != short_key else tr(e.name_key)


func _apply_style(empty: bool, grey: bool) -> void:
	var bg: Color = ToonTheme.COLOR_ROW
	if empty or grey:
		bg = ToonTheme.COLOR_ROW_LOCKED
	if armed or _hover:
		bg = ToonTheme.COLOR_ROW_CHOSEN
	var st: StyleBoxFlat = ToonTheme.box(
		bg,
		ToonTheme.COLOR_INK if (armed or _hover or not (empty or grey)) else ToonTheme.COLOR_LOCKED,
		10,
		4 if armed else 2
	)
	st.content_margin_left = 3.0
	st.content_margin_right = 3.0
	st.content_margin_top = 3.0
	st.content_margin_bottom = 4.0
	add_theme_stylebox_override("panel", st)


func _on_hover(on: bool) -> void:
	_hover = on
	_apply_style(key == "", false)


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index != MOUSE_BUTTON_WHEEL_UP:
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			clicked.emit(slot, mb.button_index)
			accept_event()


func _get_drag_data(_at: Vector2) -> Variant:
	if key == "":
		return null
	set_drag_preview(DragTile.preview(_label))
	return {PAYLOAD_KEY: key, PAYLOAD_FROM: slot}


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	return typeof(data) == TYPE_DICTIONARY and (data as Dictionary).has(PAYLOAD_KEY)


func _drop_data(_at: Vector2, data: Variant) -> void:
	var d: Dictionary = data
	dropped.emit(slot, d[PAYLOAD_KEY] as String, d.get(PAYLOAD_FROM, -1) as int)
