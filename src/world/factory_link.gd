class_name FactoryLink
extends RefCounted
## Anschluss des Werks der Fabrik F3 an die Partie (M5.9, Paket E → Spiel): hält die
## [FactoryWorld] und gleicht sie mit `state.works` ab. Ausgelagert aus [GameWorld] (Dateigrenze).
## - [method sync]: neues Werk (Laden, erstes Teil) → [method FactoryWorld.bind]; die Ansichten
##   zeichnen bei Änderungen der Karte (`map.rev`) selbst neu; bei `works.revision` und jedem
##   Aufruf werden die Lieferwagen samt Weltgraph der Wege nachgeführt.
## - [method shift_origin]: Rebase des Render-Ursprungs.
## Läuft die alte Fabrik F2 (`factory3.active = false`), bleibt alles aus; dann zeichnet
## [FactoryView].

## Teile, die man nicht durchläuft (Maschinen, Lager, Stationen ...); Bänder, Verteiler und
## Fundamente sind begehbar.
const SOLID_KINDS: PackedStringArray = [
	DefsFactory3.KIND_MACHINE,
	DefsFactory3.KIND_PLANT,
	DefsFactory3.KIND_INTAKE,
	DefsFactory3.KIND_STORAGE,
	DefsFactory3.KIND_STATION,
	DefsFactory3.KIND_TANK,
	DefsFactory3.KIND_NODE,
]
## Spielraum der Kollisionsboxen gegenüber der Grundfläche (m je Seite).
const WALL_INSET: float = 0.05
## Halbe Dicke einer Bodenstütze (wie SUPPORT_INSET in der Darstellung).
const POST_HALF: float = 0.5
## Gras-freie Rechtecke im Boden-Shader (nächste zuerst) und Bewegung (m), ab der neu gewählt wird.
const GRASS_RECTS: int = 12
const GRASS_MOVE_M: float = 10.0
## Der Hafen-Knoten wird nur alle so viele Bilder geprüft.
const HARBOR_CHECK_FRAMES: int = 30

var view: FactoryWorld = FactoryWorld.new()
## Wird mit dem Gebiet (Weltmeter: Mitte x, z, Radius) gerufen, wenn sich geräumte Flächen ändern.
var on_cleared: Callable = Callable()
## Bekommt die gras-freien Rechtecke ([method grass_rects]).
var on_grass: Callable = Callable()

var _terrain: Terrain = null
var _frames: int = 0
var _works: FactoryWorks = null
var _revision: int = -1
var _plat: PackedFloat32Array = PackedFloat32Array()
var _plat_rev: int = -1
var _plat_works: FactoryWorks = null
var _plat_serial: int = 0
var _plat_local: PackedFloat32Array = PackedFloat32Array()
var _plat_local_key: Vector3 = Vector3(-1.0, 0.0, 0.0)
var _van_count: int = -1
var _walls: PackedFloat32Array = PackedFloat32Array()
var _walls_rev: int = -1
var _flo: FactoryFloors.Result = null
var _flo_key: String = ""
var _flo_local: PackedFloat32Array = PackedFloat32Array()
var _flo_local_key: String = ""
var _clear_rev: String = ""
var _grass_all: Array[Vector4] = []
var _grass_key: Vector2 = Vector2(INF, INF)


## Hängt die Ansicht an [param parent]; [param terrain] liefert die Geländehöhe.
func setup(parent: Node3D, origin: WorldOrigin, terrain: Terrain) -> void:
	_terrain = terrain
	view.name = "WorksView"
	view.set_origin(origin)
	_terrain = terrain
	view.ground = Callable(self, "ground_at")
	view.visible = false
	view.set_process(false)
	parent.add_child(view)


