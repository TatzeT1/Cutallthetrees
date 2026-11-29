class_name GameState
extends RefCounted
## Serialisierbares Datenmodell eines Spielstands (Plan 3.3). Reine Daten, keine Logik
## außer (De-)Serialisierung und Bereinigung. Zeit wird nie selbst gelesen, sondern
## von außen gesetzt (z. B. [member last_saved_unix] durch den SaveManager).
##
## [method to_dict] liefert nur JSON-taugliche Typen (Dictionary, Array, String,
## float, int, bool). [method from_dict] ist tolerant: fehlende oder kaputte Felder
## fallen auf Standardwerte zurück, damit ein beschädigter Spielstand nie abstürzt.

const SAVE_VERSION: int = 2
## Größter Betrag einer Spieler-Koordinate beim Laden (m; weit jenseits des Amazonas).
const MAX_COORD: float = 1.0e7
## Obergrenze für Stückzahlen beim Laden (Schutz vor absurden Werten).
const MAX_COUNT: int = 1_000_000_000

var version: int = SAVE_VERSION
var capital: float = 0.0
## Insgesamt verdientes Kapital (Statistik).
var total_earned: float = 0.0
## Gefällte Bäume insgesamt.
var felled: float = 0.0
## Gespielte Zeit in Sekunden (live, ohne Offline-Zeit).
var play_time_s: float = 0.0
var clicks: int = 0
## Index des aktuellen Klick-Werkzeugs (0 = K1).
var tool_level: int = 0
## Index der aktuellen Veredelungsstufe (0 = Brennholz).
var refinement_level: int = 0
## Gekaufte Einheiten je Produzent (nur diese zählen für Kosten und Meilensteine).
var bought: Dictionary[String, int] = {}
## Zusätzlich erzeugte Einheiten je Produzent (P8 -> P7, P10-Replikation).
var produced: Dictionary[String, float] = {}
## Gekaufte Upgrades (ID -> true).
var upgrades: Dictionary[String, bool] = {}
## Getroffene Entweder-oder-Entscheidungen (Choice-ID -> Options-ID).
var choices: Dictionary[String, String] = {}
## Verbleibende Sekunden des Umweltprüfer-Bonus.
var inspector_bonus_s: float = 0.0
## Aktiver Widerstand (Art-ID) oder "".
var resistance_kind: String = ""
## Sekunden bis zum nächsten Auftauchen des Umweltprüfers (läuft nur, solange er nicht
## sichtbar ist und seine Voraussetzung erfüllt ist).
var inspector_next_s: float = 0.0
## Verbleibende Sekunden, die der Umweltprüfer noch anklickbar ist (0 = nicht sichtbar).
var inspector_visible_s: float = 0.0
## Sekunden bis zum nächsten Widerstand (läuft nur, solange keiner aktiv ist).
var resistance_next_s: float = 0.0
## Restzeit eines Widerstands, der sich von selbst erledigt (0 = bleibt bis zur Bezahlung).
var resistance_left_s: float = 0.0
## Aktives Nanobot-Finale (Plan 2.6): Wärmelast 0..1, Restzeit der Notabschaltung,
## Spielzeit beim ersten Nanobot (-1 = Finale noch nicht begonnen), Notabschaltungen.
var nano_heat: float = 0.0
var nano_shutdown_s: float = 0.0
var finale_start_s: float = -1.0
var nano_shutdowns: int = 0
## Zähler für die Endstatistik: Umweltprüfer-Gespräche, Widerstände insgesamt und bezahlt.
var inspector_bribes: int = 0
var resistances_faced: int = 0
var resistances_paid: int = 0
## Unix-Zeit des letzten Speicherns (vom Aufrufer gesetzt).
var last_saved_unix: float = 0.0
## Erreichte Wahrzeichen bzw. freigeschaltete Erfolge: ID -> Spielzeit beim Erreichen
## ([constant Achievements.UNKNOWN_TIME] = still nachgetragen, Zeitpunkt unbekannt).
var landmark_times: Dictionary[String, float] = {}
## Abgeschlossene Quartale (Quartalsberichte, Plan 2.5). -1 = noch nicht eingerichtet
## (Spielstand von vor M4; wird beim Start auf den aktuellen Stand gesetzt).
var report_quarter: int = 0
## Gefällte Bäume und verdientes Kapital zu Beginn des laufenden Quartals.
var report_base_felled: float = 0.0
var report_base_earned: float = 0.0
## Im vorigen Quartal gefällte Bäume (für „Fläche zum Vorquartal“; 0 = unbekannt).
var report_prev_felled: float = 0.0
## Bereits gemeldete Raten-Meldungen ([member Defs.ReportingDef.rate_notices]). -1 = noch
## nicht eingerichtet (älterer Spielstand; wird beim Start still nachgetragen).
var rate_notice_level: int = 0
## Spieler in der freien Welt (M5.5, Version 2): Füße in Weltmetern und Blickrichtung (rad).
var player_x: float = 0.0
var player_z: float = 0.0
var player_yaw: float = 0.0
## Von Hand gefällte Bäume abseits der Front ([HandFelled]).
var hand: HandFelled = HandFelled.new()
## Fuhrpark (M5.5 Teil 3, [Fleet]): besessene Fahrzeuge in Kaufreihenfolge, abgestellte
## Fahrzeuge (ID -> [x, z, Gier] in Weltmetern), das Fahrzeug, in dem der Spieler sitzt
## ("" = zu Fuß), der Rodungsradius, an dem das Feldbüro steht (0 = noch keins), und seine
## Richtung vom Ursprung (rad, eine Hauptstraße).
var fleet_owned: PackedStringArray = []
var fleet_parked: Dictionary[String, PackedFloat64Array] = {}
var player_vehicle: String = ""
var field_office_rho: float = 0.0
var field_office_angle: float = 0.0


