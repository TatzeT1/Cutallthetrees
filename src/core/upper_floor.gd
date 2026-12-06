class_name UpperFloor
extends RefCounted
## Geometrie und Zustand des 1. Obergeschosses (Vorstandsetage, `docs/PLAN_BASIS.md` Abschnitt 9):
## Treppe im Flur, Boden über Flur und Gym, Wände, Balkon und Fahrstuhlschacht. Der Kern kennt nur
## Rechtecke und Höhen; die Ansicht ([UpperFloorView]) zeichnet sie und reicht [method walls] und
## [method floors] an die Kollision ([PlayerMotion], [WallBoxes]) weiter. Die Treppe läuft als
## Rampe durch die Mitten der Stufen: sie trägt den Spieler, ohne dass er an Stufenkanten hängt.
## Vor dem Freischalten ist die Treppe mit Band und Sperrwänden zu. Reine Logik ohne Nodes.

## Höhe der Brüstungen (m) und halbe Dicke der Wandboxen (m).
const RAIL_H: float = 1.0
const WALL_HALF: float = 0.2
## Trennwand zwischen Lounge (Süd) und Büro (Nord): Lage in z und Durchgang in x.
const PARTITION_Z: float = 15.0
const OPENING_X0: float = 41.0
const OPENING_X1: float = 45.0
## Glastür zum Balkon: halbe Breite (m) um die Mitte des Balkons.
const DOOR_HALF_M: float = 0.7
## Oberes Ende der Treppengeländer: so weit (m) vom Kopf bleibt die Treppe seitlich offen.
const RAIL_TOP_GAP_M: float = 0.9
## Unteres Ende: so weit (m) vor dem Fuß beginnt das Geländer (seitlicher Einstieg).
const RAIL_FOOT_GAP_M: float = 0.45
## Dicke der Platte unter dem Balkon (m).
const BALCONY_SLAB_M: float = 0.2


## Gibt es das Obergeschoss in den Daten?
static func enabled(defs: Defs) -> bool:
	return defs.base.upper != null and defs.base.room(defs.base.upper.room) != null


## Ist das Obergeschoss freigeschaltet?
static func unlocked(defs: Defs, state: GameState) -> bool:
	return enabled(defs) and state.base.rooms.has(defs.base.upper.room)


## Grundriss des Geschosses in Weltmetern (x, z).
static func shell(defs: Defs) -> Rect2:
	var r: DefsBase.RoomDef = defs.base.room(defs.base.upper.room)
	return FactoryWorks.rect_world(r.rect.position.x, r.rect.position.y, r.rect.size)


## Höhe des Geschosses über dem Boden (Oberkante des Bodens, m).
static func level_m(defs: Defs) -> float:
	return defs.base.upper.floor_m


## Deckenhöhe des Obergeschosses (m, über seinem Boden).
static func height_m(defs: Defs) -> float:
	return float(defs.base.room(defs.base.upper.room).height_cm) * 0.01


## Treppenlauf im Grundriss (Loch in Flur-Decke und Boden oben).
static func stair_rect(defs: Defs) -> Rect2:
	return defs.base.upper.stair_rect()


## Balkonplatte (Weltrechteck): Pausenfläche plus Rand, in x vor der Ostwand.
static func platform(defs: Defs) -> Rect2:
	var b: DefsUpper.BalconyDef = defs.base.upper.balcony
	return b.rect.grow(b.margin_m)


## Mitte der Glastür zum Balkon (z); die Tür liegt in der Ostwand des Geschosses.
static func door_z(defs: Defs) -> float:
	return defs.base.upper.balcony.rect.get_center().y


## Steht [param at] (Weltmeter) auf der Balkonfläche?
static func on_balcony(defs: Defs, at: Vector2) -> bool:
	if defs.base.upper == null or not at.is_finite():
		return false
	return defs.base.upper.balcony.rect.grow(defs.base.upper.balcony.margin_m).has_point(at)


## Punkt kurz vor dem Fuß der Treppe (x Mitte, z) in Weltmetern.
static func stair_foot(defs: Defs) -> Vector2:
	var s: DefsUpper.StairsDef = defs.base.upper.stairs
	return Vector2((s.x0 + s.x1) * 0.5, s.z_foot + 0.6)


## Mitte der obersten Stufe in Weltmetern.
static func stair_head(defs: Defs) -> Vector2:
	var s: DefsUpper.StairsDef = defs.base.upper.stairs
	return Vector2((s.x0 + s.x1) * 0.5, s.z_foot - (float(s.steps) - 0.5) * s.tread_m)


## Oberkante der Treppe (m) bei der Tiefe [param z]: durch die Mitte der Stufen.
static func stair_height(defs: Defs, z: float) -> float:
	var u: DefsUpper.UpperDef = defs.base.upper
	return ((u.stairs.z_foot - z) / u.stairs.tread_m + 0.5) * u.rise_m()


# --- Kollision --------------------------------------------------------------------------------


