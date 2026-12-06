class_name Interaction
extends RefCounted
## Interaktion per Blick und Taste (Playtest-Runde 2, Paket A, Teil 3; User-Feedback 2026-11-30:
## „Kontext-Buttons beim Anschauen, Übergabe statt Verschwinden“). Reine Logik ohne Nodes.
##
## Die Welt sucht entlang des Blickstrahls Kandidaten ([Target]: Baum, Umweltprüfer, Hand-Polter,
## Händlerstand, eigenes Fahrzeug, Werks-Maschine, Gebäude) und misst den Abstand auf dem
## Strahl ([method ray_box], [method ray_sphere]). [method nearest] nimmt den nächsten Treffer,
## [method resolve] macht daraus den Tasten-Hinweis neben dem Fadenkreuz ([Prompt]: „Linksklick –
## Fällen“, „E – Aus dem Polter nehmen“, „E – Stämme verkaufen (3 × … $)“, „E – Einsteigen“,
## „E – Umladen“) und [method command] den Befehl für [method GameSession.apply]. Halten von E
## nimmt weitere Stämme aus dem Polter ([method hold_command]). Einsteigen ist kein
## Spielstand-Befehl allein (die Welt baut dabei das Fahrzeug auf); es läuft weiter über die
## Fuhrpark-Steuerung.

enum Kind {
	NONE,
	TREE,
	INSPECTOR,
	LOG,
	TRADER,
	VEHICLE,
	MACHINE,
	BUILDING,
	GYM_DEVICE,
	SHOP,
	WORKS_PART,
	INCIDENT,
	## Feste Station der Basis (Kartentisch, Werkzeugstand, Teleporter; Paket B9).
	BASE_STATION,
	## Hand-Station der Basis (gekauft) und ihr Richtplatz (Paket B10).
	HAND_STATION,
	HAND_SPOT,
	## Annahmestelle der Welt (Paket B11): Ziel-ID = Annahme-ID.
	INTAKE,
}
enum Action {
	NONE,
	FELL,
	BRIBE,
	PICKUP,
	CARRY_FULL,
	SELL,
	TRADER_EMPTY,
	LOAD_TRUCK,
	BOARD,
	INFO,
	GYM_USE,
	SHOP_OPEN,
	WORKS_TAKE,
	CLEAR,
	## Fabrik-Umbau Paket B: Stämme (bzw. Waren) der Trage ins Werksteil legen.
	WORKS_INSERT,
	## Kartentisch in der Basis öffnen (Paket B9).
	MAP_OPEN,
	## Hand-Station: arbeiten (E), kaufen (E am Richtplatz), umrüsten (F; Paket B10).
	HAND_WORK,
	HAND_BUY,
	HAND_UPGRADE,
	## Paket B11: Trage an der Annahmestelle abgeben (E) bzw. roh verkaufen (F, nur alt_action).
	INTAKE_HAND_IN,
	INTAKE_SELL,
	## Kasino in der Basis: am Tisch spielen (E), die Kasino-Tür freischalten (E, Preis).
	CASINO_PLAY,
	ROOM_UNLOCK,
	## Sicherungskasten im Start-Raum: Leuchtmittel tauschen (E, Preis; [BaseLight]).
	BULB_SWAP,
}

## Tasten-Kappen ([KeyHint] übersetzt "LMB").
const CAP_LMB: String = "LMB"
const CAP_E: String = "E"
const CAP_F: String = "F"
## Reichweite der Taste E auf dem Blickstrahl ab Auge (m): Polter, Händlerstand, Fahrzeug; dazu,
## wie weit Namen von Maschinen und Gebäuden noch angezeigt werden.
const REACH_LOG: float = 3.6
const REACH_TRADER: float = 6.0
const REACH_VEHICLE: float = 5.5
const REACH_INFO: float = 9.0
## Werksteile, in die E Stämme von der Trage einlegt (Paket B).
const INSERT_KINDS: PackedStringArray = [
	DefsFactory3.KIND_INTAKE,
	DefsFactory3.KIND_PLANT,
	DefsFactory3.KIND_MACHINE,
	DefsFactory3.KIND_BELT
]
## Teile je E-Druck aus einem Lager des Werks.
const WORKS_TAKE_QTY: int = 5
## Ein Hand-Polter gilt für den Blick als Kugel: Mitte so hoch über dem Boden, Radius (m).
const LOG_LIFT: float = 0.5
const LOG_RADIUS: float = 1.3
## Gym-Geräte (E am Gerät): so weit darf der Blick reichen (m).
const REACH_GYM: float = 3.2
## Halten von E: erster Wiederholschritt nach, dann alle (s).
const HOLD_DELAY_S: float = 0.35
const HOLD_PERIOD_S: float = 0.2

