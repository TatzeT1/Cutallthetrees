class_name WallBoxes
extends RefCounted
## Einfache Kollision mit Gebäuden, Händlerstand und geparkten Fahrzeugen (M5.7 Teil 2,
## Playtest-Rückmeldung des Users vom 2026-11-30: „Ich kann in die Gebäude, da kann ich einfach
## durchlaufen“). Das Spiel hat keine Physik-Engine ([PlayerMotion], [VehicleMotion]); statt
## Godot-Kollisionsformen schiebt diese reine Logik einen Kreis (Körper bzw. Fahrzeug) aus
## gedrehten Rechtecken (Grundriss der Hüllquader) heraus.
##
## Eine Liste ist ein [PackedFloat32Array] mit [constant STRIDE] Zahlen je Rechteck:
## Mitte x, Mitte z, halbe Breite (lokal x), halbe Tiefe (lokal z), cos und sin der Drehung
## (Drehung wie `rotation.y` in Godot). Die Koordinaten sind dieselben wie die des Kreises.

const STRIDE: int = 6


## Hängt ein Rechteck an [param list] an: Mitte ([param cx], [param cz]), halbe Ausdehnung
## ([param hx], [param hz]) und Drehung [param yaw] (rad, wie `rotation.y`).
static func add(
	list: PackedFloat32Array, cx: float, cz: float, hx: float, hz: float, yaw: float
) -> void:
	list.append_array(PackedFloat32Array([cx, cz, hx, hz, cos(yaw), sin(yaw)]))


static func count(list: PackedFloat32Array) -> int:
	return int(list.size() / float(STRIDE))


## Verschiebung, die den Kreis um [param p] mit Radius [param r] aus Rechteck [param i]
## herausschiebt (Vector2.ZERO = keine Berührung). Steckt der Mittelpunkt im Rechteck, geht es
## auf kürzestem Weg zur nächsten Kante hinaus.
static func push_one(list: PackedFloat32Array, i: int, p: Vector2, r: float) -> Vector2:
	var o: int = i * STRIDE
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
	var out: PackedFloat32Array = []
	for i: int in count(list):
		var o: int = i * STRIDE
		var reach: float = Vector2(list[o + 2], list[o + 3]).length() + r
		if Vector2(list[o], list[o + 1]).distance_squared_to(p) <= reach * reach:
			out.append_array(list.slice(o, o + STRIDE))
	return out
