class_name WallBoxes
extends RefCounted
## Einfache Kollision mit Gebäuden, Händlerstand und geparkten Fahrzeugen (M5.7 Teil 2,
## Playtest-Rückmeldung des Users vom 2026-11-30: „Ich kann in die Gebäude, da kann ich einfach
## durchlaufen“). Das Spiel hat keine Physik-Engine ([PlayerMotion], [VehicleMotion]); statt
## Godot-Kollisionsformen schiebt diese reine Logik einen Kreis (Körper bzw. Fahrzeug) aus
## gedrehten Rechtecken (Grundriss der Hüllquader) heraus.
##
## **Wände:** Eine Liste ist ein [PackedFloat32Array] mit [constant STRIDE] Zahlen je Rechteck:
## Mitte x, Mitte z, halbe Breite (lokal x), halbe Tiefe (lokal z), cos und sin der Drehung
## (Drehung wie `rotation.y` in Godot), Unterkante y0 und Oberkante y1. Die Koordinaten sind
## dieselben wie die des Kreises. Wände ohne Höhenangabe reichen von −[constant UNBOUNDED] bis
## +[constant UNBOUNDED] ([method is_bounded] = false; Fahrzeuge, Maschinen, Grundrisse).
##
## **Begehbare Flächen** (Playtest-Runde 2, Paket W: begehbare Gebäude, Treppen, Turm): Eine
## Flächen-Liste hat [constant FLOOR_STRIDE] Zahlen je Rechteck: dieselben sechs Grundriss-Zahlen,
## dann Oberkante in der Mitte, Steigung je Meter entlang lokal x und lokal z (Rampen; flach = 0),
## Fuß y (Unterkante eines Sockels) und Plattendicke (0 = massiver Sockel bis zum Fuß, > 0 = Platte
## dieser Dicke unter der Oberkante, z. B. Turm-Plattform oder Treppenlauf in der Höhe). Liegt
## eine Fläche höher als eine Stufe über den Füßen, wirkt ihr massiver Teil wie eine Wand
## ([method floor_push]); ihre Unterseite ist eine Decke ([method ceiling]).

const STRIDE: int = 8
const FLOOR_STRIDE: int = 11
## Höhe „ohne Grenze“ für Wände ohne Höhenangabe (m).
const UNBOUNDED: float = 1.0e9


## Hängt ein Rechteck an [param list] an: Mitte ([param cx], [param cz]), halbe Ausdehnung
## ([param hx], [param hz]), Drehung [param yaw] (rad, wie `rotation.y`) und optional die
## Höhe von [param y0] bis [param y1].
static func add(
	list: PackedFloat32Array,
	cx: float,
	cz: float,
	hx: float,
	hz: float,
	yaw: float,
	y0: float = -UNBOUNDED,
	y1: float = UNBOUNDED
) -> void:
	list.append_array(PackedFloat32Array([cx, cz, hx, hz, cos(yaw), sin(yaw), y0, y1]))


static func count(list: PackedFloat32Array) -> int:
	return int(list.size() / float(STRIDE))


## true, wenn Wand [param i] eine Höhenangabe hat (Innenwand, Geländer, Möbel).
static func is_bounded(list: PackedFloat32Array, i: int) -> bool:
	var o: int = i * STRIDE
	return list[o + 6] > -UNBOUNDED * 0.5 or list[o + 7] < UNBOUNDED * 0.5


## true, wenn Wand [param i] den Höhenbereich ]y_lo, y_hi[ schneidet (Berührung zählt nicht).
static func overlaps_y(list: PackedFloat32Array, i: int, y_lo: float, y_hi: float) -> bool:
	var o: int = i * STRIDE
	return list[o + 6] < y_hi and list[o + 7] > y_lo


## Verschiebung, die den Kreis um [param p] mit Radius [param r] aus Rechteck [param i]
## herausschiebt (Vector2.ZERO = keine Berührung). Steckt der Mittelpunkt im Rechteck, geht es
## auf kürzestem Weg zur nächsten Kante hinaus. Die Höhe spielt hier keine Rolle.
static func push_one(list: PackedFloat32Array, i: int, p: Vector2, r: float) -> Vector2:
	return _push(list, i * STRIDE, p, r)