## Gebäude-Knoten → Übersetzungs-Key des Namens (Ziffern am Ende zählen nicht).
const BUILDING_KEYS: Dictionary[String, String] = {
	"Watchtower": "BLD_WATCHTOWER",
	"Admin": "BLD_ADMIN",
	"Canteen": "BLD_CANTEEN",
	"Trader": "BLD_TOWN_TRADER",
	"GasStation": "BLD_GAS_STATION",
	"House": "BLD_HOUSE",
	"WaterTower": "BLD_WATER_TOWER",
	"Billboard": "BLD_BILLBOARD",
	"Gym": "BLD_GYM",
}


## Ein Kandidat auf dem Blickstrahl.
class Target:
	extends RefCounted
	var kind: Kind = Kind.NONE
	## Fahrzeug-Modell, Bauteil-Typ, Gebäude-Knoten oder Polter-ID (als Text).
	var id: String = ""
	## Name-Key (Fahrzeug, Maschine, Gebäude).
	var name_key: String = ""
	## Abstand auf dem Blickstrahl (m).
	var distance: float = INF
	## Ort (Weltmeter x, z), z. B. der angeschaute Polter.
	var at: Vector2 = Vector2.ZERO
	## Zustands-Key einer Maschine ("" = keiner).
	var status_key: String = ""
	## Ware, die E aus dem Lager nimmt (Kind WORKS_PART; "" = keine).
	var good: String = ""

	static func of(p_kind: Kind, p_distance: float, p_at: Vector2 = Vector2.ZERO) -> Target:
		var t: Target = Target.new()
		t.kind = p_kind
		t.distance = p_distance
		t.at = p_at
		return t

	func is_none() -> bool:
		return kind == Kind.NONE


## Der Hinweis neben dem Fadenkreuz.
class Prompt:
	extends RefCounted
	var action: Action = Action.NONE
	## Tasten-Kappe ("" = keine, reiner Name).
	var cap: String = ""
	## Text-Key; Platzhalter je nach Aktion: Name, Zahl, Betrag.
	var key: String = ""
	var name_key: String = ""
	var status_key: String = ""
	var count: int = 0
	var capacity: int = 0
	## Erlös in $ (Verkauf).
	var money: float = 0.0
	## Weitere Stämme, die Halten von E noch aufhebt (0 = keine Zeile).
	var more: int = 0
	## Verkauf: davon Waren der Trage (Bretter usw.; [member count] zählt Stämme und Waren).
	var goods: int = 0
	## Zweite Aktion auf der Taste F (Lager: Waren einlegen; NONE = keine), ihr Text-Key und
	## die Zahl der Waren.
	var alt_action: Action = Action.NONE
	var alt_key: String = ""
	var alt_count: int = 0

	func is_empty() -> bool:
		return action == Action.NONE

	## true, wenn die Taste E etwas tut.
	func uses_e() -> bool:
		return cap == CAP_E

	func same_as(o: Prompt) -> bool:
		return (
			o != null
			and o.action == action
			and o.key == key
			and o.name_key == name_key
			and o.status_key == status_key
			and o.count == count
			and o.capacity == capacity
			and is_equal_approx(o.money, money)
			and o.more == more
			and o.goods == goods
			and o.alt_action == alt_action
			and o.alt_key == alt_key
			and o.alt_count == alt_count
		)


## Abstand auf dem Strahl ([param from], Richtung [param dir], normiert) bis zur Kugel um
## [param center] mit Radius [param r]; −1 ohne Treffer. Steht der Ursprung in der Kugel: 0.
static func ray_sphere(from: Vector3, dir: Vector3, center: Vector3, r: float) -> float:
	var oc: Vector3 = from - center
	var b: float = oc.dot(dir)
	var c: float = oc.length_squared() - r * r
	if c <= 0.0:
		return 0.0
	var disc: float = b * b - c
	if b > 0.0 or disc < 0.0:
		return -1.0
	return -b - sqrt(disc)


