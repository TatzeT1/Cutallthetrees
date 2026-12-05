class_name FactoryTasks
extends RefCounted
## Fabrik-Umbau Paket B: Aufgabenliste der ersten Kette (`docs/PLAN_FABRIK_UMBAU.md` 3.1.3,
## `docs/HOLZWIRTSCHAFT.md` 7.8). Neun Schritte, jeder am ECHTEN Zustand des Werks festgemacht
## (steht, verbunden, läuft, erstes Brett, Verkaufsstelle, verkauft) statt an einem Bestand;
## kein Spielstand-Eintrag außer dem Zähler [member FactoryWorks.hand_sold] für „erstes Brett
## verkauft“. Dazu das Ziel des Weltpfeils ([TaskArrow]) und das Teil, an dem ein Stau steht.
## Reine Logik ohne Nodes.
##
## Schritte 1 bis 4 und 8 gelten nur, solange sie am Zustand stimmen (löscht der Spieler die
## Annahme, ist Schritt 2 wieder offen). Schritte 5 bis 7 und 9 sind Fortschritt: ein späterer
## erledigter Schritt zählt die früheren mit (ein verkauftes Brett setzt „läuft“ und „Stämme da“
## voraus).

enum Step { BUILD_MODE, INTAKE, SAWMILL, STORAGE, STEMS, RUNNING, PLANK, SELL_POINT, SOLD }
const STEP_COUNT: int = 9
## Übersetzungs-Keys der Schritte (wörtlich, damit der Test auf tote Keys sie findet).
const STEP_KEYS: PackedStringArray = [
	"TASK_STEP_1",
	"TASK_STEP_2",
	"TASK_STEP_3",
	"TASK_STEP_4",
	"TASK_STEP_5",
	"TASK_STEP_6",
	"TASK_STEP_7",
	"TASK_STEP_8",
	"TASK_STEP_9",
]
## „Wie“-Zeilen unter dem aktuellen Schritt.
const HOW_KEYS: PackedStringArray = [
	"TASK_HOW_1",
	"TASK_HOW_2",
	"TASK_HOW_3",
	"TASK_HOW_4",
	"TASK_HOW_5",
	"TASK_HOW_6",
	"TASK_HOW_7",
	"TASK_HOW_8",
	"TASK_HOW_9",
]
## Gut, auf das sich „läuft“, „im Lager“ und „verkauft“ beziehen.
const GOOD: String = "planks"
## Feld des Annahme-Vorschlags: Westrand des Betriebsgeländes (Welt 101/79, Karte M5.13).
const START_CELL: Vector2i = Vector2i(50, -40)
## Abstand (Felder) von Annahme zu Säge zu Lager (die Ports der Spalte stoßen aneinander).
const COLUMN_STEP: int = 2
## Größter Suchradius (Felder) für den nächsten freien Bauplatz.
const SEARCH_RADIUS: int = 10
## Ziel-Arten des Pfeils.
const TARGET_NONE: String = "none"
const TARGET_CELL: String = "cell"
const TARGET_PART: String = "part"
const TARGET_TRADER: String = "trader"
const SAWMILL: String = "sawmill"
const INTAKE: String = "intake"
const STORAGE_TYPE: String = "storage_s"
const SELL_TYPE: String = "sell_point"
const PLANT_TYPE: String = "power_wood"


## Ziel des Weltpfeils.
class Target:
	extends RefCounted
	var kind: String = TARGET_NONE
	## Teil-ID (TARGET_PART).
	var part_id: int = -1
	## Bauteil-Typ und Feld, ab dem ein Bauplatz gesucht wird (TARGET_CELL).
	var type: String = ""
	var near: Vector2i = Vector2i.ZERO


## Stand der Liste.
class Result:
	extends RefCounted
	## Der Pfad „Bauholz“ ist frei, die Liste ist überhaupt Thema.
	var visible: bool = false
	var done: Array[bool] = []
	## Erster offener Schritt (STEP_COUNT = alle erledigt).
	var current: int = 0
	## Stau: Maschine mit vollem Ausgang (−1 = keiner), ihr Typ, Nummer je Typ und ob am Haupt-
	## ausgang schon ein Band hängt.
	var jam_id: int = -1
	var jam_type: String = ""
	var jam_no: int = 0
	var jam_linked: bool = false
	## Alles erledigt, aber noch kein Heizwerk: einmaliger Ausbau-Hinweis.
	var upgrade_hint: bool = false
	var target: Target = Target.new()
	## Leiter Hand -> Automatisierung (B5): nächste Station ([HandStations.next_station], "" = alle
	## automatisiert) und ihr Zustand ([constant HandStations.ROW_AVAILABLE] usw.).
	var ladder_next: String = ""
	var ladder_state: String = ""
	## Anzahl automatisierter Stufen der Leiter und Zahl der Stufen insgesamt.
	var ladder_auto: int = 0
	var ladder_total: int = 0

	func is_done() -> bool:
		return current >= STEP_COUNT

	func count_done() -> int:
		var n: int = 0
		for d: bool in done:
			if d:
				n += 1
		return n


