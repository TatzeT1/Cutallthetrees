class_name GameCommand
extends RefCounted
## Spieleraktionen als serialisierbare Befehle (M5.6 Koop-Fundament, `docs/MULTIPLAYER.md`
## Regel R2). Ein Befehl ist ein flaches, JSON-taugliches Dictionary:
## [codeblock]
## {"type": "strike", "player": "p-host", "seq": 17, "tick": 1840, "args": {"gx": 3, "gz": -9}}
## [/codeblock]
## Keine Node-Referenzen, keine Callables, keine lokalen (ursprungsrelativen) Koordinaten.
## Bäume heißen über ihre Zelle (gx, gz), Fahrzeuge über ihre Instanz-ID, Orte sind Weltmeter.
## Angewendet wird ausschließlich über [method GameSession.apply]; die Welt und das UI schicken
## Befehle an `GameManager.submit()`. Die statischen Hilfen hier bauen die Befehle; `player`,
## `seq` und `tick` setzt der Absender (GameManager).

## Befehlstypen.
const STRIKE: String = "strike"
const CLICK: String = "click"
## Hand-Fällen als Minigame ([HandFellCommand]): `gx`, `gz` (Baum), `dir` (Richtung, Grad),
## `outcome` (`clean`, `rough`, `snap`), `quality` (0..1), `secs` (Dauer), `quick` (Schnellfällen).
const FELL: String = "fell"
const OVERCLOCK: String = "overclock"
const BRIBE: String = "bribe_inspector"
const PAY_RESISTANCE: String = "pay_resistance"
const BUY_NODE: String = "buy_node"
## Fabrik-Umbau Paket C: Einheiten einer Produzentenstufe entlassen (Abfindung 50 %): `id`
## (Produzenten-ID), `n` (Stückzahl).
const PRODUCER_DISMISS: String = "producer_dismiss"
const BODY: String = "body"
const TELEPORT: String = "teleport"
const BOARD: String = "vehicle_board"
const LEAVE: String = "vehicle_leave"
const PLACE: String = "vehicle_place"
const JOIN: String = "join"
const DEBUG: String = "debug"
## Werk (M5.7 Holzwirtschaft Teil 1, `docs/HOLZWIRTSCHAFT.md` 9.2): Bauteil setzen, abreißen,
## Bänder ziehen, Rezept/Schichtmodell einstellen, Musterwerk setzen. Felder sind ganzzahlig.
const FACTORY_PLACE: String = "factory_place"
const FACTORY_REMOVE: String = "factory_remove"
const FACTORY_BELT: String = "factory_belt"
const FACTORY_CONFIG: String = "factory_config"
## Fabrik F3 (M5.9 Paket D, `docs/HOLZWIRTSCHAFT.md` 9.5): Stamm bzw. Waren einlegen, Waren aus dem
## Lager nehmen, Lkw-Route einer Verladestation. `factory_place|belt|remove|config` tragen dort
## Weltfeld-Argumente (`cx`, `cz`, `lvl`, ...) statt der Zellen des alten Werks.
const FACTORY_INSERT: String = "factory_insert"
const FACTORY_TAKE: String = "factory_take"
const STATION_ROUTE: String = "station_route"
## Bau-Modus (M5.9 Paket F, `docs/HOLZWIRTSCHAFT.md` 7, 9.5): Reihe (Zoop), Blaupause speichern
## bzw. einsetzen, letzten Bau-Befehl rückgängig machen. Gebaut wird mit `factory_place|belt|row|
## remove` über [FactoryBuildCmds] (Rampen, Lifte, Brücken, Fundamente inklusive).
const FACTORY_ROW: String = "factory_row"
const BLUEPRINT_SAVE: String = "blueprint_save"
const BLUEPRINT_PASTE: String = "blueprint_paste"
const FACTORY_UNDO: String = "factory_undo"
## Planieren (M5.11 Teil 3, [FactoryPadCmds]): Rechteck aufschütten.
const TERRAIN_LEVEL: String = "terrain_level"
## Fläche räumen (Stümpfe und Gras weg, [FactoryClearing]).
const TERRAIN_CLEAR: String = "terrain_clear"
const FACTORY_TYPES: PackedStringArray = [
	FACTORY_PLACE,
	FACTORY_REMOVE,
	FACTORY_BELT,
	FACTORY_ROW,
	BLUEPRINT_SAVE,
	BLUEPRINT_PASTE,
	FACTORY_UNDO,
	TERRAIN_LEVEL,
	TERRAIN_CLEAR,
	FACTORY_CONFIG,
	FACTORY_INSERT,
	FACTORY_TAKE,
	STATION_ROUTE,
]
## Argumente der Werks-Befehle, die keine Feldkoordinaten sind (Teil-ID, Menge, Zahl der Wagen).
const FACTORY_NON_CELL: PackedStringArray = ["id", "qty", "trucks", "count"]
## Handholz (M5.7 Teil 2, [HandLogs]): Stämme beim Händler abgeben (`where` = trader) bzw. auf die
## Pritsche des eigenen Pick-ups umladen (truck). Der Ort ist die zuletzt gemeldete Körper- bzw.
## Fahrzeuglage des Spielers.
const HAND_DROP: String = "hand_drop"
## Polter (M5.8 B2, [LogCommands]): Stämme aus einem Hand-Polter nehmen bzw. dort ablegen.
const PILE_TAKE: String = "pile_take"
const PILE_PUT: String = "pile_put"
## Fortschritt (M5.8 Teil B1, `docs/FORTSCHRITT.md` 9.2): Händler-Kauf, Verkauf der Ladung am
## Händler, Verbrauchsgut einnehmen, Gym-Gerät benutzen bzw. verlassen.
const SHOP_BUY: String = "shop_buy"
const SHOP_SELL: String = "shop_sell"
const CONSUME: String = "consume"
const GYM: String = "gym"
## Ergebnis einer Gym-Minigame-Runde: `device`, `grades` (Treffer-Güten 0 bis 2, höchstens
## [constant GymTraining.MAX_GRADES]); der Core rechnet Wertung und XP.
const GYM_RESULT: String = "gym_result"
## Schnellleiste belegen (Playtest W6, [HotbarSlots]): `slot` (0 bis 9) und `key` (Bauteil-Typ,
## `item:<id>` oder leer = Platz leeren).
const HOTBAR_SET: String = "hotbar_set"
## Gekauftes Werkzeug aktiv schalten ([ToolKit], Werkzeug-Rad): `tool` (Werkzeug-ID).
const TOOL_EQUIP: String = "tool_equip"
## Mobilen Verkaufsstand aufstellen (M5.10 B3, [ShopAccess]): x, z in Weltmetern.
const PLACE_STAND: String = "place_stand"
## Endlos (FORTSCHRITT 7.6): nach dem Abspann „Weiterwirtschaften“ und Endlos-Upgrade kaufen.
const CONTINUE: String = "continue_endless"
const ENDLESS_UPGRADE: String = "endless_upgrade"
## Große Karte (M6 Teil 4, [MapMarkers]): eigene Markierung setzen (Art, x, z in Weltmetern)
## bzw. löschen (ID).
const MAP_MARK: String = "map_mark"
const MAP_UNMARK: String = "map_unmark"
## Personal (M6 Teil 3, [StaffCommands]): Rolle des Werks anheuern (kind, n), Köpfe einer Art
## einer Aufgabe zuweisen (kind, n, task, dazu cx0 … cz1 für eine Zone im 2-m-Raster bzw.
## target = Teil-ID) und einen Einsatz beenden (id).
const STAFF_HIRE: String = "staff_hire"
const STAFF_ASSIGN: String = "staff_assign"
const STAFF_UNASSIGN: String = "staff_unassign"
## HR-Tafel ([HrCommands]): `kind` (Abholer-Art), `target` (Händler, Lager, Annahme), `n` Köpfe.
const HR_ASSIGN: String = "hr_assign"
## Gegenwind (M6 Teil 2, [Incidents]): einen Handgriff an der Störung mit der ID `id` tun
## (Abstand höchstens `reach_m`, 3 m).
const INCIDENT_CLEAR: String = "incident_clear"
## Ortswechsel (Paket B2, [TravelCommand]): `dest` = "base" oder die ID einer freigeschalteten
## Welt. Setzt [member PlayerState.loc]; die Szene wechselt die Darstellung (ab B7).
const TRAVEL: String = "travel"
## Basis-Ausbau (Paket B4, [BaseRooms]): Raum freischalten (`room` = Raum-ID) bzw. die nächste
## Ausbaustufe der Optik kaufen.
const ROOM_UNLOCK: String = "room_unlock"
const BASE_STAGE_UP: String = "base_stage_up"
## Leuchtmittel tauschen ([BaseLight]): ruhiges, wärmeres Licht in allen Räumen.
const BASE_BULB: String = "base_bulb"
const BALCONY_BREAK: String = "balcony_break"
## Kasino ([CasinoCommands]): `casino_bet_roulette` (Wetten k0/a0/s0 ... = Art, Zahl, Einsatz),
## `casino_bj_deal` (`stake`) und die Züge der Hand: hit, stand, double.
const CASINO_BET_ROULETTE: String = "casino_bet_roulette"
const CASINO_BJ_DEAL: String = "casino_bj_deal"
const CASINO_BJ_HIT: String = "casino_bj_hit"
const CASINO_BJ_STAND: String = "casino_bj_stand"
const CASINO_BJ_DOUBLE: String = "casino_bj_double"
const CASINO_TYPES: PackedStringArray = [
	CASINO_BET_ROULETTE, CASINO_BJ_DEAL, CASINO_BJ_HIT, CASINO_BJ_STAND, CASINO_BJ_DOUBLE
]
## Röhren-Durchsatz I–V ([TubeUpgrade]): nächste Stufe der Röhre kaufen.
const TUBE_UPGRADE: String = "tube_upgrade"
## Hand-Stationen (Paket B5, [HandStations]): `station_place` kauft und stellt eine Station
## (`station`, `cx`, `cz`, `rot`), `hand_work` ist ein Arbeitsgang (`station`, `grade` 0 normal /
## 1 perfekt, optional `recipe`), `station_upgrade` rüstet sie zur Maschine um (`station`).
const HAND_WORK: String = "hand_work"
const STATION_PLACE: String = "station_place"
const STATION_UPGRADE: String = "station_upgrade"
## Annahmestellen der Welt (Paket B11, [IntakeCommands]): `intake_place` (`x`, `z`) kauft und
## stellt eine weitere Annahme, `intake_hand_in` gibt die Trage ab, `intake_sell` verkauft sie roh
## (je `id` der Annahme, Standard die Haupt-Annahme).
const INTAKE_PLACE: String = "intake_place"
const INTAKE_HAND_IN: String = "intake_hand_in"
const INTAKE_SELL: String = "intake_sell"
## Welt-Reset (Paket B12, [WorldReset]): `world_reset` erneuert die Konzession der Welt `world`
## (nur in der Basis, ab der Reset-Schwelle), `world_rehire` stellt die Besetzung der letzten
## Konzession wieder ein, soweit das Geld reicht.
const WORLD_RESET: String = "world_reset"
const WORLD_REHIRE: String = "world_rehire"
const TYPES: PackedStringArray = [
	STRIKE,
	FELL,
	CLICK,
	OVERCLOCK,
	BRIBE,
	PAY_RESISTANCE,
	BUY_NODE,
	PRODUCER_DISMISS,
	BODY,
	TELEPORT,
	BOARD,
	LEAVE,
	PLACE,
	JOIN,
	DEBUG,
	FACTORY_PLACE,
	FACTORY_REMOVE,
	FACTORY_BELT,
	FACTORY_CONFIG,
	FACTORY_INSERT,
	FACTORY_TAKE,
	STATION_ROUTE,
	FACTORY_ROW,
	BLUEPRINT_SAVE,
	BLUEPRINT_PASTE,
	FACTORY_UNDO,
	TERRAIN_LEVEL,
	TERRAIN_CLEAR,
	HAND_DROP,
	PILE_TAKE,
	PILE_PUT,
	SHOP_BUY,
	SHOP_SELL,
	CONSUME,
	GYM,
	GYM_RESULT,
	HOTBAR_SET,
	TOOL_EQUIP,
	PLACE_STAND,
	CONTINUE,
	ENDLESS_UPGRADE,
	MAP_MARK,
	MAP_UNMARK,
	STAFF_HIRE,
	STAFF_ASSIGN,
	STAFF_UNASSIGN,
	HR_ASSIGN,
	INCIDENT_CLEAR,
	TRAVEL,
	ROOM_UNLOCK,
	BASE_STAGE_UP,
	BASE_BULB,
	BALCONY_BREAK,
	CASINO_BET_ROULETTE,
	CASINO_BJ_DEAL,
	CASINO_BJ_HIT,
	CASINO_BJ_STAND,
	CASINO_BJ_DOUBLE,
	TUBE_UPGRADE,
	HAND_WORK,
	STATION_PLACE,
	STATION_UPGRADE,
	INTAKE_PLACE,
	INTAKE_HAND_IN,
	INTAKE_SELL,
	WORLD_RESET,
	WORLD_REHIRE,
]
## Debug-Aktionen (nur Debug-Menü, Werkzeuge und Benchmark).
const DEBUG_ACTIONS: PackedStringArray = [
	"money",
	"skip",
	"unlock_producer",
	"next_stage",
	"give_vehicle",
	"give_vehicles",
	"set_felled",
	"stock_producers",
	"factory_models",
	"factory_clear",
	"factory_stress",
	"factory_remove",
]
## Größte Werks-Koordinate in Befehlen (Felder; das Gelände ist höchstens 128 Felder groß).
const MAX_FACTORY_CELL: int = 4096
## Obergrenzen beim Prüfen (Schutz vor absurden Werten, wie beim Spielstand).
const MAX_ARGS: int = 16
const MAX_TEXT: int = 64
const MAX_CLICKS: int = 1000
const MAX_CELL: int = 1 << 30
## Raster für Weltkoordinaten (m) und Winkel (rad) in Befehlen (R7 „gerastert“): Zweierpotenzen,
## damit jeder Wert binär exakt ist und Text-Rundungsfehler (JSON) beim Anwenden verschwinden.
const COORD_STEP: float = 1.0 / 1024.0
const ANGLE_STEP: float = 1.0 / 65536.0


