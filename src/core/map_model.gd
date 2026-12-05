class_name MapModel
extends RefCounted
## Inhalt der großen Karte und der Minimap (M6 Teil 4): Was liegt wo? Sammelt aus dem Spielstand
## und den Eingaben der Welt (Spielerlage, Rodungsfront, Feldbüro, Fahrzeuge, Polter-Wege) eine
## flache Liste von Merkmalen, Flächen und Linien in Welt-Metern (x/z). Reine Logik, keine Nodes.
## Die Darstellung ([MapView], [Minimap]) zeichnet daraus; sie kennt den Spielstand nicht.
##
## Personal-Zuweisung (M6 Teil 3): [member Snapshot.staff_zones] trägt die Zonen der Einsätze
## ([StaffRoster], Rechtecke im 2-m-Raster, `staff_assign`/`staff_unassign`).

## Merkmal-Arten (Symbol und Legende in [MapStyle], Übersetzung `MAP_KIND_<ART>`).
const K_BASE: String = "base"
const K_OFFICE: String = "office"
const K_TRADER: String = "trader"
const K_SHOP: String = "shop"
const K_STAND: String = "stand"
const K_VEHICLE: String = "vehicle"
const K_STORAGE: String = "storage"
const K_INTAKE: String = "intake"
const K_STATION: String = "station"
const K_SETTLEMENT: String = "settlement"
const K_AIRSTRIP: String = "airstrip"
const K_JETTY: String = "jetty"
const K_PLAYER: String = "player"
## Flächen: Werksgelände, Plantage, Personal-Gebiet (vorgesehen).
const Z_FACTORY: String = "factory"
const Z_PLANTATION: String = "plantation"
const Z_STAFF: String = "staff"
## Linien: Lkw-Route des Werks, Weg der Abholer (Polter zum Händler).
const L_TRUCK: String = "truck"
const L_CARRIER: String = "carrier"
## Fahrzeuge näher als so viel (m) am Basislager (Stellplätze) bleiben unmarkiert.
const VEHICLE_MIN_M: float = 25.0
## Pufferrand (m) um das Werksgelände.
const FACTORY_PAD_M: float = 8.0
## Wichtige Punkte des Geländes (Manifest) → Art. Seit dem Fabrik-Umbau (Paket C) ohne „village“
## (das Flussdorf steht noch nicht; sein Marker kommt mit dem Bau zurück) und ohne die Piste
## (sie hat ihren festen Ort [constant Fleet.BASE_RUNWAY] und erscheint erst, wenn sie sichtbar
## ist). Die Werkssiedlung markiert [method collect] bei [constant Terrain.PAD_CENTER].
const TERRAIN_POINTS: Dictionary[String, String] = {
	"jetty_base": K_JETTY,
}


## Eingaben aus der Welt (der Core kennt weder Kamera noch Szenen).
class Inputs:
	extends RefCounted
	## Spielerlage (Welt-x/z) und Blickrichtung ([CompassMath]).
	var player: Vector2 = Vector2.ZERO
	var heading: float = 0.0
	## Radius (m) der Rodungsfront und des ganzen Konzessionsgebiets.
	var front_rho: float = 0.0
	var conc_rho: float = 0.0
	## Weltgrenze ([WorldBorder.polyline], Welt-x/z); leer = keine.
	var border: PackedVector2Array = PackedVector2Array()
	## Feldbüro (NAN = keins), Stellplätze der eigenen Fahrzeuge.
	var office: Vector2 = Vector2(NAN, NAN)
	var vehicles: Array[Vector2] = []
	## ID des eigenen Spielers (er steht mit Blickrichtung aus den Eingaben, nicht aus dem Stand).
	var own_player: String = ""
	## Wege der Abholer (Polter → Händler), je Weg eine Punktfolge.
	var carrier_routes: Array[PackedVector2Array] = []


## Ein Punkt-Merkmal.
class Feature:
	extends RefCounted
	var kind: String = ""
	var pos: Vector2 = Vector2.ZERO
	## Beschriftung (Übersetzungs-Key; "" = Legenden-Name der Art).
	var label_key: String = ""
	## Eigener Text (Name eines Mitspielers).
	var text: String = ""
	## Drehung (rad) für Merkmale mit Richtung (Spieler).
	var heading: float = 0.0
	## Eigener Spieler (sonst Mitspieler).
	var is_self: bool = false
	## Teil-ID im Werk (Lager, Annahme, Station), sonst −1: Ziel der Personal-Zuweisung.
	var part_id: int = -1