## Gleicht mit der Partie ab (je Bild; ohne Änderung fast kostenlos).
func sync(session: GameSession, eye: Vector2 = Vector2(INF, INF)) -> void:
	if session == null or session.state == null or not FactoryPricing.f3(session.defs):
		_off()
		return
	var w: FactoryWorks = session.state.works
	if w == null or w.is_empty():
		_off()
		return
	if w != _works:
		_works = w
		_revision = -1
		_van_count = -1
		view.bind(w.map, w.sim)
		view.pad_view.bind(w.pads, Callable(_terrain, "height"))
		view.logistics.setup(
			_terrain, session.defs.factory3.logistics, session.state.world_seed, w.fd.tick_hz
		)
	view.visible = true
	view.set_process(true)
	var ck: String = "%d|%d" % [w.map.rev, w.clearing.rev]
	if ck != _clear_rev:
		_clear_rev = ck
		_update_clearing(w)
	if on_grass.is_valid() and eye.x != INF:
		var gr: Variant = grass_rects(eye)
		if gr != null:
			on_grass.call(gr)
	if w.revision != _revision or w.vans.size() != _van_count:
		_revision = w.revision
		_van_count = w.vans.size()
		sync_routes(view, session.defs, w, session.state.world_seed)
	_frames += 1
	if _frames % HARBOR_CHECK_FRAMES == 1:
		view.logistics.set_harbor(
			FactoryLand.market_unlocked(session.defs, session.state, "harbor")
		)
	view.logistics.set_ship(w.ship)


## Verbindet den Wald (Stümpfe) und das Gras mit den geräumten Flächen des Werks.
func connect_forest(renderer: ForestRenderer) -> void:
	on_cleared = func(x: float, z: float, r: float) -> void: renderer.streamer.refresh_area(x, z, r)
	on_grass = func(rects: Array[Vector4]) -> void:
		if renderer.grass() != null:
			renderer.grass().set_clear_rects(rects)


## Geländehöhe (x, z) → m: Gelände oder planierte Fläche des Werks.
func ground_at(wx: float, wz: float) -> float:
	var pads: FactoryPads = _works.pads if _works != null else null
	return FactoryFloors.ground_at(pads, Callable(_terrain, "height"), wx, wz)


## Begehbare Flächen (Fundamente, Rampen, Treppen, planierte Flächen) in lokalen
## Render-Koordinaten ([WallBoxes.FLOOR_STRIDE]); nur neu gerechnet bei Änderungen.
func floors(origin: WorldOrigin) -> PackedFloat32Array:
	var w: FactoryWorks = works()
	if w == null or _terrain == null:
		return PackedFloat32Array()
	var res: FactoryFloors.Result = _result(w)
	var key: String = _flo_key
	var d: Vector3 = origin.to_local(0.0, 0.0, 0.0)
	var lkey: String = "%s|%.3f|%.3f" % [key, d.x, d.z]
	if lkey != _flo_local_key:
		_flo_local_key = lkey
		_flo_local = WallBoxes.shifted(res.floors, WallBoxes.FLOOR_STRIDE, d.x, d.z)
	return _flo_local


func _result(w: FactoryWorks) -> FactoryFloors.Result:
	var key: String = "%d|%d" % [w.map.rev, w.pads.rev]
	if key != _flo_key or _flo == null:
		_flo_key = key
		_flo = FactoryFloors.build(w.fd, w.map, w.pads, Callable(_terrain, "height"))
		_flo_local_key = ""
	return _flo


## Das Werk der Partie (null ohne Werk oder bei der alten Fabrik F2).
func works() -> FactoryWorks:
	return _works if view.visible else null


## Kollisionsboxen ([WallBoxes], Weltmeter x/z) der festen Teile aus Grundfläche und Höhe
## ([method BuildPick.part_box]); leer ohne Werk. Wird nur bei einer geänderten Karte neu gebaut.
func walls() -> PackedFloat32Array:
	var w: FactoryWorks = works()
	if w == null:
		return PackedFloat32Array()
	if w.map.rev == _walls_rev and not _walls.is_empty():
		return _walls
	_walls_rev = w.map.rev
	_walls = solid_walls(w)
	_walls.append_array(_result(w).walls)
	return _walls


## Kollisionsboxen der festen Teile von [param w] (Weltmeter x/z, ohne Höhenangabe).
static func solid_walls(w: FactoryWorks) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	for id: int in w.map.ids():
		var p: FactoryMap.Part = w.map.part(id)
		var def: DefsFactory3.PartDef = w.fd.part(p.type)
		if def == null or not SOLID_KINDS.has(def.kind):
			continue
		var r: Rect2 = FactoryWorks.rect_world(p.cx, p.cz, FactoryMap.rotated_size(def, p.rot))
		var c: Vector2 = r.get_center()
		var hx: float = r.size.x * 0.5 - WALL_INSET
		var hz: float = r.size.y * 0.5 - WALL_INSET
		WallBoxes.add(out, c.x, c.y, hx, hz, 0.0)
	return out


