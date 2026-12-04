class_name FactoryChain
extends RefCounted
## Baut Werksketten der Fabrik F3 per Befehl (M5.9 Paket D; Smoke-Test `tools/smoke_factory.gd`
## und Tests). Nur Werkzeug, nicht Teil des Spiels: Es stellt nichts direkt in die Karte, sondern
## schickt `factory_place` und `factory_belt` durch [method GameSession.apply] wie der Bau-Modus.
## Die Geometrie nimmt Ports und Normalen aus [method FactoryNet.ports_of], Bänder gehen von
## dem Feld vor dem Ausgang zum Feld vor dem Eingang.

## Ketten-Teile: Annahme, Säge, Lager (senkrecht gestapelt, Ports stoßen aneinander).
const COLUMN_STEP: int = 2


## Setzt ein Teil per Befehl; gibt die Teil-ID zurück (−1, wenn abgelehnt) und den Grund in
## [param why] (Array mit einem String).
static func place(
	s: GameSession,
	type: String,
	cx: int,
	cz: int,
	rot: int = 0,
	recipe: String = "",
	why: Array[String] = []
) -> int:
	var r: CommandResult = s.apply(GameCommand.f3_place(type, cx, cz, rot, recipe))
	why.assign([r.reason])
	if not r.ok:
		return -1
	var p: FactoryMap.Part = s.state.works.map.part_at(cx, cz)
	return p.id if p != null else -1


## Verbindet den Ausgang [param a_port] von Teil [param a] mit dem Eingang [param b_port] von
## Teil [param b] durch Bänder; "" oder der Grund der Ablehnung.
static func link(
	s: GameSession, a: int, a_port: String, b: int, b_port: String, mk: int = 0
) -> String:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var w: FactoryWorks = s.state.works
	var po: FactoryNet.Port = _port(fd, w.map, a, a_port)
	var pi: FactoryNet.Port = _port(fd, w.map, b, b_port)
	if po == null or pi == null:
		return "no_port"
	if po.pos == pi.pos and po.normal == -pi.normal:
		return ""
	var start: Vector2i = SimModules.outside_cell(po)
	var goal: Vector2i = SimModules.outside_cell(pi)
	var d_in: int = FactoryCommands3.DIRS.find(po.normal)
	var d_out: int = FactoryCommands3.DIRS.find(-pi.normal)
	var last: String = "no_path"
	for corner: int in 2:
		var r: CommandResult = s.apply(
			GameCommand.f3_belt(start.x, start.y, goal.x, goal.y, corner, mk, 0, d_in, d_out)
		)
		if r.ok:
			return ""
		last = r.reason
	return last


static func _port(
	fd: DefsFactory3.Factory3Def, map: FactoryMap, id: int, name: String
) -> FactoryNet.Port:
	var p: FactoryMap.Part = map.part(id)
	if p == null:
		return null
	for port: FactoryNet.Port in FactoryNet.ports_of(fd, p):
		if port.name == name:
			return port
	return null


## Die Teile einer [method saw_line] (IDs, −1 bei Fehlschlag) und der Grund eines Fehlers.
class Line:
	extends RefCounted
	var intake: int = -1
	var saw: int = -1
	var store: int = -1
	var plant: int = -1
	var error: String = ""


## Annahme → Säge → Lager in einer Spalte ab Feld (cx, cz), dazu ein Holz-Kraftwerk, das mit den
## Spänen der Säge läuft (Seitenausgang über ein Band).
static func saw_line(s: GameSession, cx: int, cz: int) -> Line:
	var out: Line = Line.new()
	var why: Array[String] = []
	out.intake = place(s, "intake", cx, cz, 0, "", why)
	if out.intake < 0:
		out.error = "intake: " + why[0]
		return out
	out.saw = place(s, "sawmill", cx, cz + COLUMN_STEP, 0, "saw", why)
	if out.saw < 0:
		out.error = "saw: " + why[0]
		return out
	out.store = place(s, "storage_s", cx, cz + 2 * COLUMN_STEP, 0, "", why)
	if out.store < 0:
		out.error = "store: " + why[0]
		return out
	for rot: int in 4:
		for dx: int in [6, 8, 10]:
			var id: int = place(s, "power_wood", cx + dx, cz + COLUMN_STEP, rot, "", why)
			if id < 0:
				continue
			if link(s, out.saw, "out_side", id, "in") == "":
				out.plant = id
				return out
			s.apply(GameCommand.f3_remove(id))
	out.error = "plant: kein Anschluss"
	return out


