class_name MigrationB2
extends RefCounted
## Migration v6 → v7, Punkte 5–7 (M5.8 Teil B2, `docs/FORTSCHRITT.md` 10.2): Logistik,
## Handholz-Polter, Wald. Aufgerufen aus [method Migration7.sanitize] mit Spieldaten, wenn
## `progress.migrated_from == 6`. Reine Logik ohne Nodes.
##
## Vereinfachung zu Punkt 7: Der „Nachwuchs alter Stände“ (Front-Nachwuchs aus `plant_age`)
## entfällt mit der einen Rodung (`world.rotations = 1`) und ist nicht mehr berechenbar. Als
## Altbestand gelten die Hand-Fällungen späterer Rotationen (Chunk-Zeilen mit Rotation > 0 und
## Schneisen jenseits der neuen Konzession): Sie werden verworfen und je Chunk zu einem Los
## „legacy“ mit so vielen Bäumen, wie der Chunk Einträge hatte, im Alter [constant LEGACY_AGE_S].

## Mindest-Anzahl Träger, wenn der Abholservice (`log_pickup`) gekauft war.
const MIN_CARRIERS: int = 4
## Verlangte Kapazität relativ zur Produktion (Punkt 5).
const HANDOVER_MARGIN: float = 1.2
## Art der übernommenen Plantagen-Lose.
const ART_LEGACY: String = "legacy"
## Alter der Altbestand-Lose in Sekunden (hiebsreif; Obergrenze laut Plan: 20 min).
const LEGACY_AGE_S: float = 720.0
const SERVICE_UPGRADE: String = "log_pickup"


static func run(defs: Defs, state: GameState) -> void:
	handover(defs, state)
	hand_logs_to_piles(defs, state)
	legacy_forest(defs, state)


## Punkt 5: Abholer mit Kapazität ≥ 1,2 × Produktion (Stämme/s) schlüsselfertig, Rückstand 0.
## Die Kapazität rechnet mit dem Laufweg zur Front (Front-Radius · `road_factor`, wie
## [method HaulSim.front_distance]); ein Weg von 0 m würde die Träger überschätzen.
static func handover(defs: Defs, state: GameState) -> void:
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	var pr: LogPiles = state.progress.piles
	pr.backlog_st = 0.0
	pr.backlog_value = 0.0
	if not h.enabled or h.kinds.is_empty():
		return
	var owns_p1: bool = state.get_bought(defs.producers[0].id) >= 1
	var service: bool = state.has_upgrade(SERVICE_UPGRADE)
	if not owns_p1 and not service:
		return
	var eco: Economy = Economy.new(defs)
	var m: Economy.Modifiers = eco.modifiers(state)
	var need: float = HANDOVER_MARGIN * eco.trees_per_second(state, m) * h.logs_per_tree
	var d_m: float = eco.concession(state).front_radius(state.felled) * h.road_factor
	var before: int = _total(pr.crews)
	if service:
		var first: String = h.kinds[0].id
		pr.crews[first] = maxi(pr.crews.get(first, 0) as int, MIN_CARRIERS)
	for k: DefsProgress.HaulerKind in h.kinds:
		var n: int = pr.crews.get(k.id, 0) as int
		while n < k.max_count and LogPiles.capacity(h, pr.crews, m.haul.hauler_mult, d_m) < need:
			n += 1
			pr.crews[k.id] = n
		if LogPiles.capacity(h, pr.crews, m.haul.hauler_mult, d_m) >= need:
			break
	state.progress.handover_now = _total(pr.crews) != before


## Punkt 6: lose Stämme der Welt → Hand-Polter (Codes unverändert); Trage und Pritsche bleiben.
static func hand_logs_to_piles(defs: Defs, state: GameState) -> void:
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	if not h.enabled:
		return
	for l: HandLogs.Log in state.hand_logs.world:
		state.progress.piles.add_hand_log(
			l.code, l.x_cm, l.z_cm, LogPiles.ART_HAND, state.sim_tick, h
		)
	state.hand_logs.world.clear()


## Punkt 7: Hand-Fällungen späterer Rotationen verwerfen, je Chunk ein Los „legacy“.
static func legacy_forest(defs: Defs, state: GameState) -> void:
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	if not f.enabled:
		return
	var d: Dictionary = state.hand.to_dict()
	var probe: HandFelled = HandFelled.new()
	probe.pass_trees = Economy.new(defs).concession(state).pass_trees
	var kept: Array = []
	var counts: Dictionary[Vector2i, int] = {}
	var dropped: bool = false
	for row: Array in d["chunks"] as Array:
		if (row[3] as int) <= 0:
			kept.append(row)
			continue
		dropped = true
		var ch: Vector2i = Vector2i(row[0] as int, row[1] as int)
		counts[ch] = counts.get(ch, 0) as int + _bit_count(row[4] as String)
	var swaths: Array = []
	for sw: Array in d["swaths"] as Array:
		if probe.rotation_of(sw[3] as float) > 0:
			dropped = true
		else:
			swaths.append(sw)
	if not dropped:
		return
	state.hand = HandFelled.from_dict({"chunks": kept, "swaths": swaths})
	var keys: Array[Vector2i] = []
	keys.assign(counts.keys())
	keys.sort_custom(
		func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y)
	)
	var plant: Plantation = state.progress.plantation
	var takt: int = state.sim_tick - int(LEGACY_AGE_S / Plantation.TICK_S)
	for ch: Vector2i in keys:
		if plant.lots.size() >= f.max_lots:
			break
		var bits: String = Plantation.bits_empty()
		for slot: int in mini(counts[ch], Plantation.SLOTS):
			bits = Plantation.bits_set(bits, slot, true)
		plant.lots.append([ch.x, ch.y, takt, ART_LEGACY, bits])
		state.progress.legacy_now = true


static func _bit_count(hex: String) -> int:
	var n: int = 0
	for v: int in hex.hex_decode():
		var x: int = v
		while x != 0:
			n += x & 1
			x >>= 1
	return n


static func _total(crews: Dictionary) -> int:
	var n: int = 0
	for k: Variant in crews:
		n += crews[k] as int
	return n
