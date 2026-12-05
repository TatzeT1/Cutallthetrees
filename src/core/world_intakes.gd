class_name WorldIntakes
extends RefCounted
## Annahmestellen der Welt (Paket B3, `docs/PLAN_BASIS.md` 4.3) und ihre Anbindung an die Röhre.
## Eine feste Haupt-Annahme am Landepad ([constant MAIN_ID]) gibt es immer; weitere stehen im
## Welt-Lauf ([member WorldRun.intakes], roh `{id, x, z, level}`; gesetzt ab Paket B11). Alles,
## was eine Annahme annimmt, geht als Lose in die Röhre ([Tube]); was dort keinen Platz mehr hat,
## bleibt beim Aufrufer und wird als Rohverkauf bezahlt ([method TubeSink.raw_factor]).
##
## Die Röhre ist nur „an“, solange die Basis einen Schacht hat (Teil `chute`, Daten `tube`).
## Ohne Schacht (und ohne die Altlast „Annahme“ des Werks) zahlt die Lieferung wie vor B3 direkt.
## Reine Logik ohne Nodes, ganzzahlig im Puffer.

## ID der festen Haupt-Annahme (am Landepad); Lauf-Annahmen haben IDs ≥ 1.
const MAIN_ID: int = 0
## Größte Koordinate (m) eines gespeicherten Annahme-Orts (Schutz vor kaputten Spielständen).
const LIMIT_M: float = 1.0e6
## Ablehnungsgründe von [method place_problem] und [IntakeCommands].
const NO_SLOT: String = "no_slot"
const NOT_CLEARED: String = "not_cleared"
const TOO_CLOSE: String = "too_close"
const BLOCKED: String = "blocked"
## Radius (m) des Landepads und einer Annahme für Abstand und Sperrfläche (Hüllkreise der Modelle).
const PAD_RADIUS: float = 4.6
const FOOTPRINT_RADIUS: float = 3.2


## Ergebnis einer Abgabe getragener Stämme ([method deliver_carried]).
class Delivery:
	extends RefCounted
	## In die Röhre gegangene Stämme.
	var tube: int = 0
	## Als Rohverkauf bezahlte Stämme und der Erlös ($).
	var raw: int = 0
	var money: float = 0.0
	## Stämme, die weder in die Röhre noch zum Rohverkauf gingen (Röhre voll, kein Preis bekannt).
	var left: int = 0


## true, wenn die Lieferung der Abholer in die Röhre geht (Daten da, Schacht gebaut).
static func active(defs: Defs, state: GameState) -> bool:
	return defs.tube.enabled and state.works != null and state.works.has_chute()


## IDs der Annahmen, an die Abholer liefern können: Haupt-Annahme und Annahmen des Laufs.
static func ids(state: GameState) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array([MAIN_ID])
	for e: Variant in state.run().intakes:
		if typeof(e) == TYPE_DICTIONARY:
			var id: int = GameState._int(e as Dictionary, "id", 0)
			if id > MAIN_ID and not out.has(id):
				out.append(id)
	return out


## Eintrag der Annahme [param id] im Welt-Lauf (leer für die Haupt-Annahme und Unbekannte).
static func entry(state: GameState, id: int) -> Dictionary:
	for e: Variant in state.run().intakes:
		if typeof(e) == TYPE_DICTIONARY and GameState._int(e as Dictionary, "id", 0) == id:
			return e as Dictionary
	return {}


## Mitte der Annahme [param id] in Weltmetern (Welt-x/z); die Haupt-Annahme steht am Landepad.
## [constant Vector2.INF] für eine unbekannte Annahme.
static func position(defs: Defs, state: GameState, id: int) -> Vector2:
	if id == MAIN_ID:
		return defs.tube.main_at
	var e: Dictionary = entry(state, id)
	if e.is_empty():
		return Vector2.INF
	return Vector2(GameState._signed(e, "x", LIMIT_M), GameState._signed(e, "z", LIMIT_M))


## Drehung (rad) der Annahme [param id]: Der Abladeplatz (Modell +z) zeigt zum Landepad; die
## Haupt-Annahme steht nach den Daten.
static func yaw(defs: Defs, state: GameState, id: int) -> float:
	if id == MAIN_ID:
		return defs.tube.main_yaw
	var d: Vector2 = defs.tube.pad_at - position(defs, state, id)
	return atan2(d.x, d.y) if d.length() > 0.1 else 0.0


## Annahme, die dem Weltpunkt [param at] am nächsten liegt, innerhalb [param reach] m; −1 ohne.
static func nearest(defs: Defs, state: GameState, at: Vector2, reach: float) -> int:
	var best: int = -1
	var best_d: float = reach
	for id: int in ids(state):
		var d: float = position(defs, state, id).distance_to(at)
		if d <= best_d:
			best = id
			best_d = d
	return best


