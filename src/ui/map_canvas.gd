class_name MapCanvas
extends Control
## Zeichenfläche der großen Karte (M6 Teil 4): Gelände-Texturen ([MapTexture]), Rodungsfront,
## Konzessionsgrenze, Flächen, Routen, Merkmale ([MapModel]), eigene Markierungen und die
## Spieler. Eingaben: Mausrad zoomt um den Mauszeiger, Ziehen verschiebt, Linksklick setzt eine
## Markierung (wenn eine Art gewählt ist), Rechtsklick auf eine Markierung löscht sie. Die
## Fläche kennt den Spielstand nicht: [MapView] gibt ihr [member snap] und [member markers] und
## nimmt die Wünsche über Signale entgegen (Befehle gehen von dort an `GameManager.submit`).

## Markierung setzen gewünscht (Weltlage in m).
signal place_requested(world: Vector2)
## Markierung löschen gewünscht (ID).
signal remove_requested(id: int)
## Mauszeiger bewegt: Weltlage und Name des Merkmals darunter ("" = keins).
signal hovered(world: Vector2, text: String)
## Ausschnitt oder Zoom geändert (Maßstabsbalken, Knöpfe).
signal view_changed

const CLUSTER_PX: float = 24.0
const BADGE_R: float = 11.0
const PIN_R: float = 10.0
const PICK_PX: float = 17.0
## Höchstzahl der Namen in der Zeiger-Zeile.
const MAX_NAMES: int = 3
## Ab diesem Maßstab (m/px) und darunter tragen Merkmale Namen.
const LABEL_MPP: float = 2.4
const COLOR_SEA: Color = Color(0.12, 0.2, 0.3)
const COLOR_FRAME: Color = Color(0.13, 0.16, 0.3)

var snap: MapModel.Snapshot = null
var markers: Array[MapMarkers.Marker] = []
var center: Vector2 = Vector2.ZERO
var mpp: float = 4.0
var map_half: float = 4096.0
## Gewählte Markierungsart ("" = nur Ansehen und Verschieben).
var selected_kind: String = ""
## Von außen gesetzter Zeiger (Tests, Screenshots): Markierung unter dem Zeiger hervorheben.
var hot_marker: int = -1

var _drag: bool = false
var _moved: bool = false
var _press: Vector2 = Vector2.ZERO
var _mouse: Vector2 = Vector2(-1, -1)


func _init() -> void:
	name = "MapCanvas"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


# --- Ansicht -------------------------------------------------------------------------------


func set_view(p_center: Vector2, p_mpp: float) -> void:
	var cap: float = MapViewMath.max_mpp(map_half * 2.0, size)
	mpp = clampf(p_mpp, MapViewMath.MPP_MIN, cap)
	center = MapViewMath.clamp_center(p_center, map_half)
	view_changed.emit()
	queue_redraw()


func zoom(factor: float, anchor: Vector2) -> void:
	var r: Array = MapViewMath.zoom_at(center, mpp, size, anchor, factor, map_half)
	center = r[0]
	mpp = r[1]
	view_changed.emit()
	queue_redraw()


func pan_by(drag_px: Vector2) -> void:
	center = MapViewMath.pan(center, mpp, drag_px, map_half)
	view_changed.emit()
	queue_redraw()


func to_screen(w: Vector2) -> Vector2:
	return MapViewMath.to_screen(w, center, mpp, size)


func to_world(s: Vector2) -> Vector2:
	return MapViewMath.to_world(s, center, mpp, size)


## Markierung unter [param at] (Bildschirm): Kopf oder Spitze der Nadel; null, wenn keine.
func marker_at(at: Vector2) -> MapMarkers.Marker:
	var best: MapMarkers.Marker = null
	var best_d: float = PICK_PX
	for m: MapMarkers.Marker in markers:
		var tip: Vector2 = to_screen(m.pos())
		var d: float = minf(
			tip.distance_to(at), (tip + Vector2(0.0, -PIN_R * 1.55)).distance_to(at)
		)
		if d <= best_d:
			best_d = d
			best = m
	return best


# --- Eingabe -------------------------------------------------------------------------------


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null:
		_on_button(mb)
		return
	var mm: InputEventMouseMotion = event as InputEventMouseMotion
	if mm == null:
		return
	_mouse = mm.position
	if _drag:
		if not _moved and mm.position.distance_to(_press) > 5.0:
			_moved = true
		if _moved:
			pan_by(mm.relative)
	_update_hover()
	queue_redraw()
	accept_event()


func _on_button(mb: InputEventMouseButton) -> void:
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			zoom(MapViewMath.ZOOM_STEP * maxf(mb.factor, 1.0), mb.position)
		MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.0 / (MapViewMath.ZOOM_STEP * maxf(mb.factor, 1.0)), mb.position)
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE:
			if mb.pressed:
				_drag = true
				_moved = false
				_press = mb.position
			else:
				var click: bool = _drag and not _moved and mb.button_index == MOUSE_BUTTON_LEFT
				_drag = false
				if click and selected_kind != "":
					place_requested.emit(to_world(mb.position))
		MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				var m: MapMarkers.Marker = marker_at(mb.position)
				if m != null:
					remove_requested.emit(m.id)
	accept_event()