## Schiebt den Kreis nacheinander aus allen Rechtecken; gibt die neue Lage zurück.
static func resolve(list: PackedFloat32Array, p: Vector2, r: float) -> Vector2:
	var q: Vector2 = p
	for i: int in count(list):
		q += push_one(list, i, q, r)
	return q


## true, wenn der Kreis um [param p] mit Radius [param r] ein Rechteck berührt.
static func hits(list: PackedFloat32Array, p: Vector2, r: float) -> bool:
	for i: int in count(list):
		if push_one(list, i, p, r) != Vector2.ZERO:
			return true
	return false


## Nur die Rechtecke, deren Umkreis den Kreis um [param p] mit Radius [param r] erreicht.
static func near(list: PackedFloat32Array, p: Vector2, r: float) -> PackedFloat32Array:
	return _near(list, STRIDE, p, r)


## Verschiebt alle Rechtecke einer Wand- oder Flächen-Liste ([param stride]) um
## ([param dx], [param dz]) (Welt → lokale Render-Koordinaten).
static func shifted(
	list: PackedFloat32Array, stride: int, dx: float, dz: float
) -> PackedFloat32Array:
	var out: PackedFloat32Array = list.duplicate()
	for o: int in range(0, out.size(), stride):
		out[o] += dx
		out[o + 1] += dz
	return out


# --- Begehbare Flächen -----------------------------------------------------------------------


## Hängt eine flache Fläche mit Oberkante [param top] an [param list] an; [param base] = Fuß des
## Sockels, [param slab] = Plattendicke (0 = massiv bis [param base]).
static func add_floor(
	list: PackedFloat32Array,
	cx: float,
	cz: float,
	hx: float,
	hz: float,
	yaw: float,
	top: float,
	base: float,
	slab: float = 0.0
) -> void:
	add_ramp(list, cx, cz, hx, hz, yaw, top, 0.0, 0.0, base, slab)


## Hängt eine Rampe an: Oberkante [param top_c] in der Mitte, Steigung je Meter entlang lokal x
## ([param gx]) und lokal z ([param gz]).
static func add_ramp(
	list: PackedFloat32Array,
	cx: float,
	cz: float,
	hx: float,
	hz: float,
	yaw: float,
	top_c: float,
	gx: float,
	gz: float,
	base: float,
	slab: float = 0.0
) -> void:
	list.append_array(
		PackedFloat32Array([cx, cz, hx, hz, cos(yaw), sin(yaw), top_c, gx, gz, base, slab])
	)


static func floor_count(list: PackedFloat32Array) -> int:
	return int(list.size() / float(FLOOR_STRIDE))


## Nur die Flächen, deren Umkreis den Kreis um [param p] mit Radius [param r] erreicht.
static func near_floors(list: PackedFloat32Array, p: Vector2, r: float) -> PackedFloat32Array:
	return _near(list, FLOOR_STRIDE, p, r)


## Lokale Lage (lx, lz) von [param p] in Fläche [param i] und der nächste Punkt im Rechteck
## (qx, qz): Vector4(lx, lz, qx, qz).
static func _local(list: PackedFloat32Array, o: int, p: Vector2) -> Vector4:
	var dx: float = p.x - list[o]
	var dz: float = p.y - list[o + 1]
	var c: float = list[o + 4]
	var s: float = list[o + 5]
	var lx: float = dx * c - dz * s
	var lz: float = dx * s + dz * c
	return Vector4(
		lx, lz, clampf(lx, -list[o + 2], list[o + 2]), clampf(lz, -list[o + 3], list[o + 3])
	)


## Oberkante der Fläche [param i] am Punkt des Rechtecks, der [param p] am nächsten liegt.
static func floor_top(list: PackedFloat32Array, i: int, p: Vector2) -> float:
	var o: int = i * FLOOR_STRIDE
	var l: Vector4 = _local(list, o, p)
	return list[o + 6] + list[o + 7] * l.z + list[o + 8] * l.w


## Unterkante des massiven Teils der Fläche [param i] am nächsten Punkt zu [param p].
static func floor_bottom(list: PackedFloat32Array, i: int, p: Vector2) -> float:
	var o: int = i * FLOOR_STRIDE
	var slab: float = list[o + 10]
	return floor_top(list, i, p) - slab if slab > 0.0 else list[o + 9]