## Eine Fläche (Rechteck in Welt-Metern).
class Zone:
	extends RefCounted
	var kind: String = ""
	var rect: Rect2 = Rect2()
	## Personal-Zonen: Einsatz-ID, Aufgabe, Köpfe und ob die Zuweisung jetzt wirkt.
	var staff_id: int = 0
	var task: String = ""
	var heads: int = 0
	var active: bool = true


## Eine Linie (Punktfolge in Welt-Metern).
class Line:
	extends RefCounted
	var kind: String = ""
	var pts: PackedVector2Array = PackedVector2Array()


## Alles, was die Karte zeigt.
class Snapshot:
	extends RefCounted
	var features: Array[Feature] = []
	var zones: Array[Zone] = []
	var lines: Array[Line] = []
	## Zonen der Personal-Einsätze (M6 Teil 3).
	var staff_zones: Array[Zone] = []
	var front_rho: float = 0.0
	var conc_rho: float = 0.0
	var border: PackedVector2Array = PackedVector2Array()
	var player: Vector2 = Vector2.ZERO
	var heading: float = 0.0

	func count(kind: String) -> int:
		var n: int = 0
		for f: Feature in features:
			if f.kind == kind:
				n += 1
		return n

	func has_kind(kind: String) -> bool:
		return count(kind) > 0


## Sammelt den Inhalt aus [param session] und [param inp].
static func collect(session: GameSession, inp: Inputs, terrain: TerrainMap = null) -> Snapshot:
	var out: Snapshot = Snapshot.new()
	out.front_rho = inp.front_rho
	out.conc_rho = inp.conc_rho
	out.border = inp.border
	out.player = inp.player
	out.heading = inp.heading
	var st: GameState = session.state
	_add(out, K_BASE, Vector2.ZERO)
	if _finite(inp.office):
		_add(out, K_OFFICE, inp.office)
	for v: Vector2 in inp.vehicles:
		if _finite(v) and v.length() >= VEHICLE_MIN_M:
			_add(out, K_VEHICLE, v)
	if session.defs.hand_logs.enabled:
		_add(out, K_TRADER, session.defs.hand_logs.trader)
	_add(out, K_SHOP, session.defs.progress.shop_access.counter)
	_add(out, K_SETTLEMENT, Terrain.PAD_CENTER)
	if inp.front_rho >= Fleet.RUNWAY_MIN_RHO:
		_add(out, K_AIRSTRIP, Fleet.BASE_RUNWAY)
	var stand: Vector2 = ShopAccess.stand_pos(st)
	if stand.is_finite():
		_add(out, K_STAND, stand)
	if terrain != null:
		for key: String in TERRAIN_POINTS:
			if terrain.points.has(key):
				var p3: Vector3 = terrain.points[key]
				_add(out, TERRAIN_POINTS[key], Vector2(p3.x, p3.z))
	_collect_plantation(out, st)
	_collect_works(out, st, session.defs)
	_collect_staff(out, st, session.defs, inp.front_rho)
	for route: PackedVector2Array in inp.carrier_routes:
		if route.size() >= 2:
			var ln: Line = Line.new()
			ln.kind = L_CARRIER
			ln.pts = route
			out.lines.append(ln)
	_collect_players(out, st, inp)
	return out


static func _finite(v: Vector2) -> bool:
	return is_finite(v.x) and is_finite(v.y)


static func _add(out: Snapshot, kind: String, pos: Vector2, label_key: String = "") -> Feature:
	var f: Feature = Feature.new()
	f.kind = kind
	f.pos = pos
	f.label_key = label_key
	out.features.append(f)
	return f


## Plantage: je belegtem Chunk (Los) ein Rechteck, doppelte Chunks nur einmal.
static func _collect_plantation(out: Snapshot, st: GameState) -> void:
	var seen: Dictionary[Vector2i, bool] = {}
	var size: float = ForestCells.CHUNK_SIZE
	for lot: Array in st.progress.plantation.lots:
		var cx: int = lot[0] as int
		var cz: int = lot[1] as int
		if cx >= Plantation.AGG_CX or absi(cx) > 4000 or absi(cz) > 4000:
			continue
		var key: Vector2i = Vector2i(cx, cz)
		if seen.has(key):
			continue
		seen[key] = true
		var z: Zone = Zone.new()
		z.kind = Z_PLANTATION
		z.rect = Rect2(Vector2(float(cx), float(cz)) * size, Vector2(size, size))
		out.zones.append(z)


