class_name BuildPick
extends RefCounted
## Zielen im Bau-Modus (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.3): Blickstrahl gegen Gelände
## (auf der Höhe der gewählten Ebene) und gegen die Quader der Bauteile, dazu das Einrasten von
## Bändern an freien Ports. Rechnet in Weltmetern (64 bit), ohne Nodes; die Welt reicht Ursprung
## und Richtung des Strahls herein.

## Reichweite des Fadenkreuzes (m), 7.3.
const MAX_REACH: float = 30.0
## Höhe (m) der Bauteil-Körper über ihrer Ebene, je Art; Bänder und Weichen sind flach.
const HEIGHT_BELT: float = 0.9
const HEIGHT_NODE: float = 1.3
const HEIGHT_SMALL: float = 2.4
const HEIGHT_MACHINE: float = 3.2
const HEIGHT_PLANT: float = 4.4


## Feld und Punkt, auf die der Strahl ([param org] Weltmeter, [param dir] normiert) trifft, wenn
## er das Gelände plus [param level_m] (Höhe der Ebene) schneidet. {hit, cx, cz, point}.
static func ray_cell(
	terrain: Terrain, org: Vector3, dir: Vector3, level_m: float, max_dist: float = MAX_REACH
) -> Dictionary:
	var out: Dictionary = {"hit": false, "cx": 0, "cz": 0, "point": Vector3.ZERO}
	if terrain == null or dir.y > 0.98:
		return out
	var t: float = terrain.ray_hit(org.x, org.z, Vector3(0.0, org.y - level_m, 0.0), dir, max_dist)
	if t < 0.0:
		return out
	var px: float = org.x + dir.x * t
	var pz: float = org.z + dir.z * t
	out["hit"] = true
	var cell: Vector2i = FactoryWorks.cell_at(px, pz)
	out["cx"] = cell.x
	out["cz"] = cell.y
	out["point"] = Vector3(px, org.y + dir.y * t, pz)
	return out


## Wie [method ray_cell], aber gegen eine beliebige Bodenfläche [param ground] (x, z) → m (mit
## planierten Flächen): Strahlmarsch mit Halbierung.
static func ray_cell_ground(
	ground: Callable, org: Vector3, dir: Vector3, level_m: float, max_dist: float = MAX_REACH
) -> Dictionary:
	var out: Dictionary = {"hit": false, "cx": 0, "cz": 0, "point": Vector3.ZERO}
	if not ground.is_valid() or dir.y > 0.98:
		return out
	var step: float = 0.25
	var t0: float = 0.0
	var t1: float = -1.0
	var t: float = 0.0
	while t <= max_dist:
		var y: float = org.y + dir.y * t
		var g: float = ground.call(org.x + dir.x * t, org.z + dir.z * t)
		if y <= g + level_m:
			t1 = t
			break
		t0 = t
		t += step
	if t1 < 0.0:
		return out
	for _i: int in 8:
		var m: float = (t0 + t1) * 0.5
		var gm: float = ground.call(org.x + dir.x * m, org.z + dir.z * m)
		if org.y + dir.y * m <= gm + level_m:
			t1 = m
		else:
			t0 = m
	var px: float = org.x + dir.x * t1
	var pz: float = org.z + dir.z * t1
	out["hit"] = true
	var cell: Vector2i = FactoryWorks.cell_at(px, pz)
	out["cx"] = cell.x
	out["cz"] = cell.y
	out["point"] = Vector3(px, org.y + dir.y * t1, pz)
	return out


## Höhe (m) des Körpers eines Bauteils über seiner Ebene.
static func part_height(def: DefsFactory3.PartDef) -> float:
	match def.kind:
		DefsFactory3.KIND_BELT:
			return HEIGHT_BELT
		DefsFactory3.KIND_SPLITTER, DefsFactory3.KIND_OVERFLOW, DefsFactory3.KIND_SORTER:
			return HEIGHT_NODE
		DefsFactory3.KIND_MERGER, DefsFactory3.KIND_NODE:
			return HEIGHT_NODE
		DefsFactory3.KIND_MACHINE:
			return HEIGHT_MACHINE
		DefsFactory3.KIND_PLANT:
			return HEIGHT_PLANT
		DefsFactory3.KIND_FOUNDATION:
			return 1.0
		DefsFactory3.KIND_PIECE:
			return 1.1 if def.piece == DefsFactory3.PIECE_RAILING else 1.0
	return HEIGHT_SMALL