## Abstand auf dem Strahl bis zum Quader um die Hochachse: Mitte der Grundfläche [param center]
## (x, z; y = Unterkante), halbe Ausdehnung [param half] (x, Höhe, z), Drehung [param yaw] (rad,
## wie `rotation.y`). −1 ohne Treffer, 0 im Quader.
static func ray_box(
	from: Vector3, dir: Vector3, center: Vector3, half: Vector3, yaw: float
) -> float:
	# In das Quader-System drehen (Drehung um −yaw).
	var rel: Vector3 = (from - center).rotated(Vector3.UP, -yaw)
	var d: Vector3 = dir.rotated(Vector3.UP, -yaw)
	var lo: Vector3 = Vector3(-half.x, 0.0, -half.z)
	var hi: Vector3 = Vector3(half.x, half.y * 2.0, half.z)
	var t0: float = -INF
	var t1: float = INF
	for k: int in 3:
		if absf(d[k]) < 1e-9:
			if rel[k] < lo[k] or rel[k] > hi[k]:
				return -1.0
			continue
		var a: float = (lo[k] - rel[k]) / d[k]
		var b: float = (hi[k] - rel[k]) / d[k]
		t0 = maxf(t0, minf(a, b))
		t1 = minf(t1, maxf(a, b))
	if t1 < maxf(t0, 0.0):
		return -1.0
	return maxf(t0, 0.0)


## Nächster Kandidat (kleinster Abstand auf dem Strahl); ein leerer, wenn es keinen gibt.
static func nearest(cands: Array[Target]) -> Target:
	var best: Target = Target.new()
	for t: Target in cands:
		if t != null and not t.is_none() and t.distance >= 0.0 and t.distance < best.distance:
			best = t
	return best


## Name-Key eines Gebäude-Knotens ("" = unbekannt).
static func building_key(node_name: String) -> String:
	var base: String = node_name
	while base.length() > 0 and base.right(1).is_valid_int():
		base = base.left(base.length() - 1)
	if base.begins_with("House"):
		base = "House"
	return BUILDING_KEYS.get(base, "")


## Horizontale Reichweite (m) vom Spieler bis zu einem Polter, aus dem E nehmen darf (etwas enger
## als die Prüfung im Befehl, damit kein Befehl scheitert).
static func log_reach(defs: Defs) -> float:
	return LogCommands.pile_reach(defs) + HandLogs.SLACK_M * 0.5