## Befehl ohne Absender: Typ und Argumente.
static func make(type: String, args: Dictionary = {}) -> Dictionary:
	return {"type": type, "player": "", "seq": 0, "tick": 0, "args": args}


## Schlag auf den Baum der Zelle (gx, gz); [param tool] = Werkzeugart (nur Ton/Statistik).
static func strike(gx: int, gz: int, tool: String = "") -> Dictionary:
	return make(STRIKE, {"gx": gx, "gz": gz, "tool": tool})


## Hand-Fällen: Ergebnis des Minigames [param args] (siehe [constant FELL]).
static func fell(args: Dictionary) -> Dictionary:
	return make(FELL, args)


## Werkzeug-Klick ohne Baum (Kettenzug-Finale, Simulator).
static func click() -> Dictionary:
	return make(CLICK)


static func overclock(clicks: int = 1) -> Dictionary:
	return make(OVERCLOCK, {"clicks": clicks})


static func bribe() -> Dictionary:
	return make(BRIBE)


static func pay_resistance() -> Dictionary:
	return make(PAY_RESISTANCE)


## Kauf des nächsten Schritts von Knoten [param node]; [param mode] = 1, 10 oder
## [constant Economy.BUY_MAX] (der Kaufmodus ist Client-Zustand und kommt als Argument).
static func buy_node(node: String, mode: int = 1) -> Dictionary:
	return make(BUY_NODE, {"node": node, "mode": mode})


