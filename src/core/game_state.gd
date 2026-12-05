class_name GameState
extends RefCounted
## Serialisierbares Datenmodell eines Spielstands (Plan 3.3). Reine Daten, keine Logik
## außer (De-)Serialisierung und Bereinigung. Zeit wird nie selbst gelesen, sondern
## von außen gesetzt (z. B. [member last_saved_unix] durch den SaveManager).
##
## [method to_dict] liefert nur JSON-taugliche Typen (Dictionary, Array, String,
## float, int, bool). [method from_dict] ist tolerant: fehlende oder kaputte Felder
## fallen auf Standardwerte zurück, damit ein beschädigter Spielstand nie abstürzt.

const SAVE_VERSION: int = 10
## Startwert des Ereignis-Zufalls eines neuen Spiels (R5: nicht aus der Uhr; Zustand im
## Spielstand). Tools und Tests setzen eigene Seeds über [method reseed].
const DEFAULT_RNG_SEED: int = 0x4B41484C
## Startwert des eigenen Zufalls der Waldbörse-Wetten (M5.7 Teil 7; Datenmodell seit Teil 1).
const DEFAULT_BOURSE_SEED: int = 0x424F5253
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
## Aktives Kettenzug-Finale (Plan 2.6): Wärmelast 0..1, Restzeit der Kettenriss,
## Spielzeit bei der ersten Kettenrodung (-1 = Finale noch nicht begonnen), Kettenrisse.
var pull_tension: float = 0.0
var pull_snap_s: float = 0.0
var finale_start_s: float = -1.0
var pull_snaps: int = 0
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
## Spieler (M5.6, Version 3, `docs/MULTIPLAYER.md` R3/R10): Spieler-ID -> [PlayerState];
## [member host_player] ist die ID des Hosts (im Einzelspiel der einzige Spieler).
var players: Dictionary[String, PlayerState] = {}
var host_player: String = PlayerState.DEFAULT_ID
## Fahrzeug-Instanzen (Instanz-ID -> [VehicleInstance]) und die nächste freie Nummer.
var vehicles: Dictionary[String, VehicleInstance] = {}
var next_vehicle: int = 1
## Welt-Seed (Waldlayout, Gelände, Muster; [constant ForestState.DEFAULT_SEED]).
var world_seed: int = ForestState.DEFAULT_SEED
## Konzessions-Erweiterungen (Konzept 0d.5, vorbereitet: ein späterer Skill erhöht den Wert;
## [method Concession.world_trees]).
var concession_expansions: int = 0
## Ganzzahliger Simulations-Takt (10 Hz, R8) und laufende Nummer der Ereignisse (R9).
var sim_tick: int = 0
var event_seq: int = 0
## Ereignis-Zufall (Abstände, Widerstandsart) samt laufendem Zustand (R5). Die Simulation der
## Partie benutzt genau diesen Generator ([member Simulation.rng]).
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Umweltprüfer in der Welt (R3/R5): Ort (Weltmeter), Blickrichtung und Bezugsspieler, gesetzt
## beim Erscheinen; [member inspector_count] zählt die Auftritte (Hash-Eingabe für den Ort).
var inspector_x: float = 0.0
var inspector_z: float = 0.0
var inspector_yaw: float = 0.0
var inspector_player: String = ""
var inspector_count: int = 0
## Von Hand gefällte Bäume abseits der Front ([HandFelled]).
var hand: HandFelled = HandFelled.new()
## Fuhrpark (M5.5 Teil 3, [Fleet]): vom Konzern besessene Modelle in Kaufreihenfolge (die
## Instanzen stehen in [member vehicles]), der Rodungsradius, an dem das Feldbüro steht (0 =
## noch keins), und seine Richtung vom Ursprung (rad, eine Hauptstraße).
var fleet_owned: PackedStringArray = []
var field_office_rho: float = 0.0
var field_office_angle: float = 0.0
## Holzwirtschaft (M5.7, Spielstand v6, `docs/HOLZWIRTSCHAFT.md` 9.3): das Werk (Layout,
## Auslastung je Stufe, Ausgaben), Gelände-Deltas (Teil 6, roh), Handholz (Teil 2, [HandLogs])
## und die Waldbörse-Wetten mit eigenem Zufall (Teil 7). Alles im Topf Konzern/Welt.
var factory: FactoryLayout = FactoryLayout.new()
## Fabrik F3 (M5.9 Paket D, `docs/HOLZWIRTSCHAFT.md` 9.7, 17.1): das Werk der Karte
## (`maps.<karte>.factory`, [FactoryWorks]); null = noch nichts gebaut. [member maps_raw] hält den
## geladenen Block, bis [method sanitize] mit den Spieldaten ihn aufbaut (und andere Karten).
var works: FactoryWorks = null
var maps_raw: Dictionary = {}
var terrain_edits: Array = []
var hand_logs: HandLogs = HandLogs.new()
var bourse_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var bourse_bets: Array = []
## Fortschritt (M5.8 Teil B1, Spielstand v7, `docs/FORTSCHRITT.md` 10.1): Titel, Händler-Besitz
## des Konzerns und reservierte Blöcke für Logistik, Forst, Personal und Gegenwind.
var progress: ProgressState = ProgressState.new()
## Tageszeit und Wetter (M5.13 Punkt 4, [SkyState]): Takt, Episode, Wetter-RNG; Block `sky`.
var sky: SkyState = SkyState.new()
## Gegenwind (M6 Teil 2, [IncidentState]): offene Störungen, Würfel-Takt, RNG; Block `incidents`
## (fehlt, solange nie ein Werk lief: Digest und Spielstandversion bleiben unverändert).
var incidents: IncidentState = IncidentState.new()