## Quader (Weltmeter, Welt-z = −y der Karte, [method FactoryWorks.rect_world]) des Bauteils
## [param p]: Grundfläche aus den Feldern, Unterkante an der
## Geländehöhe der Mitte plus Höhe der Ebene. [param ground] = Callable (wx, wz) -> Höhe (m).
static func part_box(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part, ground: Callable) -> AABB:
	var def: DefsFactory3.PartDef = fd.part(p.type)
	if def == null:
		return AABB()
	var size: Vector2i = FactoryMap.rotated_size(def, p.rot)
	var r: Rect2 = FactoryWorks.rect_world(p.cx, p.cz, size)
	var x0: float = r.position.x
	var z0: float = r.position.y
	var w: float = r.size.x
	var d: float = r.size.y
	var g: float = 0.0
	if ground.is_valid():
		g = ground.call(x0 + w * 0.5, z0 + d * 0.5)
	var base: float = g + float(fd.level_height_cm(p.lvl) + FactoryStack.step_cm(fd, p)) / 100.0
	var h: float = part_height(def)
	if def.kind == DefsFactory3.KIND_FOUNDATION:
		base = g + float(fd.level_height_cm(p.lvl - 1)) / 100.0
		h = float(fd.level_height_cm(p.lvl) - fd.level_height_cm(p.lvl - 1)) / 100.0
	return AABB(Vector3(x0, base, z0), Vector3(w, h, d))


## Nächstes Bauteil auf dem Strahl (Fundamente zählen nicht, wenn [param skip_foundations]):
## {id, t} oder {id: −1}.
static func ray_part(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	ground: Callable,
	org: Vector3,
	dir: Vector3,
	skip_foundations: bool = true,
	max_dist: float = MAX_REACH
) -> Dictionary:
	var best: Dictionary = {"id": -1, "t": INF}
	for id: int in map.ids():
		var p: FactoryMap.Part = map.part(id)
		var def: DefsFactory3.PartDef = fd.part(p.type)
		if def == null or (skip_foundations and def.kind == DefsFactory3.KIND_FOUNDATION):
			continue
		var box: AABB = part_box(fd, p, ground)
		var cx: float = box.position.x + box.size.x * 0.5
		var cz: float = box.position.z + box.size.z * 0.5
		if Vector2(cx - org.x, cz - org.z).length() > max_dist + box.size.length():
			continue
		var t: float = ray_box(box, org, dir)
		if t >= 0.0 and t <= max_dist and t < (best["t"] as float):
			best = {"id": id, "t": t}
	return best


## Wie [method ray_part], liefert aber in einem Durchlauf das nächste Teil ohne Fundamente und
## die nächste Fundament-Platte: {part: {id, t}, floor: {id, t}} (Fabrik-Umbau 2.1 Punkt 6: trifft
## der Strahl ein Fundament vor dem Gelände, folgt die Ebene seiner Oberkante).
static func ray_parts(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	ground: Callable,
	org: Vector3,
	dir: Vector3,
	max_dist: float = MAX_REACH
) -> Dictionary:
	var part: Dictionary = {"id": -1, "t": INF}
	var floor_hit: Dictionary = {"id": -1, "t": INF}
	for id: int in map.ids():
		var p: FactoryMap.Part = map.part(id)
		var def: DefsFactory3.PartDef = fd.part(p.type)
		if def == null:
			continue
		var box: AABB = part_box(fd, p, ground)
		var cx: float = box.position.x + box.size.x * 0.5
		var cz: float = box.position.z + box.size.z * 0.5
		if Vector2(cx - org.x, cz - org.z).length() > max_dist + box.size.length():
			continue
		var t: float = ray_box(box, org, dir)
		if t < 0.0 or t > max_dist:
			continue
		var slot: Dictionary = floor_hit if def.kind == DefsFactory3.KIND_FOUNDATION else part
		if t < (slot["t"] as float):
			slot["id"] = id
			slot["t"] = t
	return {"part": part, "floor": floor_hit}


## Teile im Umkreis [param radius] (m) um [param eye] (Welt x, z; Welt-z = −y der Karte) für die
## Port-Pfeile des Band-Werkzeugs, nach ID geordnet.
static func parts_near(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, eye: Vector2, radius: float
) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for id: int in map.ids():
		var p: FactoryMap.Part = map.part(id)
		var def: DefsFactory3.PartDef = fd.part(p.type)
		if def == null or def.is_structure():
			continue
		var r: Rect2 = FactoryWorks.rect_world(p.cx, p.cz, FactoryMap.rotated_size(def, p.rot))
		if r.grow(radius).has_point(eye):
			out.append(id)
	return out