## Grundrisse der Plattformen (Fundamente der Ebene 1) sowie der Rampen und Treppen am Boden,
## nur für Bodenfahrzeuge und Crews (Playtest B2: das Auto steckte in der Bodenplatte). Zu Fuß
## sind sie begehbar ([method floors]), deshalb nicht in [method walls]. Weltmeter x/z.
func platform_walls() -> PackedFloat32Array:
	var w: FactoryWorks = works()
	if w == null:
		return PackedFloat32Array()
	# Auch ohne Plattform gilt der Cache (Befund R1-20): je Werk und Revision einmal bauen.
	if w == _plat_works and w.map.rev == _plat_rev:
		return _plat
	_plat_works = w
	_plat_rev = w.map.rev
	_plat = platform_boxes(w)
	_plat_serial += 1
	return _plat


## [method platform_walls] in lokalen Koordinaten von [param origin]; nur neu umgerechnet, wenn
## sich die Liste oder der Render-Ursprung ändert (Befund R1-20).
func platform_local(origin: WorldOrigin) -> PackedFloat32Array:
	var world: PackedFloat32Array = platform_walls()
	var key: Vector3 = Vector3(float(_plat_serial), origin.x, origin.z)
	if key != _plat_local_key:
		_plat_local_key = key
		_plat_local = world.duplicate()
		to_local_boxes(origin, _plat_local)
	return _plat_local


## Weltmeter-Boxen in [param boxes] an Ort und Stelle in lokale Koordinaten umrechnen.
static func to_local_boxes(origin: WorldOrigin, boxes: PackedFloat32Array) -> void:
	for i: int in WallBoxes.count(boxes):
		var o: int = i * WallBoxes.STRIDE
		var c: Vector3 = origin.to_local(boxes[o], 0.0, boxes[o + 1])
		boxes[o] = c.x
		boxes[o + 1] = c.z


## Grundrisse der Bodenplatten und -rampen als Quader; benachbarte Fundamente der Ebene 1 sind zu
## wenigen Rechtecken verschmolzen (Zeilenläufe, dann gleiche Läufe untereinander), damit die
## Kollisionsliste klein bleibt (Befund R1-20).
static func platform_boxes(w: FactoryWorks) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	var cells: Dictionary[Vector2i, bool] = {}
	for id: int in w.map.ids():
		var p: FactoryMap.Part = w.map.part(id)
		var def: DefsFactory3.PartDef = w.fd.part(p.type)
		if def == null:
			continue
		var size: Vector2i = FactoryMap.rotated_size(def, p.rot)
		if def.kind == DefsFactory3.KIND_FOUNDATION and p.lvl <= 1:
			for dz: int in size.y:
				for dx: int in size.x:
					cells[Vector2i(p.cx + dx, p.cz + dz)] = true
		elif (
			def.kind == DefsFactory3.KIND_PIECE
			and def.piece != DefsFactory3.PIECE_RAILING
			and p.lvl <= 1
		):
			_add_box(out, FactoryWorks.rect_world(p.cx, p.cz, size))
	for r: Rect2i in _merge_cells(cells):
		_add_box(out, FactoryWorks.rect_world(r.position.x, r.position.y, r.size))
	_add_post_boxes(w, out)
	return out


