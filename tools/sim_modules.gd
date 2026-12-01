class_name SimModules
extends RefCounted
## Bot-Module für den Balancing-Simulator (M5.9 Teil 1, Paket C; `docs/HOLZWIRTSCHAFT.md` 11.2).
## Nicht Teil des Spiels. Zwei Arten von Bausteinen:
## - [method cells]: je Rezept eine analytische Zelle (Maschine, Zyklus, Ströme, Leistung,
##   Grundfläche, Bandfelder je Maschine) aus `balance.json`; der Bedarfsrechner des Bots
##   ([BalanceFactory3]) setzt daraus die Maschinenzahlen je Produktlinie zusammen.
## - [method saw_street]: eine konkrete Zelle als [FactoryMap] (Annahme → zwei Sägen → Zusammen-
##   führung → Lager → Verladestation) mit einem Breitensuche-Router für Bänder; sie dient dem
##   Test-Orakel (Planungsrechner ± 3 % gegen die Item-Simulation von Paket B, Assert W6) und
##   den Kosten der Bauteile. Weitere konkrete Zellen folgen mit dem Orakel.
## Alles deterministisch (feste Reihenfolgen).

const DIRS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]
## Suchfenster des Routers in Feldern um Start und Ziel.
const SEARCH_MARGIN: int = 24
## Bandfelder je Maschine für Zubringer und Abgang (Kostenschätzung des Bots).
const BELT_FIELDS_PER_MACHINE: int = 8


## Eine Bandverbindung: Quelle (Teil, Port) → Ziel (Teil, Port) auf Stufe [member mk].
class Job:
	extends RefCounted
	var a: int = 0
	var ap: String = ""
	var b: int = 0
	var bp: String = ""
	var mk: int = 1

	static func make(p_a: int, p_ap: String) -> Job:
		var j: Job = Job.new()
		j.a = p_a
		j.ap = p_ap
		return j


## Drehung (0 … 3), die die lokale Front +Y nach [param d] dreht.
static func rot_of(d: Vector2i) -> int:
	if d == Vector2i(-1, 0):
		return 1
	if d == Vector2i(0, -1):
		return 2
	if d == Vector2i(1, 0):
		return 3
	return 0


## Analytische Zellen je Rezept (Maschine, Ströme je Maschine in Teilen/s, Leistung, Größe).
static func cells(fd: DefsFactory3.Factory3Def) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: DefsFactory3.RecipeDef in fd.recipes:
		var pd: DefsFactory3.PartDef = fd.part(r.machine)
		var cyc: float = float(r.cycle_ticks) / float(fd.tick_hz)
		var ins: Dictionary = {}
		var outs: Dictionary = {}
		var sides: Dictionary = {}
		for i: int in r.in_goods.size():
			ins[r.in_goods[i]] = float(r.in_qty[i]) / cyc
		for i: int in r.out_goods.size():
			outs[r.out_goods[i]] = float(r.out_qty[i]) / cyc
		for i: int in r.side_goods.size():
			sides[r.side_goods[i]] = float(r.side_qty[i]) / cyc
		(
			out
			. append(
				{
					"id": "cell_" + r.id,
					"recipe": r.id,
					"machine": r.machine,
					"unlock": r.unlock,
					"cycle_s": cyc,
					"in": ins,
					"out": outs,
					"side": sides,
					"power_mw": float(pd.power_kw) / 1000.0,
					"size": [pd.size.x, pd.size.y],
					"belt_fields": BELT_FIELDS_PER_MACHINE,
				}
			)
		)
	return out


# --- Router ------------------------------------------------------------------------------------


static func _port(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, id: int, name: String
) -> FactoryNet.Port:
	for p: FactoryNet.Port in FactoryNet.ports_of(fd, map.part(id)):
		if p.name == name:
			return p
	return null


## Feld direkt vor dem Port (außerhalb des Teils).
static func outside_cell(p: FactoryNet.Port) -> Vector2i:
	return Vector2i(
		floori(float(p.pos.x + p.normal.x) / 2.0), floori(float(p.pos.y + p.normal.y) / 2.0)
	)