func _update_hover() -> void:
	var text: String = ""
	var m: MapMarkers.Marker = marker_at(_mouse)
	if m != null:
		text = tr("MAP_MARK_" + m.kind.to_upper())
		hot_marker = m.id
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		hot_marker = -1
		mouse_default_cursor_shape = (
			Control.CURSOR_CROSS if selected_kind != "" else Control.CURSOR_DRAG
		)
		var names: PackedStringArray = _names_near(_mouse)
		text = ", ".join(names)
	hovered.emit(to_world(_mouse), text)


func _names_near(at: Vector2) -> PackedStringArray:
	var out: PackedStringArray = []
	if snap == null:
		return out
	for f: MapModel.Feature in snap.features:
		if to_screen(f.pos).distance_to(at) <= CLUSTER_PX * 0.6:
			var n: String = f.text if f.text != "" else _kind_name(f.kind)
			if not out.has(n):
				out.append(n)
	if out.size() > MAX_NAMES:
		var more: int = out.size() - MAX_NAMES
		out = out.slice(0, MAX_NAMES)
		out.append("+%d" % more)
	return out


func _kind_name(kind: String) -> String:
	return tr("MAP_KIND_" + kind.to_upper())


# --- Zeichnen ------------------------------------------------------------------------------


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_SEA)
	_draw_terrain()
	if snap != null:
		_draw_snapshot()
	_draw_markers()
	if snap != null:
		_draw_players()


func _draw_terrain() -> void:
	if MapTexture.overview != null:
		_draw_tex(MapTexture.overview, map_half)
	if MapTexture.detail != null:
		_draw_tex(MapTexture.detail, MapTexture.DETAIL_HALF_M)
	var a: Vector2 = to_screen(Vector2(-map_half, -map_half))
	draw_rect(Rect2(a, Vector2(map_half, map_half) * 2.0 / mpp), COLOR_FRAME, false, 3.0)


func _draw_tex(tex: Texture2D, th: float) -> void:
	var a: Vector2 = to_world(Vector2.ZERO)
	var b: Vector2 = to_world(size)
	var lo: Vector2 = Vector2(maxf(a.x, -th), maxf(a.y, -th))
	var hi: Vector2 = Vector2(minf(b.x, th), minf(b.y, th))
	if hi.x <= lo.x or hi.y <= lo.y:
		return
	var k: float = float(tex.get_width()) / (2.0 * th)
	var src: Rect2 = Rect2((lo + Vector2(th, th)) * k, (hi - lo) * k)
	draw_texture_rect_region(tex, Rect2(to_screen(lo), (hi - lo) / mpp), src)


func _circle(c: Vector2, r_px: float) -> PackedVector2Array:
	var n: int = clampi(roundi(r_px / 5.0), 48, 360)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in n:
		pts.append(c + Vector2.from_angle(TAU * float(i) / float(n)) * r_px)
	return pts


func _draw_snapshot() -> void:
	var c0: Vector2 = to_screen(Vector2.ZERO)
	if snap.front_rho > 1.0:
		var rp: float = snap.front_rho / mpp
		draw_colored_polygon(_circle(c0, rp), Color(MapStyle.COLOR_CLEARED, 0.3))
	for z: MapModel.Zone in snap.zones:
		_draw_zone(z)
	for z: MapModel.Zone in snap.staff_zones:
		_draw_zone(z)
	if snap.conc_rho > 1.0:
		var view: Rect2 = Rect2(Vector2.ZERO, size).grow(60.0)
		MapStyle.draw_dashed_circle(
			self, c0, snap.conc_rho / mpp, MapStyle.COLOR_CONCESSION, 3.5, 14.0, view
		)
	if snap.front_rho > 1.0:
		var pts: PackedVector2Array = _circle(c0, snap.front_rho / mpp)
		pts.append(pts[0])
		draw_polyline(pts, Color(MapStyle.INK, 0.8), 6.0, true)
		draw_polyline(pts, MapStyle.COLOR_FRONT, 3.5, true)
	for ln: MapModel.Line in snap.lines:
		_draw_line(ln)
	_draw_features()


func _draw_zone(z: MapModel.Zone) -> void:
	var col: Color = MapStyle.ZONE_COLORS.get(z.kind, MapStyle.PAPER)
	var r: Rect2 = Rect2(to_screen(z.rect.position), z.rect.size / mpp)
	if r.size.x < 2.0 or r.size.y < 2.0:
		r = r.grow(2.0)
	draw_rect(r, Color(col, 0.42))
	draw_rect(r, Color(MapStyle.INK, 0.85), false, 2.0)