## Entlässt [param n] gekaufte Einheiten der Produzentenstufe [param id] (50 % Abfindung).
static func producer_dismiss(id: String, n: int = 1) -> Dictionary:
	return make(PRODUCER_DISMISS, {"id": id, "n": n})


## Körper melden (Weltmeter, Blick); im Fahrzeug zusätzlich dessen Lage
## ([param vehicle_pose] = [x, z, Kurs] oder leer). [param run] = Sprint gemeldet (M5.8: kostet
## Ausdauer im Takt des Hosts).
static func body(
	x: float,
	z: float,
	yaw: float,
	vehicle_pose: PackedFloat64Array = PackedFloat64Array(),
	run: bool = false
) -> Dictionary:
	var args: Dictionary = {"x": x, "z": z, "yaw": yaw}
	if run:
		args["run"] = true
	if vehicle_pose.size() == 3:
		args["vx"] = vehicle_pose[0]
		args["vz"] = vehicle_pose[1]
		args["vyaw"] = vehicle_pose[2]
	return make(BODY, args)


## Sprung an einen Weltort (Dienstreise, Laden, Debug).
static func teleport(x: float, z: float, yaw: float) -> Dictionary:
	return make(TELEPORT, {"x": x, "z": z, "yaw": yaw})


## In die eigene Instanz des Modells [param model] einsteigen.
static func board(model: String) -> Dictionary:
	return make(BOARD, {"model": model})


