class_name IncidentTarget
extends RefCounted
## Ziel einer neuen Störung (M6 Teil 2): Teil des Werks (−1 = keines) und Lage in Weltmetern.
## [method pick] wählt aus den Kandidaten der Art immer mit genau einem Zufallsaufruf (kein Aufruf
## ohne Kandidaten), in fester Reihenfolge (Teile nach ID, Polter vor Plantagen-Losen). Reine Logik.

var part: int = -1
var at: Vector2 = Vector2.ZERO
## Ausrichtung der Darstellung in Vierteldrehungen (nur Optik).
var q: int = 0
## Höhe über dem Gelände in m (Ebene des Teils; 0 für Boden, Brand, Polter; Befund R3-01).
var y: float = 0.0


static func make(p_part: int, p_at: Vector2) -> IncidentTarget:
	var t: IncidentTarget = IncidentTarget.new()
	t.part = p_part
	t.at = p_at
	return t


## Ziel für die Störungsart [param kind]; null, wenn es keinen Kandidaten gibt.
static func pick(
	defs: Defs, state: GameState, kind: String, rng: RandomNumberGenerator
) -> IncidentTarget:
	if kind == "press":
		return make(-1, Vector2.ZERO)
	var list: Array[IncidentTarget] = candidates(defs, state, kind)
	if list.is_empty():
		return null
	return list[rng.randi_range(0, list.size() - 1)]


## Alle Kandidaten der Art [param kind] in fester Reihenfolge.
static func candidates(defs: Defs, state: GameState, kind: String) -> Array[IncidentTarget]:
	var out: Array[IncidentTarget] = []
	var w: FactoryWorks = state.works
	if kind == "fire":
		_fuel(state, out)
		return out
	if w == null:
		return out
	var fd: DefsFactory3.Factory3Def = defs.factory3
	for p: FactoryMap.Part in w.map.parts_sorted():
		var def: DefsFactory3.PartDef = fd.part(p.type)
		if def == null:
			continue
		var k: String = def.kind
		var ok: bool = false
		match kind:
			"tree_fall":
				ok = Incidents.BELT_FED.has(k)
			"monkeys":
				ok = k == DefsFactory3.KIND_STORAGE and w.sim.store_count(p.id) > 0
			"animals":
				ok = k == DefsFactory3.KIND_STATION and w.route_market.has(p.id)
			"protest":
				ok = k == DefsFactory3.KIND_INTAKE or k == DefsFactory3.KIND_STATION
			"storm":
				ok = k == DefsFactory3.KIND_MACHINE
		if ok:
			var t: IncidentTarget = make(
				p.id, feed_point(fd, def, p) if kind == "tree_fall" else center(def, p)
			)
			t.q = yaw_q(fd, p, kind == "tree_fall")
			t.y = height_m(fd, p)
			out.append(t)
	return out


## Höhe der Ebene des Teils über dem Gelände in m (Befund R3-01: Ereignisse erscheinen auf
## Plattformen, nicht am Boden darunter).
static func height_m(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> float:
	return float(fd.level_height_cm(p.lvl)) * 0.01


## Mitte des Teils in Weltmetern.
static func center(def: DefsFactory3.PartDef, p: FactoryMap.Part) -> Vector2:
	return FactoryWorks.to_world(Vector2(FactoryMap.center_m(def, p)))


## Stelle auf dem Zubringerband: ein Meter vor dem ersten Eingang des Teils (Mitte, wenn keiner).
static func feed_point(
	fd: DefsFactory3.Factory3Def, def: DefsFactory3.PartDef, p: FactoryMap.Part
) -> Vector2:
	for port: FactoryNet.Port in FactoryNet.ports_of(fd, p):
		if port.is_input:
			return FactoryWorks.to_world(
				Vector2(float(port.pos.x + port.normal.x), float(port.pos.y + port.normal.y))
			)
	return center(def, p)


## Vierteldrehung der Darstellung: der Baum liegt quer zum Zubringerband (Stamm senkrecht zur
## Eingangsnormalen), alles andere blickt in Richtung der Front des Teils.
static func yaw_q(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part, across: bool) -> int:
	var dir: Vector2 = Vector2(FactoryMap.rotate(Vector2i(0, 1), p.rot))
	if across:
		for port: FactoryNet.Port in FactoryNet.ports_of(fd, p):
			if port.is_input:
				dir = Vector2(port.normal)
				break
	var w: Vector2 = Vector2(dir.x, -dir.y)
	var theta: float = atan2(-w.x, -w.y) if across else atan2(w.x, w.y)
	return posmod(roundi(theta / (PI * 0.5)) + (2 if across else 0), 4)


## Brennbares: Hand-Polter, dann Plantagen-Lose mit echtem Ort (je Chunk einmal).
static func _fuel(state: GameState, out: Array[IncidentTarget]) -> void:
	for e: Array in state.progress.piles.hand_piles:
		out.append(make(-1, LogCommands.pile_pos_of(e)))
	var seen: Dictionary[Vector2i, bool] = {}
	for lot_v: Variant in state.progress.plantation.lots:
		var lot: Array = lot_v as Array
		var cx: int = lot[0] as int
		if cx == Plantation.AGG_CX:
			continue
		var c: Vector2i = Vector2i(cx, lot[1] as int)
		if not seen.has(c):
			seen[c] = true
			out.append(make(-1, chunk_center(c)))


static func chunk_center(c: Vector2i) -> Vector2:
	var s: float = ForestCells.CHUNK_SIZE
	return Vector2((float(c.x) + 0.5) * s, (float(c.y) + 0.5) * s)


## Affen: nimmt bis zu [param qty] Teile aus dem Lager [param part]; gibt die Zahl zurück.
static func steal(state: GameState, part_id: int, qty: int) -> int:
	var w: FactoryWorks = state.works
	if w == null or part_id < 0:
		return 0
	return w.sim.take_codes(part_id, qty, PackedInt32Array(), PackedByteArray())