## Waagerechter Abstand von [param p] zum Rechteck der Fläche [param i] (0 = darin).
static func floor_distance(list: PackedFloat32Array, i: int, p: Vector2) -> float:
	var l: Vector4 = _local(list, i * FLOOR_STRIDE, p)
	return Vector2(l.x - l.z, l.y - l.w).length()


## Höchste Standfläche unter einem Fuß mit Radius [param foot_r] bei [param p], deren
## Oberkante höchstens [param max_y] ist (Stufe); −INF, wenn keine.
static func support(list: PackedFloat32Array, p: Vector2, foot_r: float, max_y: float) -> float:
	var best: float = -INF
	for i: int in floor_count(list):
		if floor_distance(list, i, p) > foot_r:
			continue
		var top: float = floor_top(list, i, p)
		if top <= max_y and top > best:
			best = top
	return best


## Verschiebung, die den Kreis um [param p] (Radius [param r]) aus dem massiven Teil der
## Fläche [param i] schiebt, falls dieser den Körper zwischen [param y_lo] und [param y_hi]
## schneidet (Oberkante über y_lo, Unterkante unter y_hi); sonst Vector2.ZERO.
static func floor_push(
	list: PackedFloat32Array, i: int, p: Vector2, r: float, y_lo: float, y_hi: float
) -> Vector2:
	if floor_distance(list, i, p) >= r:
		return Vector2.ZERO
	if floor_top(list, i, p) <= y_lo or floor_bottom(list, i, p) >= y_hi:
		return Vector2.ZERO
	return _push(list, i * FLOOR_STRIDE, p, r)


## Niedrigste Decke über [param from_y] für einen Kreis um [param p] mit Radius [param r]:
## Unterkanten der Wände mit Höhenangabe und der Flächen, die darüber beginnen; INF = frei.
static func ceiling(
	walls: PackedFloat32Array, floors: PackedFloat32Array, p: Vector2, r: float, from_y: float
) -> float:
	var best: float = INF
	for i: int in count(walls):
		var y0: float = walls[i * STRIDE + 6]
		if y0 > from_y and y0 < best and push_one(walls, i, p, r) != Vector2.ZERO:
			best = y0
	for i: int in floor_count(floors):
		if floor_distance(floors, i, p) >= r:
			continue
		var b: float = floor_bottom(floors, i, p)
		if b > from_y and b < best:
			best = b
	return best


static func _push(list: PackedFloat32Array, o: int, p: Vector2, r: float) -> Vector2:
	var dx: float = p.x - list[o]
	var dz: float = p.y - list[o + 1]
	var hx: float = list[o + 2]
	var hz: float = list[o + 3]
	var c: float = list[o + 4]
	var s: float = list[o + 5]
	# Welt -> Rechteck: lx = dx·cos − dz·sin, lz = dx·sin + dz·cos.
	var lx: float = dx * c - dz * s
	var lz: float = dx * s + dz * c
	if absf(lx) >= hx + r or absf(lz) >= hz + r:
		return Vector2.ZERO
	var qx: float = clampf(lx, -hx, hx)
	var qz: float = clampf(lz, -hz, hz)
	var ex: float = lx - qx
	var ez: float = lz - qz
	var px: float = 0.0
	var pz: float = 0.0
	var d2: float = ex * ex + ez * ez
	if d2 > 1e-12:
		if d2 >= r * r:
			return Vector2.ZERO
		var d: float = sqrt(d2)
		px = ex / d * (r - d)
		pz = ez / d * (r - d)
	else:
		# Mittelpunkt im Rechteck: zur nächsten Kante plus Radius.
		var out_x: float = hx - absf(lx) + r
		var out_z: float = hz - absf(lz) + r
		if out_x <= out_z:
			px = out_x * (1.0 if lx >= 0.0 else -1.0)
		else:
			pz = out_z * (1.0 if lz >= 0.0 else -1.0)
	# Rechteck -> Welt: wx = lx·cos + lz·sin, wz = −lx·sin + lz·cos.
	return Vector2(px * c + pz * s, -px * s + pz * c)


static func _near(
	list: PackedFloat32Array, stride: int, p: Vector2, r: float
) -> PackedFloat32Array:
	var out: PackedFloat32Array = []
	for o: int in range(0, list.size(), stride):
		var reach: float = Vector2(list[o + 2], list[o + 3]).length() + r
		if Vector2(list[o], list[o + 1]).distance_squared_to(p) <= reach * reach:
			out.append_array(list.slice(o, o + stride))
	return out