## Der Hinweis zum Kandidaten [param t] für Spieler [param p] (zu Fuß; im Fahrzeug gibt es keinen,
## dort gelten die Fahrzeug-Hinweise). [param near_vehicle] = Fahrzeug-Modell in Reichweite zum
## Einsteigen (Ersatz, wenn nichts mit E angeschaut wird; "" = keins).
static func resolve(
	defs: Defs,
	eco: Economy,
	conc: Concession,
	state: GameState,
	p: PlayerState,
	t: Target,
	near_vehicle: String = ""
) -> Prompt:
	var out: Prompt = Prompt.new()
	if p == null or p.vehicle != "":
		return out
	var h: DefsHandLogs.HandLogsDef = defs.hand_logs
	match t.kind:
		Kind.TREE:
			return _with(out, Action.FELL, CAP_LMB, "INTERACT_FELL")
		Kind.INSPECTOR:
			return _with(out, Action.BRIBE, CAP_LMB, "INTERACT_BRIBE")
		Kind.LOG:
			if not h.enabled:
				return out
			var m: Economy.Modifiers = eco.modifiers(state)
			var cap: int = HandLogCommands.capacity(defs, m, state, p)
			out.capacity = cap
			out.count = p.logs.size()
			if p.logs.size() >= cap:
				return _with(out, Action.CARRY_FULL, "", "INTERACT_CARRY_FULL")
			var in_pile: int = LogCommands.pile_size(state.progress.piles, int(t.id))
			out.more = clampi(mini(in_pile, cap - p.logs.size()) - 1, 0, 99)
			return _with(out, Action.PICKUP, CAP_E, "INTERACT_PILE_TAKE")
		Kind.TRADER:
			var pay: HandLogs.Payout = HandLogCommands.sale_preview(defs, eco, conc, state, p)
			out.name_key = "TRADER_NAME"
			if pay == null or pay.count + pay.goods == 0:
				return _with(out, Action.TRADER_EMPTY, "", "INTERACT_TRADER_EMPTY")
			out.count = pay.count + pay.goods
			out.goods = pay.goods
			out.money = pay.money + pay.goods_money
			var sell_key: String = "INTERACT_SELL"
			if pay.goods > 0:
				sell_key = "INTERACT_SELL_ALL" if pay.count > 0 else "INTERACT_SELL_GOODS"
			return _with(out, Action.SELL, CAP_E, sell_key)
		Kind.VEHICLE:
			return _vehicle(defs, state, p, t.id, out)
		Kind.GYM_DEVICE:
			return _gym_device(defs, state, p, t, out)
		Kind.SHOP:
			# Laden bzw. Mobiler Verkaufsstand: E nur in Kundennähe, sonst der Name.
			out.name_key = t.name_key
			var access: ShopAccess.Mode = ShopAccess.mode(defs, state, p)
			if access == ShopAccess.Mode.COUNTER or access == ShopAccess.Mode.STAND:
				return _with(out, Action.SHOP_OPEN, CAP_E, "INTERACT_SHOP")
			return _with(out, Action.INFO, "", "INTERACT_NAME")
		Kind.BASE_STATION:
			return _base_station(defs, state, p, t, out)
		Kind.HAND_STATION, Kind.HAND_SPOT:
			return HandInteract.prompt(defs, state, p, t, out)
		Kind.WORKS_PART:
			return _works_part(defs, eco, state, p, t, out)
		Kind.INCIDENT:
			return _incident(defs, state, p, t, out)
		Kind.INTAKE:
			return _intake(defs, eco, conc, state, p, t, out)
		Kind.MACHINE, Kind.BUILDING:
			if t.name_key == "":
				return out
			out.name_key = t.name_key
			out.status_key = t.status_key
			return _with(
				out, Action.INFO, "", "INTERACT_STATUS" if t.status_key != "" else "INTERACT_NAME"
			)
	if near_vehicle != "":
		return _vehicle(defs, state, p, near_vehicle, out)
	return out


## Befehl der Taste E zum Hinweis [param pr] auf [param t] (leer, wenn E keinen Spielstand-Befehl
## auslöst, z. B. Einsteigen).
static func command(pr: Prompt, t: Target) -> Dictionary:
	if pr == null:
		return {}
	match pr.action:
		Action.PICKUP:
			return GameCommand.pile_take(int(t.id) if t.id.is_valid_int() else -1, 1)
		Action.SELL:
			# Mit Waren auf der Trage verkauft der Befehl alles (Stämme und Waren).
			if pr.goods > 0:
				return GameCommand.shop_sell()
			return GameCommand.hand_drop(HandLogs.WHERE_TRADER)
		Action.LOAD_TRUCK:
			return GameCommand.hand_drop(HandLogs.WHERE_TRUCK)
		Action.GYM_USE:
			return GameCommand.gym(t.id, true)
		Action.HAND_BUY:
			return HandInteract.buy_command(t)
		Action.WORKS_TAKE:
			return GameCommand.factory_take(int(t.id), t.good, WORKS_TAKE_QTY)
		Action.WORKS_INSERT:
			return GameCommand.factory_insert(int(t.id), 1)
		Action.CLEAR:
			return GameCommand.incident_clear(int(t.id))
		Action.INTAKE_HAND_IN:
			return GameCommand.intake_hand_in(int(t.id) if t.id.is_valid_int() else 0)
	return {}


## Halten von E: nächster Stamm aus dem nächsten Polter (einer je Schritt) oder leer, wenn die
## Trage voll ist bzw. kein Polter mehr in Reichweite liegt.
static func hold_command(defs: Defs, eco: Economy, state: GameState, p: PlayerState) -> Dictionary:
	if not defs.hand_logs.enabled or p == null or p.vehicle != "":
		return {}
	var m: Economy.Modifiers = eco.modifiers(state)
	if p.logs.size() >= HandLogCommands.capacity(defs, m, state, p):
		return {}
	var at: Vector2 = Vector2(p.x, p.z)
	if LogCommands.nearest_pile(state.progress.piles, at, log_reach(defs)) < 0:
		return {}
	return GameCommand.pile_take(-1, 1)