## Neuer Spielstand mit den Startwerten aus den Defs.
## [param host_id] = Spieler-ID des Hosts.
static func new_game(defs: Defs, host_id: String = PlayerState.DEFAULT_ID) -> GameState:
	var s: GameState = GameState.new()
	s.capital = defs.start_capital
	s.inspector_next_s = defs.inspector.interval_min_s
	s.resistance_next_s = defs.resistance.first_after_s
	s.host_player = host_id if PlayerState.is_valid_id(host_id) else PlayerState.DEFAULT_ID
	s.players.clear()
	s.ensure_host()
	s.sky = SkyState.initial(defs.sky)
	if Factory.enabled(defs):
		s.factory.latch_left_s = defs.factory.latch_s
	return s


func _init() -> void:
	rng.seed = DEFAULT_RNG_SEED
	bourse_rng.seed = DEFAULT_BOURSE_SEED
	ensure_host()


## Setzt den Ereignis-Zufall neu (Tools, Tests, Simulator-Profile).
func reseed(p_seed: int) -> void:
	rng.seed = p_seed


## Legt den Host-Spieler an, falls er fehlt (ältere oder handgebaute Stände).
func ensure_host() -> void:
	if not PlayerState.is_valid_id(host_player):
		host_player = PlayerState.DEFAULT_ID
	if not players.has(host_player):
		players[host_player] = PlayerState.create(host_player)


## Spieler [param id] oder null.
func player(id: String) -> PlayerState:
	return players.get(id, null)


## Der Host-Spieler (legt ihn bei Bedarf an).
func host() -> PlayerState:
	ensure_host()
	return players[host_player]


## Summe der angefangenen Kerben aller Spieler (fehlt dem Muster, [HandFelled]).
func notch_total() -> float:
	var n: float = 0.0
	for p: PlayerState in players.values():
		n += p.notch
	return n


## Stand der Front fürs Muster (C ohne Hand-Fällungen und Kerben, Ä) ohne Zustandsänderung
## ([method HandFelled.pattern_value]); [param conc] rechnet die Statistik in Weltbäume um.
func pattern_view(conc: Concession) -> float:
	conc.offset = progress.plant_world
	return hand.pattern_value(conc.world_felled(felled), notch_total())


## Fahrzeug-Instanz [param id] oder null.
func vehicle(id: String) -> VehicleInstance:
	return vehicles.get(id, null)


## Instanz-IDs sortiert (stabile Reihenfolge für Spielstand, Hash und Darstellung).
func vehicle_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray(vehicles.keys())
	ids.sort()
	return ids