## Neuer Spielstand mit den Startwerten aus den Defs.
static func new_game(defs: Defs) -> GameState:
	var s: GameState = GameState.new()
	s.capital = defs.start_capital
	s.inspector_next_s = defs.inspector.interval_min_s
	s.resistance_next_s = defs.resistance.first_after_s
	return s


## Gekaufte Einheiten eines Produzenten.
func get_bought(producer_id: String) -> int:
	return bought.get(producer_id, 0)


## Erzeugte (nicht gekaufte) Einheiten eines Produzenten.
func get_produced(producer_id: String) -> float:
	return produced.get(producer_id, 0.0)


## true, wenn das Upgrade gekauft wurde.
func has_upgrade(upgrade_id: String) -> bool:
	return upgrades.has(upgrade_id)


## Tiefe Kopie (z. B. für Vorausschau im Simulator).
func copy() -> GameState:
	return GameState.from_dict(to_dict())


## JSON-taugliche Darstellung.
func to_dict() -> Dictionary:
	var bought_out: Dictionary = {}
	for k: String in bought:
		bought_out[k] = bought[k]
	var produced_out: Dictionary = {}
	for k: String in produced:
		produced_out[k] = produced[k]
	var ids: PackedStringArray = []
	for k: String in upgrades:
		ids.append(k)
	ids.sort()
	var upgrades_out: Array = []
	for k: String in ids:
		upgrades_out.append(k)
	var choices_out: Dictionary = {}
	for k: String in choices:
		choices_out[k] = choices[k]
	var landmarks_out: Dictionary = {}
	for k: String in landmark_times:
		landmarks_out[k] = landmark_times[k]
	return {
		"version": version,
		"capital": capital,
		"total_earned": total_earned,
		"felled": felled,
		"play_time_s": play_time_s,
		"clicks": clicks,
		"tool_level": tool_level,
		"refinement_level": refinement_level,
		"bought": bought_out,
		"produced": produced_out,
		"upgrades": upgrades_out,
		"choices": choices_out,
		"inspector_bonus_s": inspector_bonus_s,
		"resistance_kind": resistance_kind,
		"inspector_next_s": inspector_next_s,
		"inspector_visible_s": inspector_visible_s,
		"resistance_next_s": resistance_next_s,
		"resistance_left_s": resistance_left_s,
		"finale":
		{
			"heat": nano_heat,
			"shutdown_s": nano_shutdown_s,
			"start_s": finale_start_s,
			"shutdowns": nano_shutdowns,
		},
		"counters":
		{
			"inspector_bribes": inspector_bribes,
			"resistances_faced": resistances_faced,
			"resistances_paid": resistances_paid,
		},
		"last_saved_unix": last_saved_unix,
		"landmark_times": landmarks_out,
		"report":
		{
			"quarter": report_quarter,
			"base_felled": report_base_felled,
			"base_earned": report_base_earned,
			"prev_felled": report_prev_felled,
			"rate_level": rate_notice_level,
		},
		"player": {"x": player_x, "z": player_z, "yaw": player_yaw, "vehicle": player_vehicle},
		"hand_felled": hand.to_dict(),
		"fleet": _fleet_dict(),
	}


func _fleet_dict() -> Dictionary:
	var owned: Array = []
	for id: String in fleet_owned:
		owned.append(id)
	var parked: Dictionary = {}
	for id: String in fleet_parked:
		var p: PackedFloat64Array = fleet_parked[id]
		parked[id] = [p[0], p[1], p[2]]
	return {
		"owned": owned,
		"parked": parked,
		"office_rho": field_office_rho,
		"office_angle": field_office_angle,
	}