## Aussteigen; das Fahrzeug bleibt an (x, z) mit Kurs [param yaw] stehen.
static func leave(x: float, z: float, yaw: float) -> Dictionary:
	return make(LEAVE, {"x": x, "z": z, "yaw": yaw})


## Die eigene Instanz von [param model] an einen Weltort stellen (Anfordern, Flugfeld).
static func place(model: String, x: float, z: float, yaw: float) -> Dictionary:
	return make(PLACE, {"model": model, "x": x, "z": z, "yaw": yaw})


## Ein Spieler tritt der Partie bei (Spielerliste, Fahrzeug-Instanzen).
static func join(name: String = "") -> Dictionary:
	return make(JOIN, {"name": name})


## Debug-Aktion [param action] mit Zahl [param value] bzw. Text [param text].
static func debug(action: String, value: float = 0.0, text: String = "") -> Dictionary:
	return make(DEBUG, {"action": action, "value": value, "text": text})


## Fabrik F3: Bauteil [param type] auf Weltfeld (cx, cz) der Ebene [param lvl] setzen, gedreht um
## rot × 90°, mit Rezept (Maschinen) und Band-Stufe [param mk] (Bänder: 0 = höchste freie).
static func f3_place(
	type: String, cx: int, cz: int, rot: int = 0, recipe: String = "", mk: int = 1, lvl: int = 0
) -> Dictionary:
	return FactoryBuildCmds.place(FactoryMap.Part.make(type, cx, cz, lvl, rot, recipe, mk))


## Fabrik F3: Bänder als L-Pfad von (cx0, cz0) nach (cx1, cz1) auf Ebene [param lvl] ziehen
## ([param corner] 0 = erst cx, 1 = erst cz; [param mk] 0 = höchste freie Stufe; [param in_dir] und
## [param out_dir] 0 … 3 wie rot, −1 = Pfadrichtung). Zwei Ebenen ([param lvl_to] ≠ lvl) ergeben
## Rampen, Lifte und Brücken ([FactoryBuild.plan_belt_ex]).
static func f3_belt(
	cx0: int,
	cz0: int,
	cx1: int,
	cz1: int,
	corner: int = 0,
	mk: int = 0,
	lvl: int = 0,
	in_dir: int = -1,
	out_dir: int = -1,
	lvl_to: int = -99
) -> Dictionary:
	return FactoryBuildCmds.belt(
		Vector3i(cx0, cz0, lvl),
		Vector3i(cx1, cz1, lvl if lvl_to == -99 else lvl_to),
		mk,
		corner,
		in_dir,
		out_dir
	)


## Fabrik F3: Teil mit der ID [param id] abreißen (Erstattung; [param expect] = Typ, den es haben
## muss, "" = egal).
static func f3_remove(id: int, expect: String = "") -> Dictionary:
	return FactoryBuildCmds.remove_id(id, expect)


## Fabrik F3: alle Teile im Rechteck (cx0, cz0) … (cx1, cz1) der Ebene [param lvl] abreißen.
static func f3_remove_rect(cx0: int, cz0: int, cx1: int, cz1: int, lvl: int = 0) -> Dictionary:
	return FactoryBuildCmds.remove_rect(cx0, cz0, cx1, cz1, lvl)


## Fabrik F3: Reihe von [param n] Teilen ab (cx, cz) in Richtung [param dir] (0 … 3 wie rot).
static func f3_row(
	type: String, cx: int, cz: int, lvl: int, rot: int, n: int, dir: int, gap: int = 0
) -> Dictionary:
	return FactoryBuildCmds.row(type, Vector3i(cx, cz, lvl), rot, n, dir, gap)


## Fabrik F3: Blaupause aus dem Rechteck auf Platz [param slot] speichern.
static func blueprint_save(
	cx0: int, cz0: int, cx1: int, cz1: int, lvl: int, slot: int, bp_name: String
) -> Dictionary:
	return FactoryBuildCmds.blueprint_save(cx0, cz0, cx1, cz1, lvl, slot, bp_name)


