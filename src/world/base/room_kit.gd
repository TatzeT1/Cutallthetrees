class_name RoomKit
extends RefCounted
## Kleinkram der Starträume aus einfachen Kästen ([RoomBatch]): Paletten, Kisten, Kanister, Fässer,
## Rundholz, Späne, Pflanzen, Spinde, Matten, Kabel. Alle Teile stehen am Boden bei [param at]
## (Weltmeter, y = 0) und drehen sich um [param yaw]; Maße sind Richtwerte für die Dichte, keine
## Modelle. Teil von [RoomProps] und [RoomPropsWork].

const CRATE: Color = Color(0.55, 0.4, 0.22)
const PLANK: Color = Color(0.66, 0.5, 0.3)
const BARK: Color = Color(0.34, 0.22, 0.12)
const BLACK: Color = Color(0.04, 0.04, 0.05)


## Ein Teil im Koordinatensystem des Stücks: Mitte [param local] (x, y, z), gedreht um [param yaw].
static func part(
	b: RoomBatch, mat: Material, at: Vector3, yaw: float, local: Vector3, size: Vector3
) -> void:
	b.box(mat, at + Basis(Vector3.UP, yaw) * local, size, yaw)


## Europalette (1,2 x 0,8 m).
static func pallet(b: RoomBatch, at: Vector3, yaw: float = 0.0, lift: float = 0.0) -> void:
	var wood: Material = RoomMats.flat(PLANK.darkened(0.12), 0.95)
	var base: Vector3 = at + Vector3(0.0, lift, 0.0)
	for sx: float in [-0.52, 0.0, 0.52]:
		part(b, wood, base, yaw, Vector3(sx, 0.045, 0.0), Vector3(0.12, 0.09, 0.8))
	for k: int in 5:
		part(
			b,
			wood,
			base,
			yaw,
			Vector3(0.0, 0.1, -0.33 + 0.165 * float(k)),
			Vector3(1.2, 0.03, 0.13)
		)


## Kiste mit zwei Leisten; Mitte unten bei [param at].
static func crate(
	b: RoomBatch, at: Vector3, size: Vector3, yaw: float = 0.0, col: Color = CRATE
) -> void:
	var m: Material = RoomMats.flat(col, 0.9)
	var band: Material = RoomMats.flat(col.darkened(0.3), 0.9)
	part(b, m, at, yaw, Vector3(0.0, size.y * 0.5, 0.0), size)
	for sgn: float in [-1.0, 1.0]:
		part(
			b,
			band,
			at,
			yaw,
			Vector3(sgn * size.x * 0.32, size.y * 0.5, 0.0),
			Vector3(size.x * 0.1, size.y + 0.02, size.z + 0.02)
		)


## Sack (flacher Quader, helle Farbe).
static func sack(
	b: RoomBatch, at: Vector3, yaw: float, col: Color = Color(0.72, 0.66, 0.5)
) -> void:
	part(b, RoomMats.flat(col, 1.0), at, yaw, Vector3(0.0, 0.11, 0.0), Vector3(0.62, 0.22, 0.38))


## Fass (kantig) mit zwei Reifen.
static func barrel(b: RoomBatch, at: Vector3, col: Color) -> void:
	b.box(RoomMats.flat(col, 0.6, 0.2), at + Vector3(0.0, 0.45, 0.0), Vector3(0.52, 0.9, 0.52), 0.4)
	for y: float in [0.2, 0.7]:
		b.box(
			RoomMats.flat(col.darkened(0.35), 0.5, 0.3),
			at + Vector3(0.0, y, 0.0),
			Vector3(0.55, 0.05, 0.55),
			0.4
		)


## Kanister mit Griff und Kappe.
static func jerrycan(b: RoomBatch, at: Vector3, yaw: float, col: Color) -> void:
	var m: Material = RoomMats.flat(col, 0.5, 0.1)
	part(b, m, at, yaw, Vector3(0.0, 0.23, 0.0), Vector3(0.36, 0.46, 0.17))
	part(b, m, at, yaw, Vector3(-0.08, 0.5, 0.0), Vector3(0.14, 0.06, 0.1))
	part(b, RoomMats.flat(BLACK), at, yaw, Vector3(0.1, 0.49, 0.0), Vector3(0.07, 0.05, 0.07))


## Rundholz-Stapel: [param rows] Lagen (unten [param rows] Stämme), Stämme liegen entlang der
## Richtung [param yaw].
static func log_stack(b: RoomBatch, at: Vector3, yaw: float, length: float, rows: int) -> void:
	var bark: Material = RoomMats.flat(BARK, 0.95)
	var cut: Material = RoomMats.flat(Color(0.7, 0.55, 0.34), 0.9)
	for row: int in rows:
		for k: int in rows - row:
			var lx: float = (float(k) - float(rows - row - 1) * 0.5) * 0.37
			part(
				b,
				bark,
				at,
				yaw,
				Vector3(0.0, 0.18 + 0.32 * float(row), lx),
				Vector3(length, 0.34, 0.34)
			)
			part(
				b,
				cut,
				at,
				yaw,
				Vector3(length * 0.5 + 0.005, 0.18 + 0.32 * float(row), lx),
				Vector3(0.012, 0.3, 0.3)
			)