## Zustands-Hash (`docs/MULTIPLAYER.md` 4.8): SHA-256 über die kanonische Serialisierung der
## Töpfe Konzern/Welt und Spieler (sortierte Schlüssel, volle Genauigkeit). Ausgenommen sind
## die Körper (Position und Blick der Spieler, Lage besetzter Fahrzeuge; meldet der Client
## selbst) und die Speicherzeit.
func digest() -> String:
	var d: Dictionary = to_dict()
	d.erase("last_saved_unix")
	var pl: Dictionary = d["players"]
	for id: Variant in pl:
		var pd: Dictionary = pl[id]
		pd.erase("x")
		pd.erase("z")
		pd.erase("yaw")
		# Eingaben wie die Lage (M5.8): Sprint-Bit und Takt der letzten Bewegung. Ihre Wirkung
		# (SP, XP) steht in den übrigen Charakter-Feldern.
		var ch: Variant = pd.get("char", null)
		if typeof(ch) == TYPE_DICTIONARY:
			(ch as Dictionary).erase("run")
			(ch as Dictionary).erase("move_tick")
	var veh: Array = d["vehicles"]
	for e: Variant in veh:
		var a: Array = e
		if (a[5] as String) != "":
			a[2] = 0.0
			a[3] = 0.0
			a[4] = 0.0
	return JSON.stringify(d, "", true, true).sha256_text()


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
		# Wie beim Laden: nur positive Bestände (sonst wiche der Hash nach dem Rundlauf ab).
		if produced[k] > 0.0:
			produced_out[k] = produced[k]
	var ids: PackedStringArray = []
	for k: String in upgrades:
		ids.append(k)
	ids.sort()
	var upgrades_out: Array = []
	for k: String in ids:
		upgrades_out.append(k)
	var landmarks_out: Dictionary = {}
	for k: String in landmark_times:
		landmarks_out[k] = landmark_times[k]
	var out: Dictionary = {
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
		"inspector_bonus_s": inspector_bonus_s,
		"resistance_kind": resistance_kind,
		"inspector_next_s": inspector_next_s,
		"inspector_visible_s": inspector_visible_s,
		"resistance_next_s": resistance_next_s,
		"resistance_left_s": resistance_left_s,
		"finale":
		{
			"heat": pull_tension,
			"shutdown_s": pull_snap_s,
			"start_s": finale_start_s,
			"shutdowns": pull_snaps,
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
		"host_player": host_player,
		"players": _players_dict(),
		"vehicles": _vehicles_array(),
		"world": {"seed": world_seed, "expansions": concession_expansions},
		"sim":
		{
			"tick": sim_tick,
			"event_seq": event_seq,
			"rng_seed": _hex64(rng.seed),
			"rng_state": _hex64(rng.state),
			"next_vehicle": next_vehicle,
		},
		"inspector_at":
		{
			"x": inspector_x,
			"z": inspector_z,
			"yaw": inspector_yaw,
			"player": inspector_player,
			"count": inspector_count,
		},
		"hand_felled": hand.to_dict(),
		"fleet": _fleet_dict(),
		"factory": _factory_dict(),
		"terrain_edits": terrain_edits.duplicate(true),
		"hand_logs": hand_logs.to_dict(),
		"bourse":
		{
			"rng_seed": _hex64(bourse_rng.seed),
			"rng_state": _hex64(bourse_rng.state),
			"bets": bourse_bets.duplicate(true),
		},
	}
	out.merge(progress.to_dict())
	out["sky"] = sky.to_dict()
	var inc: Dictionary = incidents.to_dict()
	if not inc.is_empty():
		out["incidents"] = inc
	var maps: Dictionary = _maps_dict()
	if not maps.is_empty():
		out["maps"] = maps
	return out


## Block `maps` (Karten mit Werk, `docs/HOLZWIRTSCHAFT.md` 17.1); leer ohne Werk, dann fehlt er
## im Spielstand und der Digest bleibt wie vor Paket D.
func _maps_dict() -> Dictionary:
	var m: Dictionary = maps_raw.duplicate(true)
	if works != null:
		if works.is_empty():
			m.erase(FactoryWorks.MAP_KEY)
		else:
			m[FactoryWorks.MAP_KEY] = {"factory": works.to_block()}
	return m


func _factory_dict() -> Dictionary:
	var d: Dictionary = factory.to_dict()
	var cap_out: Array = []
	for v: float in factory.cap:
		cap_out.append(v)
	# Zwischenergebnis des Fluss-Rechners (für Kopien ohne Spieldaten; beim Laden mit Spieldaten
	# neu gerechnet, [method Factory.sanitize]).
	d["cap"] = cap_out
	d["power"] = [factory.demand_mw, factory.supply_mw, factory.phi]
	return d


func _players_dict() -> Dictionary:
	var out: Dictionary = {}
	for id: String in players:
		out[id] = players[id].to_dict()
	return out


func _vehicles_array() -> Array:
	var out: Array = []
	for id: String in vehicle_ids():
		out.append(vehicles[id].to_array())
	return out


static func _hex64(v: int) -> String:
	var b: PackedByteArray = PackedByteArray()
	b.resize(8)
	b.encode_s64(0, v)
	return b.hex_encode()


## Ganzzahl aus [method _hex64]; [param fallback] bei kaputtem Text.
static func _from_hex64(v: Variant, fallback: int) -> int:
	if typeof(v) != TYPE_STRING:
		return fallback
	var t: String = v
	if t.length() != 16 or not t.is_valid_hex_number(false):
		return fallback
	return t.hex_decode().decode_s64(0)


func _fleet_dict() -> Dictionary:
	var owned: Array = []
	for id: String in fleet_owned:
		owned.append(id)
	return {
		"owned": owned,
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
	field_office_rho = minf(_num(fl, "office_rho"), MAX_COORD)
	field_office_angle = wrapf(_signed(fl, "office_angle", 1e6), -PI, PI)


## Baut einen Spielstand aus einem Dictionary (z. B. aus JSON). Tolerant gegenüber
## fehlenden Feldern und falschen Typen; negative oder nicht endliche Zahlen werden 0.
static func from_dict(pre: Dictionary) -> GameState:
	var d: Dictionary = pre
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
	s.pull_tension = minf(_num(fin, "heat"), 1.0)
	s.pull_snap_s = _num(fin, "shutdown_s")
	# Fehlt der Wert oder ist er negativ (Spielstand von vor M4), gilt das Finale als nicht
	# begonnen.
	var start_v: Variant = fin.get("start_s", -1.0)
	var started: bool = typeof(start_v) == TYPE_FLOAT or typeof(start_v) == TYPE_INT
	var start_f: float = start_v if started else -1.0
	s.finale_start_s = _num(fin, "start_s") if start_f >= 0.0 else -1.0
	s.pull_snaps = _int(fin, "shutdowns", 0)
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
	s.hand = HandFelled.from_dict(d.get("hand_felled", {}))
	s._read_m57(d)
	s._read_fleet(d)
	s._read_players(d)
	s._read_sim(d)
	s.progress = ProgressState.from_dict(d)
	s.sky = SkyState.from_dict(_dict(d, "sky"))
	s.incidents = IncidentState.from_dict(d.get("incidents", null))
	var mp: Variant = d.get("maps", {})
	if typeof(mp) == TYPE_DICTIONARY:
		s.maps_raw = (mp as Dictionary).duplicate(true)
	return s


## Blöcke aus Spielstand v6 (M5.7): Werk, Gelände-Deltas, Handholz, Waldbörse.
func _read_m57(d: Dictionary) -> void:
	factory = FactoryLayout.from_dict(d.get("factory", {}))
	var fd: Dictionary = _dict(d, "factory")
	var cap_v: Variant = fd.get("cap", [])
	if typeof(cap_v) == TYPE_ARRAY:
		var ca: Array = cap_v
		for k: int in mini(ca.size(), factory.cap.size()):
			factory.cap[k] = _num({"v": ca[k]}, "v")
	var pw: Variant = fd.get("power", [])
	if typeof(pw) == TYPE_ARRAY and (pw as Array).size() == 3:
		var pa: Array = pw
		factory.demand_mw = _num({"v": pa[0]}, "v")
		factory.supply_mw = _num({"v": pa[1]}, "v")
		factory.phi = clampf(_num({"v": pa[2]}, "v"), 0.0, 1.0)
	var te: Variant = d.get("terrain_edits", [])
	terrain_edits = _ints(te) if typeof(te) == TYPE_ARRAY else []
	hand_logs = HandLogs.from_dict(d.get("hand_logs", {}))
	var bo: Dictionary = _dict(d, "bourse")
	bourse_rng.seed = _from_hex64(bo.get("rng_seed", ""), DEFAULT_BOURSE_SEED)
	if typeof(bo.get("rng_state")) == TYPE_STRING:
		bourse_rng.state = _from_hex64(bo["rng_state"], 0)
	var bets: Variant = bo.get("bets", [])
	bourse_bets = _ints(bets) if typeof(bets) == TYPE_ARRAY else []


## Kopie roher Listen (Teile 2, 6, 7) mit ganzzahligen Zahlen als int: JSON liefert jede Zahl als
## float, der Zustands-Hash soll nach dem Rundlauf aber gleich bleiben.
static func _ints(v: Variant) -> Variant:
	match typeof(v):
		TYPE_ARRAY:
			var out: Array = []
			for e: Variant in v as Array:
				out.append(_ints(e))
			return out
		TYPE_DICTIONARY:
			var d: Dictionary = {}
			for k: Variant in v as Dictionary:
				d[k] = _ints((v as Dictionary)[k])
			return d
		TYPE_FLOAT:
			var f: float = v
			if is_finite(f) and f == floorf(f) and absf(f) < 9.0e15:
				return int(f)
	return v


func _read_players(d: Dictionary) -> void:
	var hp: String = _str(d.get("host_player", ""))
	host_player = hp if PlayerState.is_valid_id(hp) else PlayerState.DEFAULT_ID
	players.clear()
	var pl: Dictionary = _dict(d, "players")
	for k: Variant in pl:
		var id: String = str(k)
		if PlayerState.is_valid_id(id) and players.size() < Fleet.MAX_PLAYERS_SAVED:
			players[id] = PlayerState.from_dict(id, pl[k])
	ensure_host()
	var arr: Variant = d.get("vehicles", [])
	if typeof(arr) == TYPE_ARRAY:
		for e: Variant in arr as Array:
			var v: VehicleInstance = VehicleInstance.from_array(e)
			if v != null and not vehicles.has(v.id) and vehicles.size() < Fleet.MAX_INSTANCES:
				vehicles[v.id] = v
	# Sitzplätze müssen zueinander passen: ein Spieler sitzt in seiner besetzten Instanz.
	for v: VehicleInstance in vehicles.values():
		var p: PlayerState = player(v.occupant)
		if p == null or p.vehicle != v.id:
			v.occupant = ""
	for p: PlayerState in players.values():
		var v: VehicleInstance = vehicle(p.vehicle)
		if v == null or v.occupant != p.id:
			p.vehicle = ""


func _read_sim(d: Dictionary) -> void:
	var w: Dictionary = _dict(d, "world")
	world_seed = _int(w, "seed", ForestState.DEFAULT_SEED)
	concession_expansions = mini(_int(w, "expansions", 0), HandFelled.MAX_ROTATION)
	var sim: Dictionary = _dict(d, "sim")
	sim_tick = _int(sim, "tick", 0)
	event_seq = _int(sim, "event_seq", 0)
	next_vehicle = maxi(_int(sim, "next_vehicle", 1), 1)
	for id: String in vehicles:
		if id.begins_with("v") and id.substr(1).is_valid_int():
			next_vehicle = maxi(next_vehicle, id.substr(1).to_int() + 1)
	rng.seed = _from_hex64(sim.get("rng_seed", ""), DEFAULT_RNG_SEED)
	var st: int = _from_hex64(sim.get("rng_state", ""), 0)
	if sim.has("rng_state") and typeof(sim["rng_state"]) == TYPE_STRING:
		rng.state = st
	var ia: Dictionary = _dict(d, "inspector_at")
	inspector_x = _signed(ia, "x", MAX_COORD)
	inspector_z = _signed(ia, "z", MAX_COORD)
	inspector_yaw = wrapf(_signed(ia, "yaw", 1e6), -PI, PI)
	inspector_player = _str(ia.get("player", ""))
	inspector_count = _int(ia, "count", 0)


## Entfernt alles, was zu den aktuellen Spieldaten nicht passt (unbekannte IDs,
## Indizes außerhalb des Bereichs, Überfällung) und legt das Werk aus dem Karten-Block an.
func sanitize(defs: Defs) -> void:
	tool_level = clampi(tool_level, 0, maxi(defs.tools.size() - 1, 0))
	refinement_level = clampi(refinement_level, 0, maxi(defs.refinements.size() - 1, 0))
	if not progress.endless:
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
	if resistance_kind != "" and defs.get_resistance_kind(resistance_kind) == null:
		resistance_kind = ""
	if resistance_kind == "":
		resistance_left_s = 0.0
	var landmark_ids: Dictionary[String, bool] = {}
	for l: Defs.LandmarkDef in defs.landmarks:
		landmark_ids[l.id] = true
	for id: String in Endless.achievement_ids(defs):
		landmark_ids[id] = true
	for k: String in landmark_times.keys():
		if not landmark_ids.has(k):
			landmark_times.erase(k)
	var kept: PackedStringArray = []
	for id: String in fleet_owned:
		if defs.get_vehicle(id) != null:
			kept.append(id)
	fleet_owned = kept
	for id: String in vehicles.keys():
		var v: VehicleInstance = vehicles[id]
		if not fleet_owned.has(v.model) or not players.has(v.owner):
			var p: PlayerState = player(v.occupant)
			if p != null:
				p.vehicle = ""
			vehicles.erase(id)
	Fleet.ensure_instances(defs, self)
	Factory.sanitize(defs, self)
	var classes: int = defs.world.tree_classes.size()
	hand_logs.sanitize(classes)
	for p: PlayerState in players.values():
		p.logs = HandLogs.sanitize_codes(p.logs, classes)
		p.truck_logs = HandLogs.sanitize_codes(p.truck_logs, classes)
	_sanitize_progress(defs)
	_load_works(defs)


## Unbekannte Artikel, Geräte und Buffs entfernen; Abholer und Forst-Personal auf ihre Grenzen
## bringen.
func _sanitize_progress(defs: Defs) -> void:
	var pd: DefsProgress.ProgressDef = defs.progress
	var owned_ids: PackedStringArray = []
	for id: String in progress.owned:
		var item: DefsProgress.ShopItemDef = pd.shop_item(id)
		if item != null and item.scope == DefsProgress.SCOPE_COMPANY and not owned_ids.has(id):
			owned_ids.append(id)
	progress.owned = owned_ids
	progress.rank = clampi(progress.rank, 0, maxi(pd.ranks.size() - 1, 0))
	for p: PlayerState in players.values():
		var gear: PackedStringArray = []
		for id: String in p.gear:
			var item: DefsProgress.ShopItemDef = pd.shop_item(id)
			if item != null and item.scope == DefsProgress.SCOPE_PLAYER and not gear.has(id):
				gear.append(id)
		p.gear = gear
		for k: String in p.inv.keys():
			var c: DefsProgress.ConsumableDef = pd.consumable(k)
			if c == null or c.bundle_item != "":
				p.inv.erase(k)
			else:
				p.inv[k] = mini(p.inv[k], c.max_inv)
		if pd.gym_device(p.gym) == null:
			p.gym = ""
		var buffs: Array = []
		for b: Array in p.buffs:
			if pd.buff(b[0] as String) != null:
				buffs.append(b)
		p.buffs = buffs
	var h: DefsProgress.HaulersDef = pd.haulers
	if h.enabled and not h.kinds.is_empty():
		var crews: Dictionary = {}
		for k: DefsProgress.HaulerKind in h.kinds:
			var n: int = mini(progress.piles.crews.get(k.id, 0) as int, k.max_count)
			if n > 0:
				crews[k.id] = n
		progress.piles.crews = crews
	var f: DefsProgress.ForestryDef = pd.forestry
	if f.enabled and not f.kinds.is_empty():
		var staff: Dictionary = {}
		for k: DefsProgress.ForestryKind in f.kinds:
			var n: int = mini(progress.plantation.staff.get(k.id, 0) as int, k.max_count)
			if n > 0:
				staff[k.id] = n
		progress.plantation.staff = staff


## Baut das Werk aus dem Karten-Block (`maps.<karte>.factory`) und bucht dessen Erstattung.
func _load_works(defs: Defs) -> void:
	if not Factory.f3(defs) or works != null:
		return
	var raw: Variant = maps_raw.get(FactoryWorks.MAP_KEY, {})
	if typeof(raw) == TYPE_DICTIONARY and (raw as Dictionary).has("factory"):
		var w: FactoryWorks = FactoryWorks.from_block(defs.factory3, (raw as Dictionary)["factory"])
		capital += w.dropped_refund
		w.dropped_refund = 0.0
		works = w
		maps_raw.erase(FactoryWorks.MAP_KEY)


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