## Dünne Quader an den Bodenstützen hängender Plattformen und Rampen (ab Ebene 2), an denselben
## Stellen wie in [FactoryPartsView] (Eckpunkt des 4-m-Gitters, um [constant POST_HALF] nach innen
## gerückt), damit Fahrzeuge und Crews nicht durch die Pfeiler fahren (Befund R3-09).
static func _add_post_boxes(w: FactoryWorks, out: PackedFloat32Array) -> void:
	var posts: Dictionary[Vector2i, Vector2] = {}
	for id: int in w.map.ids():
		var p: FactoryMap.Part = w.map.part(id)
		var def: DefsFactory3.PartDef = w.fd.part(p.type)
		if def == null or p.lvl < 2:
			continue
		var hanging: bool = false
		if def.kind == DefsFactory3.KIND_FOUNDATION:
			hanging = w.map.floor_at(p.cx, p.cz, p.lvl - 1) == null
		elif FactoryStack.is_ramp(def):
			hanging = p.mk > 1 or w.map.floor_at(p.cx, p.cz, p.lvl) == null
		if not hanging:
			continue
		var c: Vector2i = FactoryMap.center_m(def, p)
		for sx: int in [-2, 2]:
			for sz: int in [-2, 2]:
				var k: Vector2i = Vector2i(c.x + sx, c.y + sz)
				posts[k] = posts.get(k, Vector2.ZERO) + Vector2(-signf(sx), -signf(sz))
	var keys: Array = posts.keys()
	keys.sort()
	for k: Vector2i in keys:
		var dir: Vector2 = posts[k]
		var wx: float = float(k.x) + signf(dir.x) * POST_HALF
		var wz: float = -(float(k.y) + signf(dir.y) * POST_HALF)
		WallBoxes.add(out, wx, wz, POST_HALF, POST_HALF, 0.0)


static func _add_box(out: PackedFloat32Array, r: Rect2) -> void:
	var c: Vector2 = r.get_center()
	WallBoxes.add(out, c.x, c.y, r.size.x * 0.5 - WALL_INSET, r.size.y * 0.5 - WALL_INSET, 0.0)


## Felder zu Rechtecken: je Zeile Läufe in x, gleiche Läufe in aufeinanderfolgenden Zeilen
## werden zu einem Rechteck.
static func _merge_cells(cells: Dictionary[Vector2i, bool]) -> Array[Rect2i]:
	var keys: Array[Vector2i] = cells.keys()
	keys.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	var out: Array[Rect2i] = []
	# Läufe (x0, x1) der Vorzeile und ihre bisherigen Rechtecke.
	var open: Dictionary[Vector2i, Rect2i] = {}
	var prev_z: int = 0
	var i: int = 0
	while i < keys.size():
		var z: int = keys[i].y
		var fresh: Dictionary[Vector2i, Rect2i] = {}
		while i < keys.size() and keys[i].y == z:
			var x0: int = keys[i].x
			var x1: int = x0
			while i + 1 < keys.size() and keys[i + 1].y == z and keys[i + 1].x == x1 + 1:
				i += 1
				x1 += 1
			var run: Vector2i = Vector2i(x0, x1)
			if z == prev_z + 1 and open.has(run):
				var r: Rect2i = open[run]
				r.size.y += 1
				fresh[run] = r
				open.erase(run)
			else:
				fresh[run] = Rect2i(x0, z, x1 - x0 + 1, 1)
			i += 1
		for r_old: Rect2i in open.values():
			out.append(r_old)
		open = fresh
		prev_z = z
	for r_last: Rect2i in open.values():
		out.append(r_last)
	return out


## Teil auf dem Blickstrahl ([param org] Welt-Meter, [param dir] normiert) bis [param max_t] m:
## {id, t}, id −1 ohne Treffer. Dieselben Quader wie der Bau-Modus ([BuildPick]).
func pick(org: Vector3, dir: Vector3, max_t: float) -> Dictionary:
	var w: FactoryWorks = works()
	if w == null:
		return {"id": -1, "t": INF}
	return BuildPick.ray_part(w.fd, w.map, view.ground, org, dir, true, max_t)


func shift_origin(delta: Vector3) -> void:
	view.shift_origin(delta)


## Ein Werk steht (Ansicht sichtbar).
func active() -> bool:
	return view.visible


## Geräumte und belegte Felder für Stümpfe und Gras ([FactoryClearing]): neues Abbild; die
## Stümpfe der neu hinzugekommenen Felder verschwinden in den geladenen Waldstücken.
func _update_clearing(w: FactoryWorks) -> void:
	var next: Dictionary = w.clearing.make_snapshot(w.map)
	var old: Dictionary = FactoryClearing.snapshot
	var lo: Vector2 = Vector2(INF, INF)
	var hi: Vector2 = Vector2(-INF, -INF)
	var added: int = 0
	for k: Variant in next:
		if not old.has(k):
			var kc: Vector2i = k
			var c: Vector2 = FactoryWorks.cell_world(kc.x, kc.y)
			lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.y))
			hi = Vector2(maxf(hi.x, c.x), maxf(hi.y, c.y))
			added += 1
	FactoryClearing.snapshot = next
	_grass_all = _grass_rects(w)
	_grass_key = Vector2(INF, INF)
	if added > 0 and on_cleared.is_valid():
		var mid: Vector2 = (lo + hi) * 0.5
		on_cleared.call(mid.x, mid.y, maxf(hi.x - lo.x, hi.y - lo.y) * 0.5 + DefsFactory3.CELL_M)