## true, wenn das Feld vor dem Port [param port] des Teils [param p] unbelegt ist (der Port ist
## frei für ein Band).
static func port_free(map: FactoryMap, p: FactoryMap.Part, port: FactoryNet.Port) -> bool:
	var out_cell: Vector2i = FactoryBuild.outside_cell(port)
	return map.part_at(out_cell.x, out_cell.y, p.lvl) == null


## Abstand entlang des Strahls bis zum Quader (−1 ohne Treffer; 0, wenn der Ursprung darin liegt).
static func ray_box(box: AABB, org: Vector3, dir: Vector3) -> float:
	var t0: float = 0.0
	var t1: float = INF
	var lo: Vector3 = box.position
	var hi: Vector3 = box.end
	for axis: int in 3:
		var o: float = org[axis]
		var d: float = dir[axis]
		if absf(d) < 1e-9:
			if o < lo[axis] or o > hi[axis]:
				return -1.0
			continue
		var a: float = (lo[axis] - o) / d
		var b: float = (hi[axis] - o) / d
		t0 = maxf(t0, minf(a, b))
		t1 = minf(t1, maxf(a, b))
		if t0 > t1:
			return -1.0
	return t0


# --- Ports -----------------------------------------------------------------------------------


## Einrastpunkt eines Bands an einem freien Port: {ok, cell (Feld vor dem Port), dir (Drehung 0 … 3
## in bzw. aus dem Teil), part_id, input (Port ist ein Eingang), link (Feld vor dem Port ist von
## einem Band belegt: Anschluss an dessen Ende, [BuildBeltLink])}. Mit [param want_output] = true
## ein freier Ausgang (Bandanfang, Richtung vom Teil weg), sonst ein freier Eingang (Bandende,
## Richtung ins Teil). Reihenfolge: (a) liegt das Zielfeld auf einem Teil, dessen nächster freier
## Port; (b) liegt es genau vor einem freien Port, dieser; (c) sonst der beste freie Port, dessen
## Feld höchstens ein Feld entfernt liegt. Frei = das Feld vor dem Port ist unbelegt oder trägt ein
## Band und [param allow_link] gilt (dann [code]link[/code]).
static func port_snap(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	cell: Vector2i,
	lvl: int,
	want_output: bool,
	allow_link: bool = false
) -> Dictionary:
	var out: Dictionary = {
		"ok": false, "cell": cell, "dir": -1, "part_id": -1, "input": false, "link": false
	}
	var here: Vector2 = Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5) * DefsFactory3.CELL_M
	var on: FactoryMap.Part = map.part_at(cell.x, cell.y, lvl)
	var parts: Array[FactoryMap.Part] = []
	if on != null:
		parts.append(on)
	else:
		for dz: int in range(-3, 4):
			for dx: int in range(-3, 4):
				var q: FactoryMap.Part = map.part_at(cell.x + dx, cell.y + dz, lvl)
				if q != null and not parts.has(q) and not fd.part(q.type).is_belt():
					parts.append(q)
	var best: Array = [INF, INF, 0]
	for p: FactoryMap.Part in parts:
		for port: FactoryNet.Port in FactoryNet.ports_of(fd, p):
			if port.is_input == want_output:
				continue
			var out_cell: Vector2i = FactoryBuild.outside_cell(port)
			var occupant: FactoryMap.Part = map.part_at(out_cell.x, out_cell.y, lvl)
			if occupant != null and not (allow_link and fd.part(occupant.type).is_belt()):
				continue
			var rank: float = 0.0
			if on == null:
				var gap: int = maxi(absi(out_cell.x - cell.x), absi(out_cell.y - cell.y))
				if gap > 1:
					continue
				rank = float(gap)
			var d: float = here.distance_to(Vector2(port.pos.x, port.pos.y))
			var key: Array = [rank + (0.5 if occupant != null else 0.0), d, p.id]
			if _snap_less(key, best):
				best = key
				var heading: Vector2i = port.normal if want_output else -port.normal
				out = {
					"ok": true,
					"cell": out_cell,
					"dir": FactoryBuild.rot_of(heading),
					"part_id": p.id,
					"input": port.is_input,
					"link": occupant != null,
				}
	return out


static func _snap_less(a: Array, b: Array) -> bool:
	for i: int in 3:
		if a[i] != b[i]:
			return (a[i] as float) < (b[i] as float)
	return false
