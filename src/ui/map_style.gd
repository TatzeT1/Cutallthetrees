class_name MapStyle
extends RefCounted
## Zeichenstil der großen Karte und der Minimap (M6 Teil 4): Farben je Merkmal-Art, Symbole
## (farbiges Abzeichen mit Tinten-Rand und weißem Zeichen), Flächen, Linien, Kreise und der
## Spieler-Pfeil. Alles über [CanvasItem]-Zeichenbefehle, keine Texturen; passt zum Cartoon-HUD
## ([ToonTheme]). Erscheinung der Legende: [method legend_kinds].

const INK: Color = ToonTheme.COLOR_INK
const PAPER: Color = ToonTheme.COLOR_PAPER
const COLORS: Dictionary[String, Color] = {
	MapModel.K_BASE: Color(0.98, 0.78, 0.22),
	MapModel.K_OFFICE: Color(0.36, 0.70, 0.96),
	MapModel.K_TRADER: Color(0.96, 0.66, 0.16),
	MapModel.K_SHOP: Color(0.98, 0.46, 0.38),
	MapModel.K_STAND: Color(0.99, 0.62, 0.52),
	MapModel.K_YARD: Color(0.72, 0.50, 0.28),
	MapModel.K_VEHICLE: Color(0.36, 0.66, 0.94),
	MapModel.K_STORAGE: Color(0.94, 0.58, 0.22),
	MapModel.K_INTAKE: Color(0.78, 0.46, 0.22),
	MapModel.K_STATION: Color(0.20, 0.68, 0.66),
	MapModel.K_VILLAGE: Color(0.78, 0.56, 0.42),
	MapModel.K_AIRSTRIP: Color(0.62, 0.64, 0.74),
	MapModel.K_JETTY: Color(0.46, 0.60, 0.84),
	MapModel.K_PLAYER: Color(0.99, 0.99, 0.99),
	"pin": Color(0.98, 0.46, 0.38),
	"cut": Color(0.96, 0.62, 0.16),
	"stock": Color(0.72, 0.50, 0.28),
	"build": Color(0.36, 0.66, 0.94),
	"avoid": Color(0.84, 0.22, 0.22),
}
const ZONE_COLORS: Dictionary[String, Color] = {
	MapModel.Z_FACTORY: Color(0.98, 0.56, 0.20),
	MapModel.Z_PLANTATION: Color(0.50, 0.90, 0.36),
	MapModel.Z_STAFF: Color(0.36, 0.70, 0.96),
}
## Farben der Personal-Gebiete je Aufgabe (M6 Teil 3).
const STAFF_COLORS: Dictionary[String, Color] = {
	"clear": Color(0.98, 0.52, 0.30),
	"plant": Color(0.55, 0.92, 0.38),
	"tend": Color(0.30, 0.80, 0.55),
	"maintain": Color(0.96, 0.84, 0.30),
	"guard": Color(0.40, 0.62, 0.98),
	"habitat": Color(0.32, 0.82, 0.84),
}
const LINE_COLORS: Dictionary[String, Color] = {
	MapModel.L_TRUCK: Color(0.12, 0.62, 0.62),
	MapModel.L_CARRIER: Color(0.98, 0.92, 0.70),
}
const COLOR_FRONT: Color = Color(0.99, 0.42, 0.30)
const COLOR_CONCESSION: Color = Color(1.0, 0.97, 0.86)
const COLOR_CLEARED: Color = Color(0.86, 0.66, 0.40)
## Legende der Karte: Art → Name (Übersetzung `MAP_KIND_<ART>`), in Anzeige-Reihenfolge.
const LEGEND: PackedStringArray = [
	MapModel.K_BASE,
	MapModel.K_OFFICE,
	MapModel.K_TRADER,
	MapModel.K_SHOP,
	MapModel.K_YARD,
	MapModel.K_STORAGE,
	MapModel.K_INTAKE,
	MapModel.K_STATION,
	MapModel.K_VEHICLE,
	MapModel.K_VILLAGE,
	MapModel.K_AIRSTRIP,
]


static func color_of(kind: String) -> Color:
	return COLORS.get(kind, PAPER)


## Arten der Legende, die der Spielstand gerade zeigt (Basislager und Händler immer).
static func legend_kinds(snap: MapModel.Snapshot) -> PackedStringArray:
	var out: PackedStringArray = []
	for k: String in LEGEND:
		if snap.has_kind(k):
			out.append(k)
	return out


## Fasst Merkmale zusammen, deren Bildschirmlagen [param pts] näher als [param min_px] beieinander
## liegen (Basislager, Händler und Laden stehen auf der Übersicht fast aufeinander). Je Gruppe die
## Indizes in [param feats]; der erste ist der wichtigste (Reihenfolge von [constant LEGEND]).
static func cluster(
	feats: Array[MapModel.Feature], pts: PackedVector2Array, min_px: float
) -> Array[PackedInt32Array]:
	var order: Array[int] = []
	for i: int in feats.size():
		order.append(i)
	order.sort_custom(
		func(a: int, b: int) -> bool:
			var pa: int = LEGEND.find(feats[a].kind)
			var pb: int = LEGEND.find(feats[b].kind)
			pa = pa if pa >= 0 else 99
			pb = pb if pb >= 0 else 99
			return pa < pb if pa != pb else a < b
	)
	var groups: Array[PackedInt32Array] = []
	for i: int in order:
		var placed: bool = false
		for k: int in groups.size():
			if pts[groups[k][0]].distance_to(pts[i]) < min_px:
				groups[k].append(i)
				placed = true
				break
		if not placed:
			groups.append(PackedInt32Array([i]))
	return groups