## Späne-Haufen: drei flache Lagen.
static func chips(b: RoomBatch, at: Vector3, scale: float = 1.0) -> void:
	var m: Material = RoomMats.flat(Color(0.8, 0.62, 0.36), 1.0)
	b.box(m, at + Vector3(0.0, 0.04 * scale, 0.0), Vector3(1.0, 0.08, 0.8) * scale, 0.3)
	b.box(m, at + Vector3(0.05, 0.11 * scale, 0.0), Vector3(0.6, 0.08, 0.5) * scale, 0.9)
	b.box(m, at + Vector3(0.0, 0.17 * scale, 0.02), Vector3(0.28, 0.08, 0.26) * scale, 0.1)


## Topfpflanze: Topf, Stamm und kreuzende Blätter.
static func plant(b: RoomBatch, at: Vector3, height: float = 1.1) -> void:
	b.box(
		RoomMats.flat(Color(0.55, 0.35, 0.25), 0.8),
		at + Vector3(0.0, 0.17, 0.0),
		Vector3(0.34, 0.34, 0.34)
	)
	b.box(
		RoomMats.flat(Color(0.18, 0.12, 0.08)),
		at + Vector3(0.0, 0.34, 0.0),
		Vector3(0.3, 0.02, 0.3)
	)
	var leaf: Material = RoomMats.flat(Color(0.16, 0.42, 0.2), 0.7)
	b.box(
		RoomMats.flat(Color(0.3, 0.22, 0.12)),
		at + Vector3(0.0, 0.35 + height * 0.3, 0.0),
		Vector3(0.05, height * 0.6, 0.05)
	)
	for k: int in 4:
		var y: float = 0.5 + height * 0.2 * float(k)
		b.box(
			leaf,
			at + Vector3(0.0, y, 0.0),
			Vector3(0.62 - 0.08 * float(k), 0.04, 0.26),
			0.7 * float(k)
		)
		b.box(
			leaf,
			at + Vector3(0.0, y + 0.06, 0.0),
			Vector3(0.26, 0.04, 0.55 - 0.07 * float(k)),
			0.7 * float(k)
		)


## Spindreihe mit [param n] Türen, Front in Richtung [param yaw] (0 = +z), Mitte unten bei
## [param at].
static func lockers(b: RoomBatch, at: Vector3, yaw: float, n: int, col: Color) -> void:
	var body: Material = RoomMats.flat(col, 0.55, 0.3)
	var dark: Material = RoomMats.flat(col.darkened(0.45), 0.6, 0.3)
	var w: float = 0.5
	for k: int in n:
		var lx: float = (float(k) - float(n - 1) * 0.5) * w
		part(b, body, at, yaw, Vector3(lx, 0.95, 0.0), Vector3(w - 0.015, 1.9, 0.5))
		part(b, dark, at, yaw, Vector3(lx, 1.65, 0.255), Vector3(0.3, 0.03, 0.02))
		part(b, dark, at, yaw, Vector3(lx, 1.55, 0.255), Vector3(0.3, 0.03, 0.02))
		part(
			b,
			RoomMats.flat(Color(0.75, 0.75, 0.7), 0.3, 0.8),
			at,
			yaw,
			Vector3(lx + 0.15, 1.0, 0.26),
			Vector3(0.03, 0.14, 0.03)
		)


## Kabel am Boden oder in der Luft: Linienzug [param pts] mit Dicke [param th].
static func cable(b: RoomBatch, pts: Array[Vector3], th: float, col: Color = BLACK) -> void:
	var m: Material = RoomMats.flat(col, 0.7)
	for i: int in pts.size() - 1:
		var a: Vector3 = pts[i]
		var z: Vector3 = pts[i + 1]
		var d: Vector3 = z - a
		var mid: Vector3 = (a + z) * 0.5
		if absf(d.x) >= absf(d.z) and absf(d.x) > absf(d.y):
			b.box(m, mid, Vector3(absf(d.x) + th, th, th))
		elif absf(d.y) >= absf(d.z):
			b.box(m, mid, Vector3(th, absf(d.y) + th, th))
		else:
			b.box(m, mid, Vector3(th, th, absf(d.z) + th))


## Feuerlöscher an der Wand: Körper, Kopf und Schlauch; Mitte der Rückseite bei [param at].
static func extinguisher(b: RoomBatch, at: Vector3, yaw: float) -> void:
	part(
		b,
		RoomMats.flat(Color(0.7, 0.08, 0.06), 0.4),
		at,
		yaw,
		Vector3(0.0, 0.0, 0.1),
		Vector3(0.16, 0.5, 0.16)
	)
	part(b, RoomMats.flat(BLACK), at, yaw, Vector3(0.0, 0.3, 0.1), Vector3(0.1, 0.1, 0.1))
	part(b, RoomMats.flat(BLACK), at, yaw, Vector3(0.0, -0.1, 0.19), Vector3(0.04, 0.2, 0.03))
