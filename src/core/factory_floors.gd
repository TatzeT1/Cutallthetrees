class_name FactoryFloors
extends RefCounted
## Begehbare Flächen und Geländer des Werks für den Spieler zu Fuß (M5.11 Teil 3; reine Rechnung
## im Weltrahmen, Meter): Fundamente (Platte, Ebene 1 massiv bis zum Boden), Rampen, Treppen und
## Etagentreppen als geneigte Flächen ([WallBoxes.add_ramp]), Geländer als niedrige Wände mit
## Höhenangabe, planierte Flächen samt Böschung. Stützen und Wände der Etagen sind reine
## Darstellung ohne Körper (User-Vorgabe 2026-12-02): Es gibt keine Statik und keine Kollision je
## Stütze. Die Maße gehören zu den Modellen `assets/models/build/*` und [FactoryStairs].

## Höhe des Geländers (m) und halbe Dicke seiner Wand.
const RAIL_H: float = 1.1
const RAIL_HALF: float = 0.07
## Dicke der Trittflächen (m): Platte, keine massive Wand.
const SLAB: float = 0.2
## Böschung eines planierten Rechtecks: Breite (m) und größtes Gefälle (m).
const SKIRT_W: float = 3.0
const SKIRT_DROP: float = 2.5
## Fundamente der Ebene 1 reichen so tief (m) unter die Oberkante (massiv, Schürze).
const SOLID_DEPTH: float = 3.0


## Ergebnis: Flächen ([constant WallBoxes.FLOOR_STRIDE]) und Wände ([constant WallBoxes.STRIDE]).
class Result:
	extends RefCounted
	var floors: PackedFloat32Array = PackedFloat32Array()
	var walls: PackedFloat32Array = PackedFloat32Array()


## Geländehöhe (m) am Weltpunkt: Gelände oder planierte Fläche ([param terrain] (x, z) → m).
static func ground_at(pads: FactoryPads, terrain: Callable, wx: float, wz: float) -> float:
	if pads != null and pads.count() > 0:
		var c: Vector2i = FactoryWorks.cell_at(wx, wz)
		var h: int = pads.height_cm(c.x, c.y)
		if h != FactoryPads.NONE:
			return float(h) * 0.01
	if not terrain.is_valid():
		return 0.0
	var v: float = terrain.call(wx, wz)
	return v


## Mitte des Fundament-Blocks (4 m), auf dem ein Teil mit kleinster Zelle (cx, cz) steht, im
## Kartenrahmen (m): gerade Koordinaten nach unten gerundet.
static func block_center_m(cx: int, cz: int) -> Vector2i:
	return Vector2i(
		2 * (cx - posmod(cx, 2)) + DefsFactory3.CELL_M as int,
		2 * (cz - posmod(cz, 2)) + DefsFactory3.CELL_M as int
	)


## Höhe (m) der Standfläche des Teils [param p] (Fuß des Modells): Gelände unter der Mitte des
## Fundament-Blocks bzw. des Teils plus Höhe der Ebene.
static func foot_of(
	fd: DefsFactory3.Factory3Def, p: FactoryMap.Part, pads: FactoryPads, terrain: Callable
) -> float:
	var def: DefsFactory3.PartDef = fd.part(p.type)
	var c: Vector2i = FactoryMap.center_m(def, p)
	if p.lvl >= 1 and def.kind == DefsFactory3.KIND_PIECE:
		c = block_center_m(p.cx, p.cz)
	var w: Vector2 = FactoryWorks.to_world(Vector2(c))
	return (
		ground_at(pads, terrain, w.x, w.y)
		+ float(fd.level_height_cm(p.lvl) + FactoryStack.step_cm(fd, p)) * 0.01
	)


## Weltpunkt: [param origin] plus [param local] (lx, lz) gedreht um [param yaw] (wie rotation.y).
static func to_world_xz(origin: Vector2, yaw: float, lx: float, lz: float) -> Vector2:
	var c: float = cos(yaw)
	var s: float = sin(yaw)
	return Vector2(origin.x + lx * c + lz * s, origin.y - lx * s + lz * c)


## Alle Flächen und Wände des Werks.
static func build(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, pads: FactoryPads, terrain: Callable
) -> Result:
	var out: Result = Result.new()
	for p: FactoryMap.Part in map.parts_sorted():
		var def: DefsFactory3.PartDef = fd.part(p.type)
		if def == null:
			continue
		if def.kind == DefsFactory3.KIND_FOUNDATION:
			_foundation(fd, p, def, pads, terrain, out)
		elif def.kind == DefsFactory3.KIND_PIECE:
			_piece(fd, p, def, pads, terrain, out)
	if pads != null:
		for r: PackedInt32Array in pads.rows:
			_pad(r, terrain, out)
	return out