## Abzeichen: Kreis mit Tinten-Rand und weißem Zeichen der Art [param kind] bei [param at],
## Radius [param r] Pixel.
static func draw_badge(ci: CanvasItem, kind: String, at: Vector2, r: float) -> void:
	ci.draw_circle(at + Vector2(0.0, r * 0.14), r + 1.5, Color(0, 0, 0, 0.28))
	ci.draw_circle(at, r + 1.5, INK)
	ci.draw_circle(at, r, color_of(kind))
	ci.draw_arc(at, r * 0.78, PI * 1.1, PI * 1.75, 10, Color(1, 1, 1, 0.35), maxf(r * 0.12, 1.0))
	_glyph(ci, kind, at, r * 0.56)


## Spieler-Pfeil: weißes Dreieck mit Tinten-Rand, Spitze in Blickrichtung [param dir]
## (Bildschirm-Einheitsvektor). [param own] = eigener Spieler (größer, Sonne-Gelb).
static func draw_player(ci: CanvasItem, at: Vector2, dir: Vector2, r: float, own: bool) -> void:
	var side: Vector2 = dir.orthogonal()
	var tip: Vector2 = at + dir * r * 1.25
	var left: Vector2 = at - dir * r * 0.8 + side * r * 0.85
	var right: Vector2 = at - dir * r * 0.8 - side * r * 0.85
	var notch: Vector2 = at - dir * r * 0.35
	var pts: PackedVector2Array = PackedVector2Array([tip, left, notch, right])
	var fill: Color = ToonTheme.COLOR_SUN if own else ToonTheme.COLOR_TEAL
	ci.draw_circle(at, r * 1.45, Color(1, 1, 1, 0.28) if own else Color(1, 1, 1, 0.0))
	ci.draw_colored_polygon(_grow(pts, at, 1.0 + 2.0 / r), INK)
	ci.draw_colored_polygon(pts, fill)


## Markierung (Nadel): Tropfen mit Spitze auf [param at], Kopf darüber.
static func draw_pin(
	ci: CanvasItem, kind: String, at: Vector2, r: float, hot: bool = false
) -> void:
	var head: Vector2 = at + Vector2(0.0, -r * 1.55)
	var col: Color = color_of(kind)
	var tri: PackedVector2Array = PackedVector2Array(
		[head + Vector2(-r * 0.82, r * 0.5), head + Vector2(r * 0.82, r * 0.5), at]
	)
	ci.draw_circle(at, r * 0.32, Color(0, 0, 0, 0.3))
	ci.draw_colored_polygon(_grow(tri, head, 1.18), INK)
	ci.draw_circle(head, r + 1.8, INK)
	ci.draw_colored_polygon(tri, col)
	ci.draw_circle(head, r, col)
	if hot:
		ci.draw_arc(head, r + 3.5, 0.0, TAU, 24, Color(1, 1, 1, 0.9), 2.0)
	_glyph(ci, kind, head, r * 0.62)


## Gestrichelter Kreis (Konzessionsgrenze): Striche etwa alle 2 · [param dash_px] Pixel auf dem
## Umfang. Mit [param view] (Rechteck in Pixeln, leer = alles) entfallen Striche außerhalb.
static func draw_dashed_circle(
	ci: CanvasItem,
	c: Vector2,
	r_px: float,
	col: Color,
	width: float,
	dash_px: float = 14.0,
	view: Rect2 = Rect2()
) -> void:
	if r_px < 2.0:
		return
	var n: int = clampi(roundi(TAU * r_px / (dash_px * 2.0)), 12, 720)
	var step: float = TAU / float(n)
	for i: int in n:
		var a: float = float(i) * step
		if view.has_area() and not view.has_point(c + Vector2.from_angle(a + step * 0.27) * r_px):
			continue
		ci.draw_arc(c, r_px, a, a + step * 0.55, 6, col, width, true)


## Gestrichelte Linie entlang [param pts] (Pixel).
static func draw_dashed_path(
	ci: CanvasItem, pts: PackedVector2Array, col: Color, width: float, dash: float, gap: float
) -> void:
	for i: int in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		var seg: float = a.distance_to(b)
		if seg < 0.5:
			continue
		var dir: Vector2 = (b - a) / seg
		var t: float = 0.0
		while t < seg:
			var e: float = minf(t + dash, seg)
			ci.draw_line(a + dir * t, a + dir * e, col, width, true)
			t += dash + gap


static func _grow(pts: PackedVector2Array, about: Vector2, k: float) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in pts:
		out.append(about + (p - about) * k)
	return out