## Bauteil des Werks (F3): Name; in Reichweite mit Stämmen auf der Trage „E – Stämme einlegen“
## (Annahme, Maschine, Band, Kraftwerk). Lager und Station (User 2026-12-04): E nimmt Ware heraus
## („E – Entnehmen“, Halten nimmt weiter), F legt die Waren der Trage ein; die Verkaufsstelle
## kennt nur F („F – Waren verkaufen“).
static func _works_part(
	defs: Defs, eco: Economy, state: GameState, p: PlayerState, t: Target, out: Prompt
) -> Prompt:
	if t.name_key == "":
		return out
	out.name_key = t.name_key
	var w: FactoryWorks = state.works
	var part: FactoryMap.Part = w.map.part(int(t.id)) if w != null and t.id.is_valid_int() else null
	var pd: DefsFactory3.PartDef = defs.factory3.part(part.type) if part != null else null
	if pd == null:
		return _with(out, Action.INFO, "", "INTERACT_NAME")
	var is_store: bool = (
		pd.kind == DefsFactory3.KIND_STORAGE or pd.kind == DefsFactory3.KIND_STATION
	)
	if pd.tube_fed:
		return _chute(defs, eco, state, p, part, pd, out)
	if not is_store:
		if can_insert(pd, part, p):
			out.count = p.logs.size()
			out.more = clampi(out.count - 1, 0, 99)
			return _with(out, Action.WORKS_INSERT, CAP_E, "INTERACT_INSERT")
		if pd.kind == DefsFactory3.KIND_INTAKE:
			# Ohne Stämme in der Hand: Füllstand und der Weg, Stämme hineinzubringen.
			out.count = w.sim.part_contents(part.id).get("log", 0) as int
			out.capacity = pd.buffer
			return _with(out, Action.INFO, "", "INTERACT_INTAKE_STATUS")
		return _with(out, Action.INFO, "", "INTERACT_NAME")
	if can_insert(pd, part, p):
		out.alt_action = Action.WORKS_INSERT
		out.alt_key = "INTERACT_SELL_POINT_ALT" if pd.is_sell_point() else "INTERACT_INSERT_ALT"
		out.alt_count = FactoryCarry.count(p)
	if t.good != "" and FactoryCarry.near(part, pd, p) and p != null and p.vehicle == "":
		var room: int = (
			HandLogCommands.capacity(defs, eco.modifiers(state), state, p)
			- p.logs.size()
			- FactoryCarry.count(p)
		)
		if room <= 0:
			out.count = p.logs.size() + FactoryCarry.count(p)
			out.capacity = out.count
			return _with(out, Action.CARRY_FULL, "", "INTERACT_CARRY_FULL")
		out.status_key = BuildText.item_key(t.good)
		return _with(out, Action.WORKS_TAKE, CAP_E, "INTERACT_TAKE")
	return _with(out, Action.INFO, "", "INTERACT_NAME")


## Befehl der Taste F zum Hinweis [param pr] auf [param t] (leer ohne zweite Aktion).
static func alt_command(pr: Prompt, t: Target) -> Dictionary:
	if pr != null and pr.alt_action == Action.WORKS_INSERT and t.id.is_valid_int():
		return GameCommand.factory_insert(int(t.id), 1)
	if pr != null and pr.alt_action == Action.HAND_UPGRADE:
		return GameCommand.station_upgrade(t.id)
	if pr != null and pr.alt_action == Action.INTAKE_SELL:
		return GameCommand.intake_sell(int(t.id) if t.id.is_valid_int() else 0)
	return {}


## Kann der Spieler [param p] am Teil [param part] (Def [param pd]) etwas einlegen: Stämme an
## Annahme, Maschine, Band und Kraftwerk, Waren an Lager und Station; zu Fuß und in Reichweite
## ([constant FactoryCommands3.INSERT_REACH_M]).
static func can_insert(pd: DefsFactory3.PartDef, part: FactoryMap.Part, p: PlayerState) -> bool:
	if p == null or p.vehicle != "":
		return false
	if pd.kind == DefsFactory3.KIND_STORAGE or pd.kind == DefsFactory3.KIND_STATION:
		if p.goods.is_empty():
			return false
	elif INSERT_KINDS.has(pd.kind):
		if p.logs.is_empty():
			return false
	else:
		return false
	var c: Vector2i = FactoryMap.center_m(pd, part)
	var at: Vector2 = FactoryWorks.to_world(Vector2(float(c.x), float(c.y)))
	var edge: float = float(maxi(pd.size.x, pd.size.y)) * DefsFactory3.CELL_M * 0.5
	return at.distance_to(Vector2(p.x, p.z)) <= edge + FactoryCommands3.INSERT_REACH_M


