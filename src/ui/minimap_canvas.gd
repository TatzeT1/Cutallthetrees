class_name MinimapCanvas
extends Control
## Zeichenfläche der Minimap ([Minimap], M6 Teil 4): quadratischer Ausschnitt der Umgebung um den
## Spieler, Norden oben, Spieler-Pfeil mit Blickrichtung in der Mitte. Zeigt Gelände ([MapTexture]),
## Rodungsfront, Plantage, Werk, Händler, Laden, Wege und die eigenen Markierungen; Ziele außerhalb
## des Ausschnitts bleiben weg (der Kompass oben zeigt ihre Richtung). Der Inhalt
## ([MapModel.Snapshot]) kommt zweimal je Sekunde von [MapUi], die Spielerlage jedes Bild.
## Rahmen, Rundung und Beschriftung liegen im Elternknoten [Minimap].

const SIZE_PX: float = 188.0
const BADGE_R: float = 7.5
const PIN_R: float = 6.0
const CLUSTER_PX: float = 15.0
const COLOR_SEA: Color = Color(0.14, 0.24, 0.34)

var snap: MapModel.Snapshot = null
var markers: Array[MapMarkers.Marker] = []
## Radius des Ausschnitts in Metern (halbe Kantenlänge).
var radius_m: float = 120.0
var player: Vector2 = Vector2.ZERO
var heading: float = 0.0


func _init() -> void:
	name = "MinimapCanvas"
	size = Vector2(SIZE_PX, SIZE_PX)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Spielerlage und Blickrichtung (jedes Bild); zeichnet nur bei Änderung neu.
func set_player(p: Vector2, h: float) -> void:
	if p.is_equal_approx(player) and is_equal_approx(h, heading):
		return
	player = p
	heading = h
	queue_redraw()


func set_radius(r: float) -> void:
	if is_equal_approx(r, radius_m):
		return
	radius_m = r
	queue_redraw()


func set_snapshot(s: MapModel.Snapshot, marks: Array[MapMarkers.Marker]) -> void:
	snap = s
	markers = marks
	queue_redraw()


func _mpp() -> float:
	return 2.0 * radius_m / SIZE_PX


func _to_screen(w: Vector2) -> Vector2:
	return MapViewMath.to_screen(w, player, _mpp(), size)


# --- Zeichnen ------------------------------------------------------------------------------


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_SEA)
	var pick: Array = MapTexture.pick(player, radius_m)
	var tex: Texture2D = pick[0]
	if tex != null:
		var th: float = pick[1]
		var uv: Rect2 = MapTexture.uv_rect(player, radius_m, th)
		var k: float = float(tex.get_width())
		draw_texture_rect_region(
			tex, Rect2(Vector2.ZERO, size), Rect2(uv.position * k, uv.size * k)
		)
	if snap != null:
		_draw_snapshot()
	for m: MapMarkers.Marker in markers:
		var at: Vector2 = _to_screen(m.pos())
		if _inside(at, 12.0):
			MapStyle.draw_pin(self, m.kind, at, PIN_R)
	MapStyle.draw_player(self, size * 0.5, MapViewMath.facing(heading), 8.5, true)
	_draw_others()


func _inside(at: Vector2, pad: float) -> bool:
	return at.x >= -pad and at.y >= -pad and at.x <= size.x + pad and at.y <= size.y + pad


func _draw_snapshot() -> void:
	var c0: Vector2 = _to_screen(Vector2.ZERO)
	var mpp: float = _mpp()
	if snap.front_rho > 1.0:
		var pts: PackedVector2Array = _circle(c0, snap.front_rho / mpp)
		if _near(c0, snap.front_rho / mpp):
			draw_colored_polygon(pts, Color(MapStyle.COLOR_CLEARED, 0.3))
			pts.append(pts[0])
			draw_polyline(pts, Color(MapStyle.INK, 0.8), 4.5, true)
			draw_polyline(pts, MapStyle.COLOR_FRONT, 2.5, true)
	for z: MapModel.Zone in snap.zones:
		var col: Color = MapStyle.ZONE_COLORS.get(z.kind, MapStyle.PAPER)
		var r: Rect2 = Rect2(_to_screen(z.rect.position), z.rect.size / mpp)
		draw_rect(r, Color(col, 0.45))
		draw_rect(r, Color(MapStyle.INK, 0.85), false, 1.5)
	if snap.conc_rho > 1.0 and _near(c0, snap.conc_rho / mpp):
		MapStyle.draw_dashed_circle(
			self,
			c0,
			snap.conc_rho / mpp,
			MapStyle.COLOR_CONCESSION,
			2.5,
			10.0,
			Rect2(Vector2.ZERO, size).grow(30.0)
		)
	if snap.border.size() >= 3:
		var bp: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in snap.border:
			bp.append(_to_screen(p))
		bp.append(bp[0])
		draw_polyline(bp, Color(MapStyle.INK, 0.8), 4.5, true)
		draw_polyline(bp, MapStyle.COLOR_BORDER, 2.5, true)
	for ln: MapModel.Line in snap.lines:
		var line_pts: PackedVector2Array = PackedVector2Array()
		for p: Vector2 in ln.pts:
			line_pts.append(_to_screen(p))
		var lc: Color = MapStyle.LINE_COLORS.get(ln.kind, MapStyle.PAPER)
		if ln.kind == MapModel.L_TRUCK:
			draw_polyline(line_pts, Color(MapStyle.INK, 0.8), 4.0, true)
			draw_polyline(line_pts, lc, 2.2, true)
		else:
			MapStyle.draw_dashed_path(self, line_pts, lc, 2.2, 6.0, 4.0)
	_draw_features()


## Liegt der Kreis (Mitte [param c], Radius [param r]) in Reichweite des Ausschnitts?
func _near(c: Vector2, r: float) -> bool:
	var d: float = c.distance_to(size * 0.5)
	return absf(d - r) <= size.x * 0.75 or d <= r


func _circle(c: Vector2, r_px: float) -> PackedVector2Array:
	var n: int = clampi(roundi(r_px / 4.0), 32, 256)
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in n:
		pts.append(c + Vector2.from_angle(TAU * float(i) / float(n)) * r_px)
	return pts


func _draw_features() -> void:
	var feats: Array[MapModel.Feature] = []
	var pts: PackedVector2Array = PackedVector2Array()
	for f: MapModel.Feature in snap.features:
		if f.kind == MapModel.K_PLAYER:
			continue
		var at: Vector2 = _to_screen(f.pos)
		if _inside(at, 10.0):
			feats.append(f)
			pts.append(at)
	for group: PackedInt32Array in MapStyle.cluster(feats, pts, CLUSTER_PX):
		var at: Vector2 = pts[group[0]]
		MapStyle.draw_badge(self, feats[group[0]].kind, at, BADGE_R)
		if group.size() > 1:
			var chip: Vector2 = at + Vector2(BADGE_R, -BADGE_R)
			draw_circle(chip, 6.0, MapStyle.INK)
			draw_circle(chip, 4.8, ToonTheme.COLOR_CORAL)


func _draw_others() -> void:
	if snap == null:
		return
	for f: MapModel.Feature in snap.features:
		if f.kind == MapModel.K_PLAYER and not f.is_self:
			var at: Vector2 = _to_screen(f.pos)
			if _inside(at, 8.0):
				MapStyle.draw_player(self, at, MapViewMath.facing(f.heading), 6.5, false)
