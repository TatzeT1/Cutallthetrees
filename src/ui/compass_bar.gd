class_name CompassBar
extends Control
## Kompass-Leiste oben in der Mitte (M5.5 Teil 5, Konzept 2.4/8.2): Himmelsrichtungen,
## Striche alle 15°, Marken für Basislager, Feldbüro, eigenes Fahrzeug, die nächste
## Rodungsfront mit Entfernung und den Umweltprüfer. Marken außerhalb der Leiste kleben am
## Rand. Im Fahrzeug steht darunter der Höhenmesser mit Tempo. Keine Karte von oben.
## Lage und Entfernungen rechnet [HudModel] / [CompassMath]; hier wird nur gezeichnet.

const BAR_SIZE: Vector2 = Vector2(440.0, 40.0)
const MARK_PX: float = 30.0
## Schriftgröße der Entfernungen unter der Leiste.
const LABEL_FS: int = 15
## Icons der Marken (assets/ui/skill_icons bzw. hud_icons).
const MARK_ICONS: Dictionary[String, String] = {
	HudModel.MARK_BASE: "skill:hq",
	HudModel.MARK_OFFICE: "skill:briefcase_alt",
	HudModel.MARK_VEHICLE: "skill:vehicle_pickup",
	HudModel.MARK_FRONT: "hud:axe",
	HudModel.MARK_INSPECTOR: "hud:search",
	HudModel.MARK_TRADER: "hud:price_tag",
	HudModel.MARK_SHOP: "hud:capital",
}

var heading: float = 0.0
var markers: Array[HudModel.Marker] = []
## Text unter der Leiste (Höhe und Tempo im Fahrzeug, "" = keiner).
var readout: String = ""
## Icon-ID der Fahrzeug-Marke (z. B. „vehicle_helicopter“).
var vehicle_icon: String = "vehicle_pickup"

var _readout_label: Label


func _init() -> void:
	name = "CompassBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = BAR_SIZE + Vector2(0.0, 36.0)
	_readout_label = ToonTheme.world_label(19)
	_readout_label.name = "Readout"
	_readout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_readout_label.position = Vector2(0.0, BAR_SIZE.y + 27.0)
	_readout_label.size = Vector2(BAR_SIZE.x, 26.0)
	_readout_label.visible = false
	add_child(_readout_label)


## Neue Blickrichtung, Marken und Höhenmesser-Zeile.
func update_view(p_heading: float, p_markers: Array[HudModel.Marker], p_readout: String) -> void:
	heading = p_heading
	markers = p_markers
	readout = p_readout
	_readout_label.text = readout
	_readout_label.visible = readout != ""
	queue_redraw()


func _icon(id: String) -> Texture2D:
	var spec: String = MARK_ICONS.get(id, "")
	if id == HudModel.MARK_VEHICLE:
		spec = "skill:" + vehicle_icon
	if spec.begins_with("skill:"):
		return SkillIcons.named(spec.substr(6))
	return SkillIcons.hud(spec.substr(4))


func _draw() -> void:
	var r: Rect2 = Rect2(Vector2.ZERO, BAR_SIZE)
	var sb: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 20)
	draw_style_box(sb, r)
	var f: Font = ToonTheme.font(700)
	var half: float = BAR_SIZE.x * 0.5 - 18.0
	var cx: float = BAR_SIZE.x * 0.5
	# Striche alle 15°, Himmelsrichtungen als Buchstaben.
	for k: int in 24:
		var b: float = deg_to_rad(15.0 * k)
		var x: float = CompassMath.strip_x(CompassMath.relative(b, heading))
		if is_nan(x):
			continue
		var px: float = cx + x * half
		draw_line(
			Vector2(px, BAR_SIZE.y - 9.0), Vector2(px, BAR_SIZE.y - 4.0), ToonTheme.COLOR_MUTED, 2.0
		)
	for key: String in CompassMath.CARDINALS:
		var x: float = CompassMath.strip_x(
			CompassMath.relative(CompassMath.CARDINALS[key], heading)
		)
		if is_nan(x):
			continue
		var text: String = tr(key)
		var fs: int = 20 if key == "HUD_COMPASS_N" else 17
		var ts: Vector2 = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var col: Color = ToonTheme.COLOR_BAD if key == "HUD_COMPASS_N" else ToonTheme.COLOR_INK
		draw_string(
			f,
			Vector2(cx + x * half - ts.x * 0.5, BAR_SIZE.y * 0.5 + f.get_ascent(fs) * 0.42),
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1,
			fs,
			col
		)
	# Mitte: kleiner Pfeil nach unten.
	draw_colored_polygon(
		PackedVector2Array(
			[
				Vector2(cx - 7, BAR_SIZE.y + 2),
				Vector2(cx + 7, BAR_SIZE.y + 2),
				Vector2(cx, BAR_SIZE.y + 10)
			]
		),
		ToonTheme.COLOR_INK
	)
	_draw_markers(f, cx, half)