func _draw_line(ln: MapModel.Line) -> void:
	var pts: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in ln.pts:
		pts.append(to_screen(p))
	var col: Color = MapStyle.LINE_COLORS.get(ln.kind, MapStyle.PAPER)
	if ln.kind == MapModel.L_TRUCK:
		draw_polyline(pts, Color(MapStyle.INK, 0.8), 6.0, true)
		draw_polyline(pts, col, 3.5, true)
	else:
		MapStyle.draw_dashed_path(self, pts, Color(MapStyle.INK, 0.85), 5.0, 9.0, 6.0)
		MapStyle.draw_dashed_path(self, pts, col, 3.0, 9.0, 6.0)


func _draw_features() -> void:
	var feats: Array[MapModel.Feature] = []
	for f: MapModel.Feature in snap.features:
		if f.kind != MapModel.K_PLAYER:
			feats.append(f)
	var pts: PackedVector2Array = PackedVector2Array()
	for f: MapModel.Feature in feats:
		pts.append(to_screen(f.pos))
	var show_names: bool = mpp <= LABEL_MPP
	var groups: Array[PackedInt32Array] = MapStyle.cluster(feats, pts, CLUSTER_PX)
	# Namen weichen Abzeichen und schon gezeichneten Namen aus.
	var badges: Array[Rect2] = []
	for group: PackedInt32Array in groups:
		var c: Vector2 = pts[group[0]]
		badges.append(
			Rect2(
				c - Vector2(BADGE_R, BADGE_R) - Vector2(3, 3),
				Vector2(BADGE_R, BADGE_R) * 2.0 + Vector2(6, 6)
			)
		)
	var taken: Array[Rect2] = []
	for gi: int in groups.size():
		var group: PackedInt32Array = groups[gi]
		var head: int = group[0]
		var at: Vector2 = pts[head]
		if at.x < -40.0 or at.y < -40.0 or at.x > size.x + 40.0 or at.y > size.y + 40.0:
			continue
		MapStyle.draw_badge(self, feats[head].kind, at, BADGE_R)
		if group.size() > 1:
			_draw_count(at + Vector2(BADGE_R * 0.9, -BADGE_R * 0.9), group.size())
		if show_names:
			var others: Array[Rect2] = taken.duplicate()
			for bi: int in badges.size():
				if bi != gi:
					others.append(badges[bi])
			var box: Rect2 = _draw_name(at, _kind_name(feats[head].kind), others)
			if box.has_area():
				taken.append(box)


func _draw_count(at: Vector2, n: int) -> void:
	draw_circle(at, 9.0, MapStyle.INK)
	draw_circle(at, 7.5, ToonTheme.COLOR_CORAL)
	var f: Font = ToonTheme.font(700)
	draw_string(
		f, at + Vector2(-9.0, 5.0), str(n), HORIZONTAL_ALIGNMENT_CENTER, 18.0, 13, Color.WHITE
	)


## Name am Abzeichen bei [param at] (unten, sonst oben, rechts, links), nur wenn er keines der
## Rechtecke in [param avoid] überdeckt; liefert das belegte Rechteck (leer: nichts gezeichnet).
func _draw_name(at: Vector2, text: String, avoid: Array[Rect2]) -> Rect2:
	var f: Font = ToonTheme.font(700)
	var w: float = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	var gap: float = BADGE_R + 3.0
	var anchors: Array[Vector2] = [
		Vector2(-w * 0.5, gap + 11.0),
		Vector2(-w * 0.5, -gap),
		Vector2(gap + 2.0, 5.0),
		Vector2(-gap - 2.0 - w, 5.0),
	]
	for off: Vector2 in anchors:
		var pos: Vector2 = at + off
		var box: Rect2 = Rect2(pos + Vector2(-3.0, -13.0), Vector2(w + 6.0, 18.0))
		var free: bool = true
		for r: Rect2 in avoid:
			if r.intersects(box):
				free = false
				break
		if not free:
			continue
		draw_string_outline(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 7, MapStyle.INK)
		draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, MapStyle.PAPER)
		return box
	return Rect2()


func _draw_markers() -> void:
	for m: MapMarkers.Marker in markers:
		var at: Vector2 = to_screen(m.pos())
		if at.x < -40.0 or at.y < -50.0 or at.x > size.x + 40.0 or at.y > size.y + 40.0:
			continue
		MapStyle.draw_pin(self, m.kind, at, PIN_R, m.id == hot_marker)


func _draw_players() -> void:
	var own: MapModel.Feature = null
	for f: MapModel.Feature in snap.features:
		if f.kind != MapModel.K_PLAYER:
			continue
		if f.is_self:
			own = f
		else:
			MapStyle.draw_player(self, to_screen(f.pos), MapViewMath.facing(f.heading), 9.0, false)
	if own != null:
		MapStyle.draw_player(self, to_screen(own.pos), MapViewMath.facing(own.heading), 12.0, true)