## Verbindet Ausgang [param a_port] von Teil [param a] mit Eingang [param b_port] von Teil [param b]
## über Bänder der Stufe [param mk] (Breitensuche um alles Gesetzte herum). Stoßen die Ports
## aneinander, wird nichts gesetzt. Gibt false zurück, wenn kein Weg existiert.
static func link(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	a: int,
	a_port: String,
	b: int,
	b_port: String,
	mk: int = 1,
	reserved: Dictionary[Vector2i, bool] = {}
) -> bool:
	var po: FactoryNet.Port = _port(fd, map, a, a_port)
	var pi: FactoryNet.Port = _port(fd, map, b, b_port)
	if po == null or pi == null:
		return false
	if po.pos == pi.pos and po.normal == -pi.normal:
		return true
	var start: Vector2i = outside_cell(po)
	var goal: Vector2i = outside_cell(pi)
	if map.part_at(start.x, start.y) != null or map.part_at(goal.x, goal.y) != null:
		return false
	var lo: Vector2i = (
		Vector2i(mini(start.x, goal.x), mini(start.y, goal.y)) - Vector2i.ONE * SEARCH_MARGIN
	)
	var hi: Vector2i = (
		Vector2i(maxi(start.x, goal.x), maxi(start.y, goal.y)) + Vector2i.ONE * SEARCH_MARGIN
	)
	var prev: Dictionary[Vector2i, Vector2i] = {start: start}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size() and not prev.has(goal):
		var c: Vector2i = queue[head]
		head += 1
		for d: Vector2i in DIRS:
			var n: Vector2i = c + d
			if prev.has(n) or n.x < lo.x or n.y < lo.y or n.x > hi.x or n.y > hi.y:
				continue
			if map.part_at(n.x, n.y) == null and (n == goal or not reserved.has(n)):
				prev[n] = c
				queue.append(n)
	if not prev.has(goal):
		return false
	var path: Array[Vector2i] = [goal]
	while path[0] != start:
		path.push_front(prev[path[0]])
	return _lay(map, path, po.normal, -pi.normal, mk)


static func _lay(
	map: FactoryMap, path: Array[Vector2i], d_first: Vector2i, d_last: Vector2i, mk: int
) -> bool:
	var types: PackedStringArray = []
	var rots: PackedInt32Array = []
	for i: int in path.size():
		var d_in: Vector2i = d_first if i == 0 else path[i] - path[i - 1]
		var d_out: Vector2i = d_last if i == path.size() - 1 else path[i + 1] - path[i]
		if d_out == -d_in:
			return false
		var rot: int = rot_of(d_in)
		var type: String = "belt"
		if d_out != d_in:
			var right: bool = FactoryMap.rotate(Vector2i(1, 0), rot) == d_out
			type = "belt_curve_r" if right else "belt_curve_l"
		types.append(type)
		rots.append(rot)
	for k: int in path.size():
		var part: FactoryMap.Part = FactoryMap.Part.make(
			types[k], path[k].x, path[k].y, 0, rots[k], "", mk
		)
		if map.add(part) < 0:
			return false
	return true


# --- Konkrete Zelle: Sägestraße ----------------------------------------------------------------


## Sägestraße: Annahme → zwei Sägen (Rezept saw) → Zusammenführung aller vier Ausgänge →
## Lager → Verladestation. Bei 1 Los/s: 2 Bretter/s und 2 Späne/s. Gibt die Karte zurück;
## [param ids] erhält Annahme, Säge A, Säge B, Lager, Station.
static func saw_street(fd: DefsFactory3.Factory3Def, ids: PackedInt32Array) -> FactoryMap:
	for perm: Array in _permutations(4):
		ids.clear()
		var m: FactoryMap = _street(fd, perm, ids)
		if m != null:
			return m
	push_error("SimModules: keine Belegung der Sägestraße routbar")
	return null


## Alle Anordnungen von 0 … n−1 in fester Reihenfolge.
static func _permutations(n: int) -> Array[Array]:
	var out: Array[Array] = []
	var cur: Array = []
	var used: Array = []
	used.resize(n)
	used.fill(false)
	_perm_rec(n, cur, used, out)
	return out


static func _perm_rec(n: int, cur: Array, used: Array, out: Array[Array]) -> void:
	if cur.size() == n:
		out.append(cur.duplicate())
		return
	for i: int in n:
		if not used[i]:
			used[i] = true
			cur.append(i)
			_perm_rec(n, cur, used, out)
			cur.pop_back()
			used[i] = false