## Marken und Entfernungen. Liegen Marken dicht beieinander (oder am selben Rand angeheftet),
## rücken Icons und Entfernungen auseinander, statt sich zu überdecken (Paket Q).
func _draw_markers(f: Font, cx: float, half: float) -> void:
	var lay: Dictionary = marker_layout(f, cx, half)
	var icons: Array[Rect2] = lay["icons"]
	var labels: Array[Rect2] = lay["labels"]
	var texts: PackedStringArray = lay["texts"]
	for i: int in markers.size():
		var tex: Texture2D = _icon(markers[i].id)
		if tex != null:
			draw_texture_rect(
				tex, icons[i], false, Color(1, 1, 1, 0.6 if markers[i].pinned else 1.0)
			)
	for k: int in texts.size():
		var pos: Vector2 = Vector2(
			labels[k].position.x + 3.0, labels[k].position.y + f.get_ascent(LABEL_FS)
		)
		draw_string_outline(
			f, pos, texts[k], HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FS, 6, ToonTheme.COLOR_INK
		)
		draw_string(
			f, pos, texts[k], HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FS, ToonTheme.COLOR_PAPER
		)


## Lage der Icons und Entfernungs-Etiketten (Leisten-Koordinaten): {"icons": Array[Rect2] je
## Marke, "labels": Array[Rect2] und "texts" je Marke mit Entfernung}. Auch für Tests.
func marker_layout(f: Font = null, cx: float = NAN, half: float = NAN) -> Dictionary:
	if f == null:
		f = ToonTheme.font(700)
	if is_nan(cx):
		cx = BAR_SIZE.x * 0.5
		half = BAR_SIZE.x * 0.5 - 18.0
	var fmt: NumberFormat = GameManager.number_format
	var icon_w: PackedFloat32Array = []
	var icon_c: PackedFloat32Array = []
	for m: HudModel.Marker in markers:
		icon_w.append(MARK_PX * (0.8 if m.pinned else 1.0))
		icon_c.append(cx + m.x * half)
	icon_c = CompassMath.spread_labels(icon_c, icon_w, 14.0, BAR_SIZE.x - 14.0, 2.0)
	var icons: Array[Rect2] = []
	var texts: PackedStringArray = []
	var label_w: PackedFloat32Array = []
	var label_c: PackedFloat32Array = []
	for i: int in markers.size():
		var s: float = icon_w[i]
		icons.append(Rect2(Vector2(icon_c[i] - s * 0.5, (BAR_SIZE.y - s) * 0.5), Vector2(s, s)))
		if markers[i].distance >= 0.0:
			var text: String = fmt.distance(markers[i].distance)
			texts.append(text)
			label_w.append(f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, LABEL_FS).x + 6.0)
			label_c.append(icon_c[i])
	label_c = CompassMath.spread_labels(label_c, label_w, -8.0, BAR_SIZE.x + 8.0, 8.0)
	var labels: Array[Rect2] = []
	for k: int in texts.size():
		labels.append(
			Rect2(
				Vector2(label_c[k] - label_w[k] * 0.5, BAR_SIZE.y + 4.0),
				Vector2(label_w[k], f.get_height(LABEL_FS))
			)
		)
	return {"icons": icons, "labels": labels, "texts": texts}