## Key des Schritt-Texts (TASK_STEP_<n>, n ab 1).
static func step_key(step: int) -> String:
	return STEP_KEYS[clampi(step, 0, STEP_COUNT - 1)]


## Key der „Wie“-Zeile des Schritts (TASK_HOW_<n>, n ab 1).
static func how_key(step: int) -> String:
	return HOW_KEYS[clampi(step, 0, STEP_COUNT - 1)]


## Stand für die Partie [param s] mit Werk [param w] (null = noch nichts gebaut).
## [param build_seen]: Der Bau-Modus war in dieser Sitzung einmal offen (Schritt 1).
static func evaluate(s: GameSession, w: FactoryWorks, build_seen: bool) -> Result:
	var r: Result = Result.new()
	r.done.resize(STEP_COUNT)
	r.done.fill(false)
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	if fd == null or not fd.enabled or not FactoryUnlocks.of(s.defs, s.state).has("lumber"):
		return r
	r.visible = true
	var m: FactoryMap = w.map if w != null else null
	# Die Annahme der Basis ist der Schacht (B3, `tube_fed`): er zählt wie eine Holzannahme.
	var intakes: PackedInt32Array = _ids_of(m, INTAKE)
	if w != null:
		intakes.append_array(w.chute_ids())
	_ladder(s, r)
	var saws: PackedInt32Array = _ids_of(m, SAWMILL)
	var stores: PackedInt32Array = _storages(fd, m)
	var linked_saws: PackedInt32Array = _reach(w, intakes, saws)
	var linked_stores: PackedInt32Array = _reach(w, linked_saws, stores)
	var sells: PackedInt32Array = _sell_points(fd, m)
	var feeders: PackedInt32Array = linked_saws.duplicate()
	feeders.append_array(linked_stores)
	var linked_sells: PackedInt32Array = _reach(w, feeders, sells)
	var d: Array[bool] = r.done
	d[Step.BUILD_MODE] = build_seen or not intakes.is_empty()
	d[Step.INTAKE] = not intakes.is_empty()
	d[Step.SAWMILL] = not linked_saws.is_empty()
	# Direktvertrieb: Eine Säge an einer Verkaufsstelle braucht kein Lager (R2-11).
	d[Step.STORAGE] = not linked_stores.is_empty() or not _reach(w, linked_saws, sells).is_empty()
	d[Step.STEMS] = _has_stems(w, intakes, saws)
	d[Step.RUNNING] = _has_run(fd, w, saws)
	var sold: bool = _sold(fd, w)
	d[Step.PLANK] = sold or _has_plank(s, w, stores)
	d[Step.SELL_POINT] = not linked_sells.is_empty()
	d[Step.SOLD] = sold
	# Fortschritt: ein späterer Schritt zieht die früheren nach (die Verkaufsstelle ist
	# Zustand: Schritt 8 bleibt offen, bis eine steht, auch wenn von Hand verkauft wurde).
	for i: int in range(Step.SOLD, Step.STEMS, -1):
		if d[i] and i - 1 != Step.SELL_POINT:
			d[i - 1] = true
	if sold:
		d[Step.PLANK] = true
	r.current = STEP_COUNT
	for i: int in STEP_COUNT:
		if not d[i]:
			r.current = i
			break
	_jam(w, r)
	r.upgrade_hint = r.is_done() and _ids_of(m, PLANT_TYPE).is_empty()
	_target(w, r, intakes, saws, linked_saws, stores, linked_stores, sells, linked_sells)
	return r