## Rechtecke (Mitte x, z, halbe Kanten) ohne Gras: geräumte Flächen, planierte Flächen und alles
## Feste auf dem Boden (Maschinen, Fundamente; Bänder tragen ihr Gras selbst).
func _grass_rects(w: FactoryWorks) -> Array[Vector4]:
	var out: Array[Vector4] = []
	for r: PackedInt32Array in w.clearing.rows:
		var rect: Rect2 = FactoryWorks.rect_world(
			r[0], r[1], Vector2i(r[2] - r[0] + 1, r[3] - r[1] + 1)
		)
		out.append(_rect4(rect))
	for r: PackedInt32Array in w.pads.rows:
		out.append(_rect4(FactoryPadMesh.rect_of(r)))
	for p: FactoryMap.Part in w.map.parts_sorted():
		var def: DefsFactory3.PartDef = w.fd.part(p.type)
		if def == null or def.is_belt() or p.lvl > 1 or def.piece == DefsFactory3.PIECE_RAILING:
			continue
		out.append(_rect4(FactoryWorks.rect_world(p.cx, p.cz, FactoryMap.rotated_size(def, p.rot))))
	return out


static func _rect4(r: Rect2) -> Vector4:
	var c: Vector2 = r.get_center()
	return Vector4(c.x, c.y, r.size.x * 0.5, r.size.y * 0.5)


## Die [constant GRASS_RECTS] nächsten gras-freien Rechtecke zum Auge ([param eye] Weltmeter x, z);
## null, wenn sich seit dem letzten Aufruf nichts Wesentliches geändert hat.
func grass_rects(eye: Vector2) -> Variant:
	if _grass_all.is_empty() and _grass_key.x == INF:
		_grass_key = Vector2(-INF, 0.0)
		return [] as Array[Vector4]
	if _grass_key.x != INF and eye.distance_to(_grass_key) < GRASS_MOVE_M:
		return null
	_grass_key = eye
	var list: Array[Vector4] = _grass_all.duplicate()
	list.sort_custom(
		func(a: Vector4, b: Vector4) -> bool:
			return (
				Vector2(a.x, a.y).distance_squared_to(eye)
				< Vector2(b.x, b.y).distance_squared_to(eye)
			)
	)
	return list.slice(0, GRASS_RECTS)


func _off() -> void:
	if not FactoryClearing.snapshot.is_empty():
		FactoryClearing.snapshot = {}
		_clear_rev = ""
	if view.visible:
		view.visible = false
		view.set_process(false)
	_works = null


## Gleicht Lieferwagen, Pisten und Hafen der Ansicht [param fw] mit den Routen des Werks ab.
static func sync_routes(fw: FactoryWorld, defs: Defs, w: FactoryWorks, seed_value: int) -> void:
	var graphs: Dictionary = {}
	var roads: Array = []
	var ids: Array = w.route_path.keys()
	ids.sort()
	for id: int in ids:
		var part: FactoryMap.Part = w.map.part(id)
		if part == null or not w.route_market.has(id):
			continue
		var g: FactoryLogistics.RoadGraph = FactoryLand.route_graph(
			defs, FactoryLand.park_point(w.fd, part), w.route_market[id], seed_value
		)
		if g == null:
			continue
		graphs[id] = g
		roads.append(
			PackedVector2Array([g.position(0), g.position(1), g.position(2), g.position(3)])
		)
	fw.vehicles.set_vehicles(w.vans, null, graphs)
	fw.logistics.set_routes(roads)
	# Ohne Fahrzeuge keine Platzhalter-Wagen (nur Demos und Screenshots zeigen sie).
	fw.vehicles.demo = false