## Heizt das Kraftwerk [param plant] an: Der Host legt einen Stamm von der Trage ein
## (`factory_insert`, E am Kraftwerk); danach brennen die Späne der Säge weiter. "" oder der Grund.
static func ignite(s: GameSession, plant: int) -> String:
	var w: FactoryWorks = s.state.works
	var part: FactoryMap.Part = w.map.part(plant)
	if part == null:
		return FactoryWorks.NOT_FOUND
	var host: PlayerState = s.state.host()
	host.logs.append(HandLogs.code(0, false))
	var c: Vector2i = FactoryMap.center_m(s.defs.factory3.part(part.type), part)
	var at: Vector2 = FactoryWorks.to_world(Vector2(c))
	s.apply(GameCommand.teleport(at.x - 3.0, at.y, 0.0))
	return s.apply(GameCommand.factory_insert(plant, 1)).reason


## Paket B: erste Kette OHNE Heizwerk (Annahme → Säge → Lager, Ports stoßen aneinander); die Säge
## läuft im Handbetrieb. [member Line.plant] bleibt −1.
static func basic_line(s: GameSession, cx: int, cz: int) -> Line:
	var out: Line = Line.new()
	var why: Array[String] = []
	out.intake = place(s, "intake", cx, cz, 0, "", why)
	if out.intake < 0:
		out.error = "intake: " + why[0]
		return out
	out.saw = place(s, "sawmill", cx, cz + COLUMN_STEP, 0, "saw", why)
	if out.saw < 0:
		out.error = "saw: " + why[0]
		return out
	out.store = place(s, "storage_s", cx, cz + 2 * COLUMN_STEP, 0, "", why)
	if out.store < 0:
		out.error = "store: " + why[0]
	return out


## Paket K1: setzt hinter das Lager [param store] eine Verkaufsstelle und verbindet beide mit einem
## Band. Gibt die Teil-ID zurück (−1 ohne Platz oder Anschluss).
static func add_sell_point(s: GameSession, store: int) -> int:
	var w: FactoryWorks = s.state.works
	var from: FactoryMap.Part = w.map.part(store)
	if from == null:
		return -1
	for dz: int in [COLUMN_STEP + 2, COLUMN_STEP + 3, COLUMN_STEP + 4]:
		for dx: int in [0, 1, -1]:
			var id: int = place(s, "sell_point", from.cx + dx, from.cz + dz)
			if id < 0:
				continue
			if link(s, store, "out_main", id, "in") == "":
				return id
			s.apply(GameCommand.f3_remove(id))
	return -1


## Paket B: legt [param n] Stämme von der Trage des Gastgebers in Teil [param id] (Annahme,
## Maschine, Band, Kraftwerk) ein, wie E es im Spiel tut (`factory_insert`, einzeln wie beim
## Halten von E). "" oder der Grund der Ablehnung.
static func feed(s: GameSession, id: int, n: int) -> String:
	var w: FactoryWorks = s.state.works
	var part: FactoryMap.Part = w.map.part(id)
	if part == null:
		return FactoryWorks.NOT_FOUND
	var host: PlayerState = s.state.host()
	for i: int in n:
		host.logs.append(HandLogs.code(0, false))
	var c: Vector2i = FactoryMap.center_m(s.defs.factory3.part(part.type), part)
	var at: Vector2 = FactoryWorks.to_world(Vector2(c))
	s.apply(GameCommand.teleport(at.x - 3.0, at.y, 0.0))
	var last: String = ""
	for i: int in n:
		last = s.apply(GameCommand.factory_insert(id, 1)).reason
		if last != "":
			break
	return last