## Weitere Annahmen (ohne die Haupt-Annahme) im Welt-Lauf.
static func extra_count(state: GameState) -> int:
	return ids(state).size() - 1


## Wie viele weitere Annahmen die Röhren-Stufe der Basis erlaubt.
static func slots(defs: Defs, state: GameState) -> int:
	return defs.tube.slots_at(state.base.tube.level)


## Preis ($) der nächsten weiteren Annahme.
static func place_cost(defs: Defs, state: GameState) -> float:
	return defs.tube.intake_cost * pow(defs.tube.intake_growth, float(extra_count(state)))


## Rodungsradius (m) in der Welt, innerhalb dessen eine Annahme stehen darf.
static func place_radius(defs: Defs, state: GameState, conc: Concession) -> float:
	return conc.front_radius(state.felled) * defs.tube.intake_clear_share


## Grund, warum an [param at] keine Annahme stehen darf, sonst "": [constant NO_SLOT],
## [constant NOT_CLEARED] (nicht auf gerodetem Boden), [constant TOO_CLOSE] (zu nah an Landepad
## oder anderer Annahme), [constant BLOCKED] (Sperrfläche, [SiteKeepout]).
static func place_problem(defs: Defs, state: GameState, conc: Concession, at: Vector2) -> String:
	if not active(defs, state) or extra_count(state) >= slots(defs, state):
		return NO_SLOT
	if at.length() > place_radius(defs, state, conc):
		return NOT_CLEARED
	var gap: float = defs.tube.intake_gap_m
	if at.distance_to(defs.tube.pad_at) < PAD_RADIUS + FOOTPRINT_RADIUS:
		return TOO_CLOSE
	for id: int in ids(state):
		if position(defs, state, id).distance_to(at) < gap:
			return TOO_CLOSE
	if SiteKeepout.blocked(at.x, at.y, FOOTPRINT_RADIUS):
		return BLOCKED
	return ""


## Ziele der HR-Tafel „Annahme Nr. n“ im aktuellen Zustand: die Welt-Annahmen, wenn die Röhre an
## ist, sonst die (Alt-)Annahmen des Werks; leer ohne beides.
static func target_ids(defs: Defs, state: GameState) -> PackedInt32Array:
	if active(defs, state):
		return ids(state)
	if state.works != null:
		return state.works.intake_ids()
	return PackedInt32Array()


## Liefert [param stems] Weltstämme mit dem Wert [param value] (Statistik-Bäume) in die Röhre;
## gibt den angenommenen Anteil 0 … 1 zurück.
static func offer(defs: Defs, state: GameState, stems: float, value: float) -> float:
	var want: int = roundi(stems * 1000.0)
	if want <= 0 or not value >= 0.0 or not active(defs, state):
		return 0.0
	var take: int = state.base.tube.offer(
		defs.tube, defs.factory3.lot_stems, want, roundi(value * 100.0)
	)
	return float(take) / float(want)


## Wie [method offer], aber an die Annahme [param id] (HR-Tafel); 0 für eine unbekannte Annahme.
static func offer_to(defs: Defs, state: GameState, id: int, stems: float, value: float) -> float:
	if not ids(state).has(id):
		return 0.0
	return offer(defs, state, stems, value)


## Gibt die Stämme auf der Trage von [param p] an die Haupt-Annahme ab (Spieler legt sie ab oder
## reist mit ihnen weg: Stämme reisen nie mit, [TravelCommand]). Was die Röhre nicht mehr
## aufnimmt, geht als Rohverkauf weg, wenn [param money_unit] (Geld je Statistik-Baum, ohne
## Händler-Aufschlag) bekannt ist (>= 0); sonst bleibt es auf der Trage und zählt als
## [member Delivery.left]. Bucht kein Geld; das tut der Aufrufer mit [member Delivery.money].
static func deliver_carried(
	defs: Defs, state: GameState, p: PlayerState, conc: Concession, money_unit: float
) -> Delivery:
	var out: Delivery = Delivery.new()
	if not active(defs, state):
		out.left = p.logs.size()
		return out
	var raw_factor: float = defs.tube.raw_factor
	var unit_stat: float = conc.factor(state.felled)
	while not p.logs.is_empty():
		var code: int = p.logs[0]
		var stat: float = HandLogs.value(conc, code, unit_stat, 1.0)
		# Ganze Stämme: ein halb angenommener Stamm würde sonst doppelt gebucht.
		if state.base.tube.free_milli(defs.tube, defs.factory3.lot_stems) >= 1000:
			offer(defs, state, 1.0, stat)
			out.tube += 1
		elif money_unit >= 0.0:
			out.raw += 1
			out.money += HandLogs.value(conc, code, money_unit, 1.0) * raw_factor
		else:
			break
		p.logs.remove_at(0)
	out.left = p.logs.size()
	return out