static func _foundation(
	fd: DefsFactory3.Factory3Def,
	p: FactoryMap.Part,
	def: DefsFactory3.PartDef,
	pads: FactoryPads,
	terrain: Callable,
	out: Result
) -> void:
	var c: Vector2i = FactoryMap.center_m(def, p)
	var w: Vector2 = FactoryWorks.to_world(Vector2(c))
	var top: float = foot_of(fd, p, pads, terrain)
	var half: float = float(def.size.x)
	var slab: float = 0.0 if p.lvl == 1 else 1.0
	WallBoxes.add_floor(out.floors, w.x, w.y, half, half, 0.0, top, top - SOLID_DEPTH, slab)


static func _piece(
	fd: DefsFactory3.Factory3Def,
	p: FactoryMap.Part,
	def: DefsFactory3.PartDef,
	pads: FactoryPads,
	terrain: Callable,
	out: Result
) -> void:
	var c: Vector2i = FactoryMap.center_m(def, p)
	var cw: Vector2 = FactoryWorks.to_world(Vector2(c))
	var yaw: float = FactoryGeo.yaw_of(p.type, p.rot)
	var foot: float = foot_of(fd, p, pads, terrain)
	match def.piece:
		DefsFactory3.PIECE_RAMP:
			# Niedrige Kante hinten, hohe vorn (lokal −z): 1 m auf 4 m.
			WallBoxes.add_ramp(
				out.floors, cw.x, cw.y, 2.0, 2.0, yaw, foot + 0.5, 0.0, -0.25, foot - 1.0, SLAB
			)
		DefsFactory3.PIECE_STAIRS:
			# Lauf in der vorderen Hälfte: 1 m auf 2 m.
			var m: Vector2 = to_world_xz(cw, yaw, 0.0, -1.0)
			WallBoxes.add_ramp(
				out.floors, m.x, m.y, 2.0, 1.0, yaw, foot + 0.5, 0.0, -0.5, foot - 1.0, SLAB
			)
		DefsFactory3.PIECE_STAIRS_TALL:
			_stairs_tall(out, cw, yaw, foot)
		DefsFactory3.PIECE_RAILING:
			var e: Vector2 = cw
			var n: Vector2i = FactoryMap.rotate(Vector2i(0, 1), p.rot)
			e = FactoryWorks.to_world(Vector2(c) + Vector2(n))
			WallBoxes.add(out.walls, e.x, e.y, 2.0, RAIL_HALF, yaw, foot, foot + RAIL_H)


## Etagentreppe: zwei Läufe (links hinauf nach hinten, rechts zurück nach vorn) und ein Podest.
static func _stairs_tall(out: Result, cw: Vector2, yaw: float, foot: float) -> void:
	var rise: float = FactoryStairs.FLIGHT_RISE
	var g: float = FactoryStairs.slope()
	var mid_z: float = (FactoryStairs.RUN_END + FactoryStairs.RUN_START) * 0.5
	var half_z: float = (FactoryStairs.RUN_END - FactoryStairs.RUN_START) * 0.5
	var a: Vector2 = to_world_xz(cw, yaw, -1.0, mid_z)
	WallBoxes.add_ramp(
		out.floors, a.x, a.y, 1.0, half_z, yaw, foot + rise * 0.5, 0.0, g, foot - 1.0, SLAB
	)
	var b: Vector2 = to_world_xz(cw, yaw, 1.0, mid_z)
	WallBoxes.add_ramp(
		out.floors, b.x, b.y, 1.0, half_z, yaw, foot + rise * 1.5, 0.0, -g, foot - 1.0, SLAB
	)
	var land_z: float = (FactoryStairs.RUN_END + 2.0) * 0.5
	var l: Vector2 = to_world_xz(cw, yaw, 0.0, land_z)
	WallBoxes.add_floor(
		out.floors, l.x, l.y, 2.0, (2.0 - FactoryStairs.RUN_END) * 0.5, yaw, foot + rise, foot, SLAB
	)


## Planierte Fläche: Platte und vier Böschungsstreifen (derselbe Zuschnitt wie [FactoryPadMesh]).
static func _pad(r: PackedInt32Array, terrain: Callable, out: Result) -> void:
	var rect: Rect2 = FactoryPadMesh.rect_of(r)
	var top: float = float(r[4]) * 0.01
	var c: Vector2 = rect.get_center()
	WallBoxes.add_floor(
		out.floors, c.x, c.y, rect.size.x * 0.5, rect.size.y * 0.5, 0.0, top, top - SOLID_DEPTH
	)
	for strip: Dictionary in FactoryPadMesh.skirts(rect, top, terrain):
		var m: Vector2 = strip["center"]
		var half: Vector2 = strip["half"]
		var top_c: float = strip["top_c"]
		var gx: float = strip["gx"]
		var gz: float = strip["gz"]
		WallBoxes.add_ramp(
			out.floors, m.x, m.y, half.x, half.y, 0.0, top_c, gx, gz, top - 6.0, SLAB
		)