## Werk: Gelände (Hülle aller Teile), Lager, Annahmen, Verladestationen mit ihren Lkw-Routen.
static func _collect_works(out: Snapshot, st: GameState, defs: Defs) -> void:
	var w: FactoryWorks = st.works
	if w == null or w.is_empty():
		return
	var hull: Rect2 = Rect2()
	var first: bool = true
	for p: FactoryMap.Part in w.map.parts_sorted():
		var def: DefsFactory3.PartDef = w.fd.part(p.type)
		if def == null:
			continue
		var c: Vector2 = FactoryWorks.to_world(Vector2(FactoryMap.center_m(def, p)))
		var half: Vector2 = Vector2(FactoryMap.rotated_size(def, p.rot)) * 0.5
		var r: Rect2 = Rect2(c - half, half * 2.0)
		hull = r if first else hull.merge(r)
		first = false
		match def.kind:
			DefsFactory3.KIND_STORAGE:
				_add(out, K_STORAGE, c).part_id = p.id
			DefsFactory3.KIND_INTAKE:
				_add(out, K_INTAKE, c).part_id = p.id
			DefsFactory3.KIND_STATION:
				_add(out, K_STATION, c).part_id = p.id
				_collect_route(out, w, defs, p, def)
	if not first:
		var z: Zone = Zone.new()
		z.kind = Z_FACTORY
		z.rect = hull.grow(FACTORY_PAD_M)
		out.zones.append(z)


## Zonen der Personal-Einsätze: je Einsatz mit Zielart Zone ein Rechteck.
static func _collect_staff(out: Snapshot, st: GameState, defs: Defs, rho: float) -> void:
	if not defs.staff.enabled:
		return
	for a: StaffRoster.Assignment in st.progress.roster.all():
		var t: DefsStaff.TaskDef = defs.staff.task(a.task)
		if t == null or t.target != DefsStaff.TARGET_ZONE:
			continue
		var z: Zone = Zone.new()
		z.kind = Z_STAFF
		z.rect = a.world_rect(defs.staff.cell_m)
		z.staff_id = a.id
		z.task = a.task
		z.heads = StaffEffects.heads(defs, st, a)
		z.active = StaffEffects.active(defs, st, a, rho)
		out.staff_zones.append(z)


## Lkw-Route einer Verladestation: vom Stellplatz geradeaus zum Händler (wie [FactoryLink]).
static func _collect_route(
	out: Snapshot, w: FactoryWorks, defs: Defs, p: FactoryMap.Part, def: DefsFactory3.PartDef
) -> void:
	var path: FactoryLogistics.Path = w.route_path.get(p.id)
	if path == null or w.route_trucks.get(p.id, 0) <= 0:
		return
	var c: Vector2i = FactoryMap.center_m(def, p)
	var dir: Vector2 = Vector2(FactoryMap.rotate(Vector2i(0, 1), p.rot))
	var start: Vector2 = FactoryWorks.to_world(Vector2(c) + dir * (float(def.size.y) + 4.0))
	var way: Vector2 = defs.hand_logs.trader - start
	way = way.normalized() if way.length() > 0.01 else Vector2.RIGHT
	var ln: Line = Line.new()
	ln.kind = L_TRUCK
	ln.pts = PackedVector2Array(
		[
			FactoryWorks.to_world(Vector2(c)),
			start,
			start + way * float(path.off_cm) * 0.01,
			start + way * float(path.length_cm()) * 0.01
		]
	)
	out.lines.append(ln)


## Spieler: der eigene mit Blickrichtung aus [param inp], Mitspieler aus dem Spielstand.
static func _collect_players(out: Snapshot, st: GameState, inp: Inputs) -> void:
	var me: Feature = _add(out, K_PLAYER, inp.player)
	me.heading = inp.heading
	me.is_self = true
	for id: String in st.players:
		if id == inp.own_player:
			continue
		var pl: PlayerState = st.players[id]
		var f: Feature = _add(out, K_PLAYER, Vector2(pl.x, pl.z))
		f.heading = pl.yaw
		f.text = pl.name