## Fabrik F3: Blaupause von Platz [param slot] mit der kleinsten Zelle bei (cx, cz) einsetzen.
static func blueprint_paste(slot: int, cx: int, cz: int, lvl: int, rot: int) -> Dictionary:
	return FactoryBuildCmds.blueprint_paste(slot, cx, cz, lvl, rot)


## Fabrik F3: Rechteck (cx0, cz0) … (cx1, cz1) auf [param h_cm] aufschütten (Planieren).
static func terrain_level(cx0: int, cz0: int, cx1: int, cz1: int, h_cm: int) -> Dictionary:
	return make(TERRAIN_LEVEL, {"cx0": cx0, "cz0": cz0, "cx1": cx1, "cz1": cz1, "h_cm": h_cm})


## Fabrik F3: Rechteck (cx0, cz0) … (cx1, cz1) räumen (Stümpfe und Gras weg).
static func terrain_clear(cx0: int, cz0: int, cx1: int, cz1: int) -> Dictionary:
	return make(TERRAIN_CLEAR, {"cx0": cx0, "cz0": cz0, "cx1": cx1, "cz1": cz1})


## Fabrik F3: die letzten [param count] eigenen Bau-Befehle rückgängig machen.
static func factory_undo(count: int = 1) -> Dictionary:
	return make(FACTORY_UNDO, {"count": count})


## Fabrik F3: Rezept, Schichtmodell (Prozent, 0 = unverändert), Band-Stufe (0 = unverändert) und
## Sortierfilter (`f0` … `f2`, leer = unverändert) des Teils [param id] einstellen.
static func f3_config(
	id: int,
	recipe: String = "",
	shift: int = 0,
	mk: int = 0,
	filters: PackedStringArray = PackedStringArray()
) -> Dictionary:
	var a: Dictionary = {"id": id, "recipe": recipe, "shift": shift, "mk": mk}
	if filters.size() == 3:
		a["f0"] = filters[0]
		a["f1"] = filters[1]
		a["f2"] = filters[2]
	return make(FACTORY_CONFIG, a)


## Fabrik F3: [param qty] Stämme von der Trage an Annahme, Band oder Maschine [param id] legen
## bzw. Waren der Trage ins Lager.
static func factory_insert(id: int, qty: int = 1) -> Dictionary:
	return make(FACTORY_INSERT, {"id": id, "qty": qty})


## Fabrik F3: bis zu [param qty] Teile [param good] aus dem Lager [param id] auf die Trage nehmen.
static func factory_take(id: int, good: String, qty: int = 1) -> Dictionary:
	return make(FACTORY_TAKE, {"id": id, "good": good, "qty": qty})


## Fabrik F3: Route der Verladestation [param id] zum Markt [param target] ("trader", "harbor")
## mit [param trucks] Lieferwagen (0 = Route aufheben).
static func station_route(id: int, target: String, trucks: int = 1) -> Dictionary:
	return make(STATION_ROUTE, {"id": id, "target": target, "trucks": trucks})


## Stämme aus einem Hand-Polter nehmen (Trage bzw. im Pick-up die Pritsche): [param pile] = ID des
## Polters (−1 = der nächste in Reichweite), [param n] > 0 begrenzt die Zahl (Taste E: ein Stamm je
## Druck, Halten für mehrere; 0 = so viele, wie Platz ist).
static func pile_take(pile: int = -1, n: int = 0) -> Dictionary:
	var a: Dictionary = {}
	if pile >= 0:
		a["pile"] = pile
	if n > 0:
		a["n"] = n
	return make(PILE_TAKE, a)


## Alle (bzw. [param n]) Stämme der Trage bzw. der Pritsche in einem Hand-Polter am eigenen Ort
## ablegen.
static func pile_put(n: int = 0) -> Dictionary:
	var a: Dictionary = {}
	if n > 0:
		a["n"] = n
	return make(PILE_PUT, a)


## Stämme abgeben: [param where] = "trader" (verkaufen) oder "truck" (auf die Pritsche des
## eigenen Pick-ups umladen), siehe [constant HandLogs.WHERES].
static func hand_drop(where: String) -> Dictionary:
	return make(HAND_DROP, {"where": where})


## Händler: [param qty] Stück von [param item] kaufen.
static func shop_buy(item: String, qty: int = 1) -> Dictionary:
	return make(SHOP_BUY, {"item": item, "qty": qty})


## Mobilen Verkaufsstand bei ([param x], [param z]) aufstellen.
static func place_stand(x: float, z: float) -> Dictionary:
	return make(PLACE_STAND, {"x": x, "z": z})


## Händler: Ladung (Trage, Karren, Pritsche) verkaufen.
static func shop_sell() -> Dictionary:
	return make(SHOP_SELL)


## Verbrauchsgut [param item] aus dem Inventar einnehmen.
static func consume(item: String) -> Dictionary:
	return make(CONSUME, {"item": item})


## Platz [param slot] (0 bis 9) der Schnellleiste mit [param key] belegen (leer = leeren).
static func hotbar_set(slot: int, key: String) -> Dictionary:
	return make(HOTBAR_SET, {"slot": slot, "key": key})


## Gekauftes Werkzeug [param tool_id] aktiv schalten.
static func tool_equip(tool_id: String) -> Dictionary:
	return make(TOOL_EQUIP, {"tool": tool_id})


## Gym-Gerät [param device] benutzen ([param on] = true) bzw. verlassen.
static func gym(device: String, on: bool = true) -> Dictionary:
	return make(GYM, {"device": device, "on": on})