## Füllt die Leiter Hand -> Automatisierung ([HandStations]) in [param r].
static func _ladder(s: GameSession, r: Result) -> void:
	var hs: DefsHandStations.HandStationsDef = s.defs.base.hand
	r.ladder_total = hs.stations.size()
	for sd: DefsHandStations.StationDef in hs.stations:
		if HandStations.is_automated(s.state, sd.id):
			r.ladder_auto += 1
	r.ladder_next = HandStations.next_station(s.defs, s.state)
	if r.ladder_next != "":
		r.ladder_state = HandStations.row_state(s.defs, s.state, r.ladder_next)


## Nummer des Teils [param id] unter den Teilen seines Typs (1-basiert, nach ID).
static func ordinal(w: FactoryWorks, id: int) -> int:
	var p: FactoryMap.Part = w.map.part(id) if w != null else null
	if p == null:
		return 0
	var n: int = 0
	for other: int in w.map.ids():
		if w.map.part(other).type == p.type:
			n += 1
		if other == id:
			return n
	return n


## Erstes Feld ab [param near] (Ringe nach außen), auf dem [param type] gesetzt werden könnte
## (zu teuer oder gesperrt zählt als Bauland); [param near] selbst, wenn nichts frei ist.
static func suggest_cell(s: GameSession, w: FactoryWorks, type: String, near: Vector2i) -> Vector2i:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	if fd.part(type) == null:
		return near
	var works: FactoryWorks = w if w != null else FactoryWorks.new(fd)
	var map: FactoryMap = works.map
	var land: FactoryMap.LandCtx = BuildArea.ctx(s, works)
	for ring: int in SEARCH_RADIUS + 1:
		for dz: int in range(-ring, ring + 1):
			for dx: int in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				var c: Vector2i = near + Vector2i(dx, dz)
				var why: String = map.can_place(fd, FactoryMap.Part.make(type, c.x, c.y), land)
				if why == FactoryMap.OK or why == FactoryMap.TOO_EXPENSIVE:
					return c
	return near


# --- Zustand ---------------------------------------------------------------------------------


static func _ids_of(m: FactoryMap, type: String) -> PackedInt32Array:
	var out: PackedInt32Array = []
	if m == null:
		return out
	for id: int in m.ids():
		if m.part(id).type == type:
			out.append(id)
	return out


static func _storages(fd: DefsFactory3.Factory3Def, m: FactoryMap) -> PackedInt32Array:
	var out: PackedInt32Array = []
	if m == null:
		return out
	for id: int in m.ids():
		var def: DefsFactory3.PartDef = fd.part(m.part(id).type)
		if def != null and def.kind == DefsFactory3.KIND_STORAGE and not def.is_sell_point():
			out.append(id)
	return out


## Verkaufsstellen (Lager mit Markt).
static func _sell_points(fd: DefsFactory3.Factory3Def, m: FactoryMap) -> PackedInt32Array:
	var out: PackedInt32Array = []
	if m == null:
		return out
	for id: int in m.ids():
		var def: DefsFactory3.PartDef = fd.part(m.part(id).type)
		if def != null and def.is_sell_point():
			out.append(id)
	return out


## Die Teile aus [param targets], die von einem der Teile [param from] über Netz-Kanten (Bänder,
## Weichen, direkte Anschlüsse) erreichbar sind.
static func _reach(
	w: FactoryWorks, from: PackedInt32Array, targets: PackedInt32Array
) -> PackedInt32Array:
	var out: PackedInt32Array = []
	if w == null or from.is_empty() or targets.is_empty():
		return out
	var next: Dictionary[int, PackedInt32Array] = {}
	for sg: FactoryNet.Segment in w.net.segments:
		if sg.from_id < 0 or sg.to_id < 0:
			continue
		if not next.has(sg.from_id):
			next[sg.from_id] = PackedInt32Array()
		var list: PackedInt32Array = next[sg.from_id]
		list.append(sg.to_id)
		next[sg.from_id] = list
	var seen: Dictionary[int, bool] = {}
	var todo: Array[int] = []
	for id: int in from:
		seen[id] = true
		todo.append(id)
	while not todo.is_empty():
		var cur: int = todo.pop_back()
		for to: int in next.get(cur, PackedInt32Array()):
			if not seen.has(to):
				seen[to] = true
				todo.append(to)
	for id: int in targets:
		if seen.has(id) and not from.has(id):
			out.append(id)
	return out


static func _has_stems(w: FactoryWorks, intakes: PackedInt32Array, saws: PackedInt32Array) -> bool:
	if w == null:
		return false
	for id: int in intakes:
		if w.sim.intake_stems(id) > 0:
			return true
	for id: int in saws:
		if (w.sim.part_contents(id).get("log", 0) as int) > 0:
			return true
	return false