## Begehbare Flächen des Obergeschosses: Treppenrampe, Boden mit Treppenloch, Balkonplatte.
## [param open] false (noch gesperrt): keine.
static func floors(defs: Defs, open: bool) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	if not enabled(defs) or not open:
		return out
	var u: DefsUpper.UpperDef = defs.base.upper
	var sh: Rect2 = shell(defs)
	var hole: Rect2 = stair_rect(defs)
	var tread: float = u.stairs.tread_m
	# Rampe von der Mitte der ersten bis zur Mitte der letzten Stufe.
	var z_top: float = hole.position.y + tread * 0.5
	var z_foot: float = hole.end.y - tread * 0.5
	var zc: float = (z_top + z_foot) * 0.5
	WallBoxes.add_ramp(
		out,
		hole.get_center().x,
		zc,
		hole.size.x * 0.5,
		(z_foot - z_top) * 0.5,
		0.0,
		stair_height(defs, zc),
		0.0,
		-u.rise_m() / tread,
		0.0
	)
	# Boden: Flächen um das Treppenloch.
	for r: Rect2 in [
		Rect2(sh.position, Vector2(hole.position.x - sh.position.x, sh.size.y)),
		Rect2(Vector2(hole.end.x, sh.position.y), Vector2(sh.end.x - hole.end.x, sh.size.y)),
		Rect2(
			Vector2(hole.position.x, sh.position.y),
			Vector2(hole.size.x, hole.position.y - sh.position.y)
		),
		Rect2(Vector2(hole.position.x, hole.end.y), Vector2(hole.size.x, sh.end.y - hole.end.y)),
	]:
		_floor(out, r, u.floor_m, u.slab_m)
	_floor(out, platform(defs), u.floor_m, BALCONY_SLAB_M)
	return out


## Wände des Obergeschosses mit Höhenangabe: Außenwand mit Balkontür, Trennwand mit Durchgang,
## Balkongeländer, Fahrstuhlschacht und die Treppengeländer; gesperrt nur Treppe samt Fußsperre.
static func walls(defs: Defs, open: bool) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	if not enabled(defs):
		return out
	var u: DefsUpper.UpperDef = defs.base.upper
	var hole: Rect2 = stair_rect(defs)
	var top: float = u.floor_m + RAIL_H
	var t: float = 0.04
	if not open:
		# Absperrung: Geländer über die ganze Länge und eine Wand quer am Fuß.
		for x: float in [hole.position.x, hole.end.x]:
			_box(out, Rect2(x - t, hole.position.y, t * 2.0, hole.size.y + 0.1), 0.0, 2.0)
		_box(out, Rect2(hole.position.x, hole.end.y, hole.size.x, 0.1), 0.0, 2.0)
		return out
	var y0: float = u.floor_m
	var y1: float = u.floor_m + height_m(defs)
	var sh: Rect2 = shell(defs)
	var h: float = WALL_HALF
	var dz: float = door_z(defs)
	_box(out, Rect2(sh.position.x - h, sh.position.y - h, h * 2.0, sh.size.y + h * 2.0), y0, y1)
	_box(out, Rect2(sh.position.x - h, sh.position.y - h, sh.size.x + h * 2.0, h * 2.0), y0, y1)
	_box(out, Rect2(sh.position.x - h, sh.end.y - h, sh.size.x + h * 2.0, h * 2.0), y0, y1)
	_box(
		out,
		Rect2(sh.end.x - h, sh.position.y - h, h * 2.0, dz - DOOR_HALF_M - sh.position.y + h),
		y0,
		y1
	)
	_box(
		out, Rect2(sh.end.x - h, dz + DOOR_HALF_M, h * 2.0, sh.end.y - dz - DOOR_HALF_M + h), y0, y1
	)
	_box(out, Rect2(sh.position.x, PARTITION_Z - 0.1, OPENING_X0 - sh.position.x, 0.2), y0, y1)
	_box(out, Rect2(OPENING_X1, PARTITION_Z - 0.1, sh.end.x - OPENING_X1, 0.2), y0, y1)
	_balcony_rail(out, defs, y0, y0 + RAIL_H)
	_box(out, u.lift.shaft, y0, y1)
	# Treppengeländer: seitlich, mit offenem Kopf und offenem Einstieg am Fuß.
	var z0: float = hole.position.y + RAIL_TOP_GAP_M
	var z1: float = hole.end.y - RAIL_FOOT_GAP_M
	for x: float in [hole.position.x, hole.end.x]:
		_box(out, Rect2(x - t, z0, t * 2.0, z1 - z0), 0.0, top)
	return out


static func _balcony_rail(out: PackedFloat32Array, defs: Defs, y0: float, y1: float) -> void:
	var p: Rect2 = platform(defs)
	var t: float = 0.05
	_box(out, Rect2(p.end.x - t, p.position.y, t * 2.0, p.size.y), y0, y1)
	_box(out, Rect2(p.position.x, p.position.y - t, p.size.x, t * 2.0), y0, y1)
	_box(out, Rect2(p.position.x, p.end.y - t, p.size.x, t * 2.0), y0, y1)


static func _floor(out: PackedFloat32Array, r: Rect2, top: float, slab: float) -> void:
	if r.size.x <= 0.001 or r.size.y <= 0.001:
		return
	var c: Vector2 = r.get_center()
	WallBoxes.add_floor(out, c.x, c.y, r.size.x * 0.5, r.size.y * 0.5, 0.0, top, 0.0, slab)


static func _box(out: PackedFloat32Array, r: Rect2, y0: float, y1: float) -> void:
	if r.size.x <= 0.001 or r.size.y <= 0.001:
		return
	var c: Vector2 = r.get_center()
	WallBoxes.add(out, c.x, c.y, r.size.x * 0.5, r.size.y * 0.5, 0.0, y0, y1)