## Ergebnis einer Minigame-Runde am Gerät [param device] (Treffer-Güten, siehe [GymTraining]).
static func gym_result(device: String, grades: PackedInt32Array) -> Dictionary:
	return make(GYM_RESULT, {"device": device, "grades": GymTraining.encode(grades)})


## Nach dem Abspann weiterwirtschaften (Endlos).
static func continue_endless() -> Dictionary:
	return make(CONTINUE)


## Nächste Endlos-Upgrade-Stufe kaufen.
static func endless_upgrade() -> Dictionary:
	return make(ENDLESS_UPGRADE)


## Eigene Markierung der Art [param kind] ([constant MapMarkers.KINDS]) bei ([param x], [param z]).
static func map_mark(kind: String, x: float, z: float) -> Dictionary:
	return make(MAP_MARK, {"kind": kind, "x": x, "z": z})


## Eigene Markierung mit der ID [param id] löschen.
static func map_unmark(id: int) -> Dictionary:
	return make(MAP_UNMARK, {"id": id})


## Personal: [param n] Köpfe der Rolle [param kind] anheuern.
static func staff_hire(kind: String, n: int = 1) -> Dictionary:
	return make(STAFF_HIRE, {"kind": kind, "n": n})


## Personal: [param n] Köpfe der Art [param kind] der Aufgabe [param task] zuweisen; [param where]
## ergänzt das Ziel (`cx0`, `cz0`, `cx1`, `cz1` bzw. `target`, leer beim Konzern).
static func staff_assign(kind: String, n: int, task: String, where: Dictionary = {}) -> Dictionary:
	var args: Dictionary = {"kind": kind, "n": n, "task": task}
	args.merge(where)
	return make(STAFF_ASSIGN, args)


## HR-Tafel: [param n] Köpfe der Abholer-Art [param kind] dem Ziel [param target] zuteilen.
static func hr_assign(kind: String, target: String, n: int) -> Dictionary:
	return make(HR_ASSIGN, {"kind": kind, "target": target, "n": n})


## Personal: Einsatz [param id] beenden.
static func staff_unassign(id: int) -> Dictionary:
	return make(STAFF_UNASSIGN, {"id": id})


## Gegenwind: einen Handgriff an Störung [param id] tun.
static func incident_clear(id: int) -> Dictionary:
	return make(INCIDENT_CLEAR, {"id": id})


## Ortswechsel: [param dest] = "base" oder die ID einer freigeschalteten Welt ([TravelCommand]).
static func travel(dest: String) -> Dictionary:
	return make(TRAVEL, {"dest": dest})


## Basis: Raum [param room] freischalten ([BaseRooms.unlock]).
static func room_unlock(room: String) -> Dictionary:
	return make(ROOM_UNLOCK, {"room": room})


## Basis: nächste Ausbaustufe der Optik kaufen ([BaseRooms.stage_up]).
static func base_stage_up() -> Dictionary:
	return make(BASE_STAGE_UP)


## Basis: Leuchtmittel tauschen ([BaseLight.buy]).
static func base_bulb() -> Dictionary:
	return make(BASE_BULB)


## Balkon: Frischluft-Pause nehmen ([BalconyBreak.run]); Lage und Abklingzeit prüft der Kern.
static func balcony_break() -> Dictionary:
	return make(BALCONY_BREAK)


## Kasino: Roulette-Dreh mit [param bets] ([{kind, arg, stake}], höchstens 5).
static func casino_bet_roulette(bets: Array) -> Dictionary:
	return make(CASINO_BET_ROULETTE, CasinoCommands.args_from_bets(bets))


## Kasino: Blackjack-Hand mit Einsatz [param stake] geben, ziehen, stehen, verdoppeln.
static func casino_bj_deal(stake: float) -> Dictionary:
	return make(CASINO_BJ_DEAL, {"stake": stake})


static func casino_bj(type: String) -> Dictionary:
	return make(type)


## Basis: nächste Stufe „Röhren-Durchsatz“ kaufen ([TubeUpgrade.run]).
static func tube_upgrade() -> Dictionary:
	return make(TUBE_UPGRADE)


## Hand-Station [param station] kaufen und auf das Feld (cx, cz) stellen ([HandStations.place]).
static func station_place(station: String, cx: int, cz: int, rot: int = 0) -> Dictionary:
	return make(STATION_PLACE, {"station": station, "cx": cx, "cz": cz, "rot": rot})


## Weitere Annahme an der Weltstelle (x, z) kaufen ([IntakeCommands.place]).
static func intake_place(x: float, z: float) -> Dictionary:
	return make(INTAKE_PLACE, {"x": x, "z": z})


## Konzession der Welt [param world] erneuern ([WorldReset.run]).
static func world_reset(world: String) -> Dictionary:
	return make(WORLD_RESET, {"world": world})


## Besetzung der letzten Konzession in [param world] wieder einstellen ([WorldReset.rehire]).
static func world_rehire(world: String) -> Dictionary:
	return make(WORLD_REHIRE, {"world": world})


## Trage an der Annahme [param id] abgeben ([IntakeCommands], Röhre) bzw. roh verkaufen.
static func intake_hand_in(id: int = 0) -> Dictionary:
	return make(INTAKE_HAND_IN, {"id": id})


static func intake_sell(id: int = 0) -> Dictionary:
	return make(INTAKE_SELL, {"id": id})