## Eine Belegung der vier Säge-Ausgänge auf die Zusammenführungen; null, wenn ein Band fehlt.
static func _street(fd: DefsFactory3.Factory3Def, perm: Array, ids: PackedInt32Array) -> FactoryMap:
	var map: FactoryMap = FactoryMap.new(fd)
	var intake: int = map.add(FactoryMap.Part.make("intake", 0, 0))
	var saw_a: int = map.add(FactoryMap.Part.make("sawmill", 0, 3, 0, 0, "saw"))
	var saw_b: int = map.add(FactoryMap.Part.make("sawmill", 7, 3, 0, 0, "saw"))
	var store: int = map.add(FactoryMap.Part.make("storage_s", 3, 16))
	var station: int = map.add(FactoryMap.Part.make("truck_station", 2, 22))
	var jobs: Array[Job] = []
	var all: Array[Job] = [
		Job.make(saw_a, "out_main"),
		Job.make(saw_a, "out_side"),
		Job.make(saw_b, "out_main"),
		Job.make(saw_b, "out_side"),
	]
	var srcs: Array[Job] = []
	for i: int in perm:
		srcs.append(all[i])
	_merge(fd, map, srcs, store, "in", 3, jobs)
	var reserved: Dictionary[Vector2i, bool] = {}
	for j: Job in jobs:
		reserved[outside_cell(_port(fd, map, j.a, j.ap))] = true
		reserved[outside_cell(_port(fd, map, j.b, j.bp))] = true
	for pn: String in ["in", "in_left", "in_side"]:
		for mid: int in map.ids():
			if map.part(mid).type == "merger":
				reserved[outside_cell(_port(fd, map, mid, pn))] = true
	var ok: bool = true
	for j: Job in jobs:
		ok = ok and link(fd, map, j.a, j.ap, j.b, j.bp, j.mk, reserved)
	ok = ok and link(fd, map, intake, "out_main", saw_a, "in")
	ok = ok and link(fd, map, intake, "out_side", saw_b, "in")
	ok = ok and link(fd, map, store, "out_main", station, "in", 3)
	if not ok:
		return null
	ids.append_array(PackedInt32Array([intake, saw_a, saw_b, store, station]))
	return map


## Setzt eine Kette von Zusammenführungen vor [param sink_port] und trägt die Bandverbindungen
## in [param jobs] ein (Reihenfolge der Quellen; [param sources] nur Quelle und Port).
static func _merge(
	fd: DefsFactory3.Factory3Def,
	map: FactoryMap,
	sources: Array[Job],
	sink: int,
	sink_port: String,
	mk: int,
	jobs: Array[Job]
) -> void:
	var po: FactoryNet.Port = _port(fd, map, sink, sink_port)
	var cell: Vector2i = outside_cell(po)
	var rot: int = rot_of(-po.normal)
	var m: int = map.add(FactoryMap.Part.make("merger", cell.x, cell.y, 0, rot))
	var names: PackedStringArray = ["in_left", "in_side", "in"]
	var take: int = mini(sources.size(), 3) if sources.size() <= 3 else 2
	for i: int in take:
		var j: Job = Job.make(sources[i].a, sources[i].ap)
		j.b = m
		j.bp = names[i]
		j.mk = mk
		jobs.append(j)
	if sources.size() > 3:
		var rest: Array[Job] = []
		rest.append_array(sources.slice(2))
		_merge(fd, map, rest, m, "in", mk, jobs)


## Prüft die Sägestraße mit dem Planungsrechner (1 Los/s: je 2 Bretter und Späne je s verkauft).
## Gibt die Abweichungen als Texte zurück.
static func check_saw_street(fd: DefsFactory3.Factory3Def) -> PackedStringArray:
	var bad: PackedStringArray = []
	var ids: PackedInt32Array = []
	var map: FactoryMap = SimModules.saw_street(fd, ids)
	if map == null:
		bad.append("Sägestraße nicht routbar")
		return bad
	var ctx: FactoryPlanContext = FactoryPlanContext.new()
	ctx.ignore_power = true
	ctx.intake_stems_s = float(fd.lot_stems)
	var path: FactoryLogistics.Path = FactoryLogistics.route(
		FactoryLogistics.RoadGraph.line(10.0, 100.0), 0, 2
	)
	ctx.routes[ids[4]] = FactoryLogistics.Route.make(
		ids[4], FactoryLogistics.MARKET_TRADER, 4, path
	)
	var r: FactoryPlan.Result = FactoryPlan.solve(fd, map, ctx)
	for g: String in ["planks", "chips"]:
		if absf(r.sold(g) - 2.0) > 0.02:
			bad.append("Sägestraße verkauft %s: %.3f statt 2" % [g, r.sold(g)])
	return bad


## Der Inhalt der Datei: Zellen und Sägestraße.
static func build(fd: DefsFactory3.Factory3Def) -> Dictionary:
	var ids: PackedInt32Array = []
	var map: FactoryMap = SimModules.saw_street(fd, ids)
	var rows: Array = []
	for p: FactoryMap.Part in map.parts_sorted():
		rows.append(p.to_array())
	return {
		"cells": SimModules.cells(fd),
		"saw_street": {"ids": Array(ids), "parts": rows},
	}


## Der Inhalt von `tools/data/sim_modules.json` als Text.
static func file_text(fd: DefsFactory3.Factory3Def) -> String:
	return JSON.stringify(build(fd), "	", true)
