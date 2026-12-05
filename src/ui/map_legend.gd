class_name MapLegend
extends PanelContainer
## Legende der großen Karte (M6 Teil 4): je Zeile ein kleines Symbol und der Name; gezeigt wird nur,
## was der Spielstand gerade auf der Karte hat (Basislager, Händler, Werk, Plantage …). Texte
## `MAP_KIND_<ART>`, `MAP_ZONE_<ART>`, `MAP_LINE_<ART>`.

const ICON_W: float = 30.0
const ROW_H: float = 24.0

var _rows: VBoxContainer
var _title: Label


## Ein Symbol der Legende.
class Icon:
	extends Control
	## "badge:<art>", "zone:<art>", "line:<art>", "front", "conc", "border" oder "player".
	var spec: String = ""

	func _init(p_spec: String = "") -> void:
		spec = p_spec
		custom_minimum_size = Vector2(ICON_W, ROW_H)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c: Vector2 = size * 0.5
		var parts: PackedStringArray = spec.split(":")
		match parts[0]:
			"badge":
				MapStyle.draw_badge(self, parts[1], c, 9.0)
			"zone":
				var col: Color = MapStyle.ZONE_COLORS.get(parts[1], MapStyle.PAPER)
				draw_rect(Rect2(c - Vector2(11, 8), Vector2(22, 16)), Color(col, 0.55))
				draw_rect(Rect2(c - Vector2(11, 8), Vector2(22, 16)), MapStyle.INK, false, 2.0)
			"line":
				var lc: Color = MapStyle.LINE_COLORS.get(parts[1], MapStyle.PAPER)
				var pts: PackedVector2Array = PackedVector2Array(
					[c + Vector2(-13, 0), c + Vector2(13, 0)]
				)
				if parts[1] == MapModel.L_TRUCK:
					draw_line(pts[0], pts[1], MapStyle.INK, 7.0, true)
					draw_line(pts[0], pts[1], lc, 4.0, true)
				else:
					MapStyle.draw_dashed_path(self, pts, MapStyle.INK, 6.0, 7.0, 4.0)
					MapStyle.draw_dashed_path(self, pts, lc, 3.5, 7.0, 4.0)
			"front":
				draw_arc(c, 10.0, PI * 1.05, PI * 1.95, 12, MapStyle.INK, 7.0, true)
				draw_arc(c, 10.0, PI * 1.05, PI * 1.95, 12, MapStyle.COLOR_FRONT, 4.0, true)
			"conc":
				MapStyle.draw_dashed_circle(self, c + Vector2(0, 8), 14.0, MapStyle.INK, 5.0, 8.0)
				MapStyle.draw_dashed_circle(
					self, c + Vector2(0, 8), 14.0, MapStyle.COLOR_CONCESSION, 3.0, 8.0
				)
			"border":
				var bl: PackedVector2Array = PackedVector2Array(
					[c + Vector2(-13, 0), c + Vector2(13, 0)]
				)
				draw_line(bl[0], bl[1], MapStyle.INK, 6.0, true)
				draw_line(bl[0], bl[1], MapStyle.COLOR_BORDER, 3.5, true)
			"player":
				MapStyle.draw_player(self, c, Vector2.UP, 9.0, true)


func _init() -> void:
	name = "MapLegend"
	mouse_filter = Control.MOUSE_FILTER_STOP
	var sb: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 10.0
	add_theme_stylebox_override("panel", sb)
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	_title = ToonTheme.label(17, ToonTheme.COLOR_ACCENT, false, 700)
	v.add_child(_title)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 0)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_rows)


## Zeilen aus dem Inhalt der Karte neu aufbauen.
func refresh(snap: MapModel.Snapshot) -> void:
	_title.text = tr("MAP_LEGEND")
	for c: Node in _rows.get_children():
		_rows.remove_child(c)
		c.free()
	if snap == null:
		return
	_row("player", tr("MAP_KIND_PLAYER"))
	if snap.front_rho > 1.0:
		_row("front", tr("MAP_ZONE_FRONT"))
	if snap.conc_rho > 1.0:
		_row("conc", tr("MAP_ZONE_CONCESSION"))
	if snap.border.size() >= 3:
		_row("border", tr("MAP_BORDER"))
	for k: String in MapStyle.legend_kinds(snap):
		_row("badge:" + k, tr("MAP_KIND_" + k.to_upper()))
	for z: String in [MapModel.Z_FACTORY, MapModel.Z_PLANTATION]:
		for zone: MapModel.Zone in snap.zones:
			if zone.kind == z:
				_row("zone:" + z, tr("MAP_ZONE_" + z.to_upper()))
				break
	for l: String in [MapModel.L_TRUCK, MapModel.L_CARRIER]:
		for ln: MapModel.Line in snap.lines:
			if ln.kind == l:
				_row("line:" + l, tr("MAP_LINE_" + l.to_upper()))
				break
	reset_size()


## Anzahl der Zeilen (Tests).
func row_count() -> int:
	return _rows.get_child_count()


func _row(spec: String, text: String) -> void:
	var h: HBoxContainer = HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(Icon.new(spec))
	var l: Label = ToonTheme.label(15, ToonTheme.COLOR_INK, false, 600)
	l.text = text
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	_rows.add_child(h)