func _read_fleet(d: Dictionary) -> void:
	var fl: Dictionary = _dict(d, "fleet")
	var owned: Variant = fl.get("owned", [])
	if typeof(owned) == TYPE_ARRAY:
		for v: Variant in owned as Array:
			var id: String = _str(v)
			if id != "" and not fleet_owned.has(id):
				fleet_owned.append(id)
	var parked: Dictionary = _dict(fl, "parked")
	for k: Variant in parked:
		var e: Variant = parked[k]
		if typeof(e) != TYPE_ARRAY or (e as Array).size() != 3:
			continue
		var arr: Array = e
		var ok: bool = true
		var xs: PackedFloat64Array = PackedFloat64Array()
		for x: Variant in arr:
			if typeof(x) != TYPE_FLOAT and typeof(x) != TYPE_INT:
				ok = false
				break
			var f: float = x
			ok = ok and is_finite(f)
			xs.append(clampf(f, -MAX_COORD, MAX_COORD) if is_finite(f) else 0.0)
		if ok and fleet_owned.has(str(k)):
			xs[2] = wrapf(xs[2], -PI, PI)
			fleet_parked[str(k)] = xs
	field_office_rho = minf(_num(fl, "office_rho"), MAX_COORD)
	field_office_angle = wrapf(_signed(fl, "office_angle", 1e6), -PI, PI)


## Baut einen Spielstand aus einem Dictionary (z. B. aus JSON). Tolerant gegenüber
## fehlenden Feldern und falschen Typen; negative oder nicht endliche Zahlen werden 0.
static func from_dict(d: Dictionary) -> GameState:
	var s: GameState = GameState.new()
	s.version = _int(d, "version", SAVE_VERSION)
	s.capital = _num(d, "capital")
	s.total_earned = _num(d, "total_earned")
	s.felled = _num(d, "felled")
	s.play_time_s = _num(d, "play_time_s")
	s.clicks = _int(d, "clicks", 0)
	s.tool_level = _int(d, "tool_level", 0)
	s.refinement_level = _int(d, "refinement_level", 0)
	s.inspector_bonus_s = _num(d, "inspector_bonus_s")
	s.resistance_kind = _str(d.get("resistance_kind", ""))
	s.inspector_next_s = _num(d, "inspector_next_s")
	s.inspector_visible_s = _num(d, "inspector_visible_s")
	s.resistance_next_s = _num(d, "resistance_next_s")
	s.resistance_left_s = _num(d, "resistance_left_s")
	var fin: Dictionary = _dict(d, "finale")
	s.nano_heat = minf(_num(fin, "heat"), 1.0)
	s.nano_shutdown_s = _num(fin, "shutdown_s")
	# Fehlt der Wert oder ist er negativ (Spielstand von vor M4), gilt das Finale als nicht
	# begonnen.
	var start_v: Variant = fin.get("start_s", -1.0)
	var started: bool = typeof(start_v) == TYPE_FLOAT or typeof(start_v) == TYPE_INT
	var start_f: float = start_v if started else -1.0
	s.finale_start_s = _num(fin, "start_s") if start_f >= 0.0 else -1.0
	s.nano_shutdowns = _int(fin, "shutdowns", 0)
	var cnt: Dictionary = _dict(d, "counters")
	s.inspector_bribes = _int(cnt, "inspector_bribes", 0)
	s.resistances_faced = _int(cnt, "resistances_faced", 0)
	s.resistances_paid = _int(cnt, "resistances_paid", 0)
	s.last_saved_unix = _num(d, "last_saved_unix")
	var b: Dictionary = _dict(d, "bought")
	for k: Variant in b:
		var n: int = _int(b, k, 0)
		if n > 0:
			s.bought[str(k)] = n
	var pr: Dictionary = _dict(d, "produced")
	for k: Variant in pr:
		var f: float = _num(pr, k)
		if f > 0.0:
			s.produced[str(k)] = f
	var up: Variant = d.get("upgrades", [])
	if typeof(up) == TYPE_ARRAY:
		var arr: Array = up
		for v: Variant in arr:
			if typeof(v) == TYPE_STRING:
				s.upgrades[str(v)] = true
	var ch: Dictionary = _dict(d, "choices")
	for k: Variant in ch:
		var opt: String = _str(ch[k])
		if opt != "":
			s.choices[str(k)] = opt
	var lt: Dictionary = _dict(d, "landmark_times")
	for k: Variant in lt:
		# Negative Zeiten stehen für „still nachgetragen, Zeitpunkt unbekannt“.
		var raw: Variant = lt[k]
		var unknown: bool = false
		if typeof(raw) == TYPE_FLOAT or typeof(raw) == TYPE_INT:
			var t: float = raw
			unknown = is_finite(t) and t < 0.0
		s.landmark_times[str(k)] = Achievements.UNKNOWN_TIME if unknown else _num(lt, k)
	if d.has("report") and typeof(d["report"]) == TYPE_DICTIONARY:
		var rep: Dictionary = _dict(d, "report")
		s.report_quarter = _int(rep, "quarter", 0)
		s.report_base_felled = _num(rep, "base_felled")
		s.report_base_earned = _num(rep, "base_earned")
		s.report_prev_felled = _num(rep, "prev_felled")
		s.rate_notice_level = maxi(_int(rep, "rate_level", -1), -1)
	else:
		s.report_quarter = -1
		s.rate_notice_level = -1
	var pl: Dictionary = _dict(d, "player")
	s.player_x = _signed(pl, "x", MAX_COORD)
	s.player_z = _signed(pl, "z", MAX_COORD)
	s.player_yaw = wrapf(_signed(pl, "yaw", 1e6), -PI, PI)
	s.hand = HandFelled.from_dict(d.get("hand_felled", {}))
	s._read_fleet(d)
	var veh: String = _str(pl.get("vehicle", ""))
	s.player_vehicle = veh if s.fleet_owned.has(veh) else ""
	return s