## Arbeitsgang an der Hand-Station [param station]; [param grade] 0 = normal, 1 = perfekt.
static func hand_work(station: String, grade: int = 0, recipe: String = "") -> Dictionary:
	var args: Dictionary = {"station": station, "grade": grade}
	if recipe != "":
		args["recipe"] = recipe
	return make(HAND_WORK, args)


## Hand-Station [param station] zur Maschine umrüsten ([HandStations.upgrade]).
static func station_upgrade(station: String) -> Dictionary:
	return make(STATION_UPGRADE, {"station": station})


## Wahrheitswert-Argument [param key] (fehlt oder falscher Typ = false).
static func arg_bool(cmd: Dictionary, key: String) -> bool:
	var v: Variant = (cmd.get("args", {}) as Dictionary).get(key, false)
	return typeof(v) == TYPE_BOOL and v as bool


## Prüft Form und Typen eines Befehls (z. B. aus JSON). "" = in Ordnung, sonst der Grund.
## Prüft nicht, ob er im aktuellen Zustand ausführbar ist (das tut [method GameSession.apply]).
static func check(cmd: Variant) -> String:
	if typeof(cmd) != TYPE_DICTIONARY:
		return "not_object"
	var d: Dictionary = cmd
	var t: Variant = d.get("type")
	if typeof(t) != TYPE_STRING or not TYPES.has(t as String):
		return "bad_type"
	var p: Variant = d.get("player", "")
	if typeof(p) != TYPE_STRING or (p as String).length() > MAX_TEXT:
		return "bad_player"
	for k: String in ["seq", "tick"]:
		if not _is_count(d.get(k, 0)):
			return "bad_" + k
	var a: Variant = d.get("args", {})
	if typeof(a) != TYPE_DICTIONARY or (a as Dictionary).size() > MAX_ARGS:
		return "bad_args"
	var args: Dictionary = a
	for k: Variant in args:
		var v: Variant = args[k]
		if typeof(k) != TYPE_STRING:
			return "bad_args"
		match typeof(v):
			TYPE_INT, TYPE_BOOL:
				pass
			TYPE_FLOAT:
				if not is_finite(v as float):
					return "bad_number"
			TYPE_STRING:
				if (v as String).length() > MAX_TEXT:
					return "bad_text"
			_:
				return "bad_args"
	match t:
		STRIKE, FELL:
			if not (_is_cell(args.get("gx")) and _is_cell(args.get("gz"))):
				return "bad_cell"
		TRAVEL:
			var dest: Variant = args.get("dest")
			if typeof(dest) != TYPE_STRING or not PlayerState.is_valid_dest(dest as String):
				return "bad_dest"
		ROOM_UNLOCK:
			if typeof(args.get("room")) != TYPE_STRING:
				return "bad_room"
		CASINO_BET_ROULETTE:
			for i: int in CasinoCommands.MAX_BET_ARGS:
				if args.has("k%d" % i) and typeof(args["k%d" % i]) != TYPE_STRING:
					return "bad_bet"
				for k: String in ["a%d" % i, "s%d" % i]:
					if args.has(k) and not _is_count(args[k]):
						return "bad_bet"
		CASINO_BJ_DEAL:
			if not _is_count(args.get("stake")):
				return "bad_bet"
		WORLD_RESET, WORLD_REHIRE:
			var wid: Variant = args.get("world")
			if typeof(wid) != TYPE_STRING or not PlayerState.is_valid_id(wid as String):
				return "bad_dest"
		HAND_WORK, STATION_PLACE, STATION_UPGRADE:
			if typeof(args.get("station")) != TYPE_STRING:
				return "bad_station"
			if t == STATION_PLACE:
				for k: String in ["cx", "cz"]:
					if not _is_cell(args.get(k)):
						return "bad_cell"
				if not _is_count(args.get("rot", 0)) or (args.get("rot", 0) as float) > 3.0:
					return "bad_rot"
			elif t == HAND_WORK:
				if not _is_count(args.get("grade", 0)) or (args.get("grade", 0) as float) > 1.0:
					return "bad_grade"
				if args.has("recipe") and typeof(args["recipe"]) != TYPE_STRING:
					return "bad_recipe"
		INTAKE_PLACE:
			for k: String in ["x", "z"]:
				if not _is_coord(args.get(k)):
					return "bad_coord"
		INTAKE_HAND_IN, INTAKE_SELL:
			if args.has("id") and not _is_count(args["id"]):
				return "bad_count"
		BODY, TELEPORT, LEAVE, PLACE:
			for k: String in ["x", "z", "yaw"]:
				if not _is_coord(args.get(k)):
					return "bad_coord"
		PILE_TAKE:
			for k: String in ["pile", "n"]:
				if args.has(k):
					if not _is_count(args[k]):
						return "bad_count"
					var nf: float = args[k]
					if nf > MAX_CELL:
						return "bad_count"
		PILE_PUT:
			if args.has("n") and not _is_count(args["n"]):
				return "bad_count"
		HAND_DROP:
			var w: Variant = args.get("where")
			if typeof(w) != TYPE_STRING or not HandLogs.WHERES.has(w as String):
				return "bad_where"
		SHOP_BUY, CONSUME:
			if typeof(args.get("item")) != TYPE_STRING:
				return "bad_item"
			if args.has("qty"):
				if not _is_count(args["qty"]):
					return "bad_count"
				var qf: float = args["qty"]
				if qf > MAX_CLICKS:
					return "bad_count"
		GYM:
			if typeof(args.get("device")) != TYPE_STRING:
				return "bad_device"
		GYM_RESULT:
			if typeof(args.get("device")) != TYPE_STRING:
				return "bad_device"
			if typeof(args.get("grades")) != TYPE_STRING:
				return "bad_grades"
		HOTBAR_SET:
			if not _is_count(args.get("slot")) or (args["slot"] as float) >= HotbarSlots.COUNT:
				return "bad_slot"
			if typeof(args.get("key")) != TYPE_STRING:
				return "bad_item"
		TOOL_EQUIP:
			if typeof(args.get("tool")) != TYPE_STRING:
				return "bad_item"
		PLACE_STAND:
			for k: String in ["x", "z"]:
				if not _is_coord(args.get(k)):
					return "bad_coord"
		MAP_MARK:
			if typeof(args.get("kind")) != TYPE_STRING:
				return "bad_kind"
			for k: String in ["x", "z"]:
				if not _is_coord(args.get(k)):
					return "bad_coord"
		PRODUCER_DISMISS:
			if typeof(args.get("id")) != TYPE_STRING:
				return "bad_item"
			if not _is_count(args.get("n")) or (args["n"] as float) < 1.0:
				return "bad_count"
		MAP_UNMARK, STAFF_UNASSIGN, INCIDENT_CLEAR:
			if not _is_count(args.get("id")):
				return "bad_count"
		HR_ASSIGN:
			if typeof(args.get("kind")) != TYPE_STRING or typeof(args.get("target")) != TYPE_STRING:
				return "bad_kind"
			if not _is_count(args.get("n")):
				return "bad_count"
		STAFF_HIRE, STAFF_ASSIGN:
			if typeof(args.get("kind")) != TYPE_STRING:
				return "bad_kind"
			if not _is_count(args.get("n")):
				return "bad_count"
			if t == STAFF_ASSIGN:
				for k: String in ["cx0", "cz0", "cx1", "cz1"]:
					if args.has(k) and not _is_cell(args[k]):
						return "bad_cell"
	if FACTORY_TYPES.has(t as String):
		for k: Variant in args:
			var v: Variant = args[k]
			if FACTORY_NON_CELL.has(k as String):
				if typeof(v) != TYPE_STRING and not _is_count(v) and not _is_rect_marker(k, v):
					return "bad_count"
			elif (typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT) and not _is_factory_cell(v):
				return "bad_cell"
	return ""