## Weißes Zeichen der Art im Abzeichen (Einheit [param u] Pixel ≈ halbe Zeichenbreite).
static func _glyph(ci: CanvasItem, kind: String, c: Vector2, u: float) -> void:
	var w: Color = Color(1, 1, 1, 1)
	var lw: float = maxf(u * 0.3, 1.2)
	match kind:
		MapModel.K_BASE, MapModel.K_VILLAGE:
			ci.draw_colored_polygon(
				PackedVector2Array(
					[c + Vector2(-u, 0.1 * u), c + Vector2(0, -u), c + Vector2(u, 0.1 * u)]
				),
				w
			)
			ci.draw_rect(Rect2(c + Vector2(-0.68 * u, 0.1 * u), Vector2(1.36 * u, 0.9 * u)), w)
		MapModel.K_OFFICE:
			ci.draw_line(c + Vector2(-0.6 * u, u), c + Vector2(-0.6 * u, -u), w, lw)
			ci.draw_colored_polygon(
				PackedVector2Array(
					[
						c + Vector2(-0.6 * u, -u),
						c + Vector2(u, -0.4 * u),
						c + Vector2(-0.6 * u, 0.2 * u)
					]
				),
				w
			)
		MapModel.K_TRADER:
			ci.draw_arc(c, u * 0.85, 0.0, TAU, 16, w, lw)
			ci.draw_line(c + Vector2(0, -0.5 * u), c + Vector2(0, 0.5 * u), w, lw)
		MapModel.K_SHOP, MapModel.K_STAND:
			ci.draw_rect(Rect2(c + Vector2(-0.8 * u, -0.2 * u), Vector2(1.6 * u, 1.2 * u)), w)
			ci.draw_arc(c + Vector2(0, -0.2 * u), 0.5 * u, PI, TAU, 8, w, lw)
		MapModel.K_YARD:
			for p: Vector2 in [Vector2(-0.55, 0.45), Vector2(0.55, 0.45), Vector2(0.0, -0.45)]:
				ci.draw_circle(c + p * u, 0.5 * u, w)
		MapModel.K_VEHICLE, MapModel.K_STATION:
			ci.draw_rect(Rect2(c + Vector2(-u, -0.5 * u), Vector2(2.0 * u, 0.9 * u)), w)
			ci.draw_circle(c + Vector2(-0.55 * u, 0.6 * u), 0.3 * u, w)
			ci.draw_circle(c + Vector2(0.55 * u, 0.6 * u), 0.3 * u, w)
		MapModel.K_STORAGE:
			ci.draw_rect(Rect2(c - Vector2(u, u) * 0.85, Vector2(u, u) * 1.7), w, false, lw)
			ci.draw_line(c + Vector2(-0.85 * u, 0), c + Vector2(0.85 * u, 0), w, lw)
		MapModel.K_INTAKE:
			ci.draw_colored_polygon(
				PackedVector2Array(
					[
						c + Vector2(-u, -0.8 * u),
						c + Vector2(u, -0.8 * u),
						c + Vector2(0.2 * u, 0.1 * u),
						c + Vector2(0.2 * u, 0.9 * u),
						c + Vector2(-0.2 * u, 0.9 * u),
						c + Vector2(-0.2 * u, 0.1 * u)
					]
				),
				w
			)
		MapModel.K_AIRSTRIP:
			ci.draw_line(c + Vector2(-u, 0), c + Vector2(u, 0), w, lw * 1.6)
			ci.draw_line(c + Vector2(-0.4 * u, 0), c + Vector2(0.4 * u, 0), INK, lw * 0.6)
		MapModel.K_JETTY:
			ci.draw_line(c + Vector2(0, -u), c + Vector2(0, u), w, lw)
			ci.draw_line(c + Vector2(-0.7 * u, -u), c + Vector2(0.7 * u, -u), w, lw)
		"pin":
			ci.draw_circle(c, 0.55 * u, w)
		"cut":
			ci.draw_line(
				c + Vector2(-0.8 * u, 0.8 * u), c + Vector2(0.8 * u, -0.8 * u), w, lw * 1.2
			)
			ci.draw_line(c + Vector2(-0.8 * u, -0.1 * u), c + Vector2(0.1 * u, -0.8 * u), w, lw)
		"stock":
			ci.draw_rect(Rect2(c - Vector2(u, u) * 0.7, Vector2(u, u) * 1.4), w)
		"build":
			ci.draw_colored_polygon(
				PackedVector2Array(
					[
						c + Vector2(-0.9 * u, 0.7 * u),
						c + Vector2(0, -0.9 * u),
						c + Vector2(0.9 * u, 0.7 * u)
					]
				),
				w
			)
		"avoid":
			ci.draw_line(
				c + Vector2(-0.7 * u, -0.7 * u), c + Vector2(0.7 * u, 0.7 * u), w, lw * 1.3
			)
			ci.draw_line(
				c + Vector2(0.7 * u, -0.7 * u), c + Vector2(-0.7 * u, 0.7 * u), w, lw * 1.3
			)
		_:
			ci.draw_circle(c, 0.5 * u, w)