## Annahmestelle der Welt: mit Stämmen auf der Trage in Reichweite „E – Abgeben“ (Röhre, Überlauf
## roh) und „F – Rohverkauf“ (Wert mal raw_factor, sofort), sonst nur der Name.
static func _intake(
	defs: Defs,
	eco: Economy,
	conc: Concession,
	state: GameState,
	p: PlayerState,
	t: Target,
	out: Prompt
) -> Prompt:
	out.name_key = "INTAKE_NAME"
	var id: int = int(t.id) if t.id.is_valid_int() else -1
	var near: bool = (
		WorldIntakes.position(defs, state, id).distance_to(Vector2(p.x, p.z))
		<= IntakeCommands.REACH_M - 1.0
	)
	if p.logs.is_empty() or not near or not defs.tube.enabled:
		return _with(out, Action.INFO, "", "INTERACT_INTAKE_INFO")
	out.count = p.logs.size()
	var unit: float = HandLogCommands.unit(eco, conc, state, eco.modifiers(state))
	out.money = IntakeCommands.raw_money(defs, conc, p, unit)
	out.alt_action = Action.INTAKE_SELL
	out.alt_key = "INTERACT_INTAKE_RAW_ALT"
	out.alt_count = out.count
	return _with(out, Action.INTAKE_HAND_IN, CAP_E, "INTERACT_INTAKE_HAND_IN")


## Störung (Gegenwind): in Reichweite „E – Beheben“ (Text je Art), sonst nur der Name.
static func _incident(
	defs: Defs, state: GameState, p: PlayerState, t: Target, out: Prompt
) -> Prompt:
	var n: IncidentState.Incident = (
		state.incidents.get_incident(int(t.id)) if t.id.is_valid_int() else null
	)
	var kd: DefsIncidents.KindDef = defs.incidents.kind(n.kind) if n != null else null
	if kd == null:
		return out
	out.name_key = kd.name_key
	var reach: float = defs.incidents.reach_m + float(n.r_cm) * 0.01
	if kd.is_clearable() and Vector2(p.x, p.z).distance_to(n.at_m()) <= reach - 0.2:
		out.count = n.hits
		return _with(out, Action.CLEAR, CAP_E, kd.prompt_key)
	return _with(out, Action.INFO, "", "INTERACT_NAME")


## Gym-Gerät: „E – Trainieren: …“, sonst der Name mit dem Grund (Abo fehlt, belegt, erschöpft).
static func _gym_device(
	defs: Defs, state: GameState, p: PlayerState, t: Target, out: Prompt
) -> Prompt:
	var g: DefsProgress.GymDef = defs.progress.gym_device(t.id)
	if g == null:
		return out
	out.name_key = g.name_key
	out.status_key = gym_status_key(defs, state, p, t.id)
	if out.status_key != "":
		return _with(out, Action.INFO, "", "INTERACT_STATUS")
	return _with(out, Action.GYM_USE, CAP_E, "INTERACT_GYM")


