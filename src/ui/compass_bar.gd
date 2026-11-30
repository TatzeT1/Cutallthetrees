class_name CompassBar
extends Control
## Kompass-Leiste oben in der Mitte (M5.5 Teil 5, Konzept 2.4/8.2): Himmelsrichtungen,
## Striche alle 15°, Marken für Basislager, Feldbüro, eigenes Fahrzeug, die nächste
## Rodungsfront mit Entfernung und den Umweltprüfer. Marken außerhalb der Leiste kleben am
## Rand. Im Fahrzeug steht darunter der Höhenmesser mit Tempo. Keine Karte von oben.
## Lage und Entfernungen rechnet [HudModel] / [CompassMath]; hier wird nur gezeichnet.

const BAR_SIZE: Vector2 = Vector2(440.0, 40.0)
const MARK_PX: float = 30.0
## Icons der Marken (assets/ui/skill_icons bzw. hud_icons).
const MARK_ICONS: Dictionary[String, String] = {
	HudModel.MARK_BASE: "skill:hq",
	HudModel.MARK_OFFICE: "skill:briefcase_alt",
	HudModel.MARK_VEHICLE: "skill:vehicle_pickup",
	HudModel.MARK_FRONT: "hud:axe",
	HudModel.MARK_INSPECTOR: "hud:search",
	HudModel.MARK_TRADER: "hud:price_tag",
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
	custom_minimum_size = BAR_SIZE + Vector2(0.0, 30.0)
	_readout_label = ToonTheme.world_label(19)
	_readout_label.name = "Readout"
	_readout_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_readout_label.position = Vector2(0.0, BAR_SIZE.y + 22.0)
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
	var fmt: NumberFormat = GameManager.number_format
	for m: HudModel.Marker in markers:
		var px: float = cx + m.x * half
		var tex: Texture2D = _icon(m.id)
		var s: float = MARK_PX * (0.8 if m.pinned else 1.0)
		var at: Vector2 = Vector2(px - s * 0.5, (BAR_SIZE.y - s) * 0.5)
		if tex != null:
			draw_texture_rect(
				tex, Rect2(at, Vector2(s, s)), false, Color(1, 1, 1, 0.6 if m.pinned else 1.0)
			)
		if m.distance >= 0.0:
			var text: String = fmt.distance(m.distance)
			var fs: int = 15
			var ts: Vector2 = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
			var pos: Vector2 = Vector2(px - ts.x * 0.5, BAR_SIZE.y + 4.0 + f.get_ascent(fs))
			draw_string_outline(
				f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, ToonTheme.COLOR_INK
			)
			draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ToonTheme.COLOR_PAPER)