## Ganzzahliges Argument [param key] (JSON liefert Zahlen als float).
static func arg_int(cmd: Dictionary, key: String, default: int = 0) -> int:
	var v: Variant = (cmd.get("args", {}) as Dictionary).get(key, default)
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return default
	var f: float = v
	return int(clampf(roundf(f), -float(MAX_CELL), float(MAX_CELL))) if is_finite(f) else default


static func arg_float(cmd: Dictionary, key: String, default: float = 0.0) -> float:
	var v: Variant = (cmd.get("args", {}) as Dictionary).get(key, default)
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return default
	var f: float = v
	return f if is_finite(f) else default


## Weltkoordinate (m), auf [constant COORD_STEP] gerastert und auf ±[constant GameState.MAX_COORD]
## begrenzt.
static func arg_coord(cmd: Dictionary, key: String) -> float:
	var f: float = clampf(arg_float(cmd, key), -GameState.MAX_COORD, GameState.MAX_COORD)
	return snappedf(f, COORD_STEP)


## Winkel (rad) im Bereich −π..π, auf [constant ANGLE_STEP] gerastert.
static func arg_angle(cmd: Dictionary, key: String) -> float:
	return snappedf(wrapf(arg_float(cmd, key), -PI, PI), ANGLE_STEP)


static func arg_str(cmd: Dictionary, key: String) -> String:
	var v: Variant = (cmd.get("args", {}) as Dictionary).get(key, "")
	return (v as String).left(MAX_TEXT) if typeof(v) == TYPE_STRING else ""


## true, wenn [param cmd] eine Lage (x, z, Kurs) für das Fahrzeug mitbringt.
static func has_vehicle_pose(cmd: Dictionary) -> bool:
	var a: Dictionary = cmd.get("args", {})
	return _is_coord(a.get("vx")) and _is_coord(a.get("vz")) and _is_coord(a.get("vyaw"))


static func _is_count(v: Variant) -> bool:
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return false
	var f: float = v
	return is_finite(f) and f >= 0.0 and f == floorf(f) and f < 9.0e15


## `id` = −1 steht für „Rechteck statt Teil-ID“ (`factory_remove` mit cx0 … cz1, Bau-Modus).
static func _is_rect_marker(key: Variant, v: Variant) -> bool:
	if key != "id" or (typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT):
		return false
	var f: float = v
	return f == -1.0


static func _is_cell(v: Variant) -> bool:
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return false
	var f: float = v
	return is_finite(f) and f == floorf(f) and absf(f) < float(MAX_CELL)


static func _is_factory_cell(v: Variant) -> bool:
	var f: float = v
	return f == floorf(f) and absf(f) <= float(MAX_FACTORY_CELL)


static func _is_coord(v: Variant) -> bool:
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return false
	var f: float = v
	return is_finite(f) and absf(f) <= GameState.MAX_COORD