## Index von [constant GOOD] in den Statistik-Blöcken der Simulation (−1 = unbekannt).
static func _good(fd: DefsFactory3.Factory3Def) -> int:
	return fd.item_index(GOOD)


static func _has_run(fd: DefsFactory3.Factory3Def, w: FactoryWorks, saws: PackedInt32Array) -> bool:
	if w == null:
		return false
	for id: int in saws:
		var st: String = w.sim.status_of(id)
		if st == "running" or st == "throttled":
			return true
	var g: int = _good(fd)
	return g >= 0 and w.sim.st_tot[g] + w.sim.st_cur[g] > 0


static func _sold(fd: DefsFactory3.Factory3Def, w: FactoryWorks) -> bool:
	if w == null:
		return false
	if w.hand_sold > 0:
		return true
	var g: int = _good(fd)
	return g >= 0 and w.sim.st_tot[w.sim.gcount + g] + w.sim.st_cur[w.sim.gcount + g] > 0


static func _has_plank(s: GameSession, w: FactoryWorks, stores: PackedInt32Array) -> bool:
	if w == null:
		return false
	for id: int in stores:
		if (w.sim.part_contents(id).get(GOOD, 0) as int) > 0:
			return true
	var me: PlayerState = s.state.host()
	return me != null and me.goods.has(GOOD)


static func _jam(w: FactoryWorks, r: Result) -> void:
	if w == null:
		return
	for id: int in w.map.ids():
		if w.sim.status_of(id) != "out_full":
			continue
		var p: FactoryMap.Part = w.map.part(id)
		r.jam_id = id
		r.jam_type = p.type
		r.jam_no = ordinal(w, id)
		r.jam_linked = w.net.segment_from(id, "out_main") != null
		return


static func _target(
	w: FactoryWorks,
	r: Result,
	intakes: PackedInt32Array,
	saws: PackedInt32Array,
	linked_saws: PackedInt32Array,
	stores: PackedInt32Array,
	linked_stores: PackedInt32Array,
	sells: PackedInt32Array,
	linked_sells: PackedInt32Array
) -> void:
	var t: Target = r.target
	var intake: FactoryMap.Part = w.map.part(intakes[0]) if not intakes.is_empty() else null
	var saw_id: int = linked_saws[0] if not linked_saws.is_empty() else -1
	var store_id: int = linked_stores[0] if not linked_stores.is_empty() else -1
	if r.jam_id >= 0 and r.current >= Step.SAWMILL:
		_part(t, r.jam_id)
		return
	match r.current:
		Step.BUILD_MODE, Step.INTAKE:
			_cell(t, INTAKE, START_CELL)
		Step.SAWMILL:
			if saws.is_empty() and intake != null:
				_cell(t, SAWMILL, Vector2i(intake.cx, intake.cz + COLUMN_STEP))
			else:
				_part(t, saws[0] if not saws.is_empty() else -1)
		Step.STORAGE:
			var from: FactoryMap.Part = w.map.part(saw_id) if saw_id >= 0 else null
			if stores.is_empty() and from != null:
				_cell(t, STORAGE_TYPE, Vector2i(from.cx, from.cz + COLUMN_STEP))
			else:
				_part(t, stores[0] if not stores.is_empty() else -1)
		Step.STEMS:
			_part(t, intakes[0] if not intakes.is_empty() else -1)
		Step.RUNNING:
			_part(t, saw_id)
		Step.PLANK:
			_part(t, store_id)
		Step.SELL_POINT:
			var from_id: int = store_id if store_id >= 0 else saw_id
			var from_part: FactoryMap.Part = w.map.part(from_id) if from_id >= 0 else null
			if sells.is_empty() and from_part != null:
				_cell(t, SELL_TYPE, Vector2i(from_part.cx, from_part.cz + COLUMN_STEP))
			else:
				_part(t, sells[0] if not sells.is_empty() else -1)
		Step.SOLD:
			if not linked_sells.is_empty():
				_part(t, linked_sells[0])
			else:
				t.kind = TARGET_TRADER


static func _part(t: Target, id: int) -> void:
	if id >= 0:
		t.kind = TARGET_PART
		t.part_id = id


static func _cell(t: Target, type: String, near: Vector2i) -> void:
	t.kind = TARGET_CELL
	t.type = type
	t.near = near