## Feste Station der Basis (Paket B9): Kartentisch (E öffnet die Karte), Werkzeugstand (E öffnet
## den Laden, in Reichweite), Teleporter (nur Name und Reiseziel).
static func _base_station(
	defs: Defs, state: GameState, p: PlayerState, t: Target, out: Prompt
) -> Prompt:
	out.name_key = t.name_key
	out.status_key = t.status_key
	match t.id:
		BaseLayout.MAP_TABLE:
			if BaseLayout.near(defs.base, BaseLayout.MAP_TABLE, Vector2(p.x, p.z)):
				return _with(out, Action.MAP_OPEN, CAP_E, "INTERACT_MAP_TABLE")
		BaseLayout.TOOL_STAND:
			if ShopAccess.mode(defs, state, p) == ShopAccess.Mode.COUNTER:
				return _with(out, Action.SHOP_OPEN, CAP_E, "INTERACT_SHOP")
	if t.id == BaseLight.FUSE_BOX:
		if BaseLight.owned(state):
			out.status_key = "BASE_FUSE_STATUS_DONE"
		elif BaseLight.near(defs.base, Vector2(p.x, p.z)):
			out.money = BaseLight.price(defs)
			return _with(out, Action.BULB_SWAP, CAP_E, "INTERACT_BULB_SWAP")
	elif CasinoLayout.TABLES.has(t.id):
		if CasinoLayout.near_table(defs.base, t.id, Vector2(p.x, p.z)):
			return _with(out, Action.CASINO_PLAY, CAP_E, "INTERACT_CASINO_PLAY")
	else:
		# Geschlossene Raumtür (alle Räume): E schaltet den Raum dahinter frei.
		var door: DefsBase.DoorDef = RoomDoors.find(defs.base, t.id)
		var room: DefsBase.RoomDef = (
			RoomDoors.closed_room(defs.base, state, door) if door != null else null
		)
		if room != null and RoomDoors.near(defs.base, door, Vector2(p.x, p.z)):
			out.name_key = room.name_key
			out.money = room.price
			return _with(out, Action.ROOM_UNLOCK, CAP_E, "INTERACT_ROOM_UNLOCK")
	return _with(
		out, Action.INFO, "", "INTERACT_STATUS" if out.status_key != "" else "INTERACT_NAME"
	)


## Schacht der Basis: E holt Stämme aus Röhre und Schacht, sonst Name und Vorrat. Mit Stämmen in
## der Hand gilt das Einlegen wie an jeder Annahme.
static func _chute(
	defs: Defs,
	eco: Economy,
	state: GameState,
	p: PlayerState,
	part: FactoryMap.Part,
	pd: DefsFactory3.PartDef,
	out: Prompt
) -> Prompt:
	var have: int = ChuteTake.stock(defs, state)
	out.count = have
	if have > 0 and FactoryCarry.near(part, pd, p) and p != null and p.vehicle == "":
		var room: int = (
			HandLogCommands.capacity(defs, eco.modifiers(state), state, p)
			- p.logs.size()
			- FactoryCarry.count(p)
		)
		if room <= 0:
			out.capacity = p.logs.size() + FactoryCarry.count(p)
			out.count = out.capacity
			return _with(out, Action.CARRY_FULL, "", "INTERACT_CARRY_FULL")
		out.status_key = BuildText.item_key("log")
		return _with(out, Action.WORKS_TAKE, CAP_E, "INTERACT_TAKE")
	out.status_key = "CHUTE_STATUS_EMPTY" if have <= 0 else "CHUTE_STATUS_FAR"
	return _with(out, Action.INFO, "", "INTERACT_STATUS")


## Zustands-Key, warum Gerät [param device] für [param p] gerade nicht geht ("" = frei).
static func gym_status_key(defs: Defs, state: GameState, p: PlayerState, device: String) -> String:
	if Character.base_mods(defs, state, p).f(DefsProgress.FX_GYM_ACCESS) <= 0.0:
		return "GYM_STATUS_NO_PASS"
	for other: PlayerState in state.players.values():
		if other != p and other.gym == device:
			return "GYM_STATUS_BUSY"
	return ""


static func _vehicle(
	defs: Defs, state: GameState, p: PlayerState, id: String, out: Prompt
) -> Prompt:
	var v: DefsVehicles.VehicleDef = defs.get_vehicle(id)
	if v == null or not Fleet.owns(state, id):
		return out
	out.name_key = v.name_key
	var h: DefsHandLogs.HandLogsDef = defs.hand_logs
	if h.enabled and id == h.truck_model and not p.logs.is_empty():
		var room: int = h.truck_bed - p.truck_logs.size()
		var truck: VehicleInstance = Fleet.instance_of(state, p.id, id)
		var reach: float = h.truck_radius + HandLogs.SLACK_M * 0.5
		if (
			room > 0
			and truck != null
			and Vector2(truck.x, truck.z).distance_to(Vector2(p.x, p.z)) <= reach
		):
			out.count = mini(room, p.logs.size())
			return _with(out, Action.LOAD_TRUCK, CAP_E, "INTERACT_LOAD_TRUCK")
	return _with(out, Action.BOARD, CAP_E, "INTERACT_BOARD")


static func _with(out: Prompt, action: Action, cap: String, key: String) -> Prompt:
	out.action = action
	out.cap = cap
	out.key = key
	return out