## Entfernt alles, was zu den aktuellen Spieldaten nicht passt (unbekannte IDs,
## Indizes außerhalb des Bereichs, ungültige Entweder-oder-Optionen, Überfällung).
func sanitize(defs: Defs) -> void:
	tool_level = clampi(tool_level, 0, maxi(defs.tools.size() - 1, 0))
	refinement_level = clampi(refinement_level, 0, maxi(defs.refinements.size() - 1, 0))
	felled = minf(felled, defs.target_trees)
	for k: String in bought.keys():
		if defs.get_producer(k) == null:
			bought.erase(k)
	for k: String in produced.keys():
		if defs.get_producer(k) == null:
			produced.erase(k)
	for k: String in upgrades.keys():
		if defs.get_upgrade(k) == null:
			upgrades.erase(k)
	for k: String in choices.keys():
		var c: Defs.ChoiceDef = defs.get_choice(k)
		var valid: bool = false
		if c != null:
			for o: Defs.UpgradeDef in c.options:
				valid = valid or o.id == choices[k]
		if not valid:
			choices.erase(k)
	if resistance_kind != "" and defs.get_resistance_kind(resistance_kind) == null:
		resistance_kind = ""
	if resistance_kind == "":
		resistance_left_s = 0.0
	var landmark_ids: Dictionary[String, bool] = {}
	for l: Defs.LandmarkDef in defs.landmarks:
		landmark_ids[l.id] = true
	for k: String in landmark_times.keys():
		if not landmark_ids.has(k):
			landmark_times.erase(k)
	var kept: PackedStringArray = []
	for id: String in fleet_owned:
		if defs.get_vehicle(id) != null:
			kept.append(id)
	fleet_owned = kept
	for id: String in fleet_parked.keys():
		if not fleet_owned.has(id):
			fleet_parked.erase(id)
	if not fleet_owned.has(player_vehicle):
		player_vehicle = ""


static func _num(d: Dictionary, key: Variant) -> float:
	var v: Variant = d.get(key, 0.0)
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return 0.0
	var f: float = v
	if not is_finite(f) or f < 0.0:
		return 0.0
	return f


## Zahl mit Vorzeichen, begrenzt auf ±[param limit]; kaputte Werte werden 0.
static func _signed(d: Dictionary, key: Variant, limit: float) -> float:
	var v: Variant = d.get(key, 0.0)
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return 0.0
	var f: float = v
	if not is_finite(f):
		return 0.0
	return clampf(f, -limit, limit)


static func _int(d: Dictionary, key: Variant, default: int) -> int:
	var v: Variant = d.get(key, default)
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return default
	var f: float = v
	if not is_finite(f) or f < 0.0:
		return default
	return int(minf(floorf(f), float(MAX_COUNT)))


static func _str(v: Variant) -> String:
	if typeof(v) != TYPE_STRING:
		return ""
	var s: String = v
	return s


static func _dict(d: Dictionary, key: String) -> Dictionary:
	var v: Variant = d.get(key, {})
	if typeof(v) != TYPE_DICTIONARY:
		return {}
	var out: Dictionary = v
	return out
