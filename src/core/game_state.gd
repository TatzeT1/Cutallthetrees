class_name GameState
extends RefCounted
## Serialisierbares Datenmodell eines Spielstands (Plan 3.3). Reine Daten, keine Logik außer
## (De-)Serialisierung und Bereinigung. Zeit wird nie selbst gelesen, sondern von außen gesetzt
## (z. B. [member last_saved_unix] durch den SaveManager).
##
## Seit Paket B2 (Basis & Welten, `docs/PLAN_BASIS.md` 3.10) hält [GameState] nur noch die Blöcke:
## [member company] ([CompanyState], bleibt über Resets und Welten), [member base] ([BaseState],
## ein Werk, Räume, Röhre), [member worlds] (je Welt ein [WorldRun]), die Spieler ([PlayerState]
## mit Ort [member PlayerState.loc]) und den Takt ([member sim_tick], [member rng]). Die alten
## Feldnamen (`state.capital`, `state.felled`, `state.bought`, `state.works` ...) bleiben als
## Durchreichen erhalten: Firma-Felder gehen an [member company], Welt-Felder an den **aktiven**
## Lauf ([method run]), `works` an die Basis. So bleiben Aufrufer und Tests unverändert; neuer Code
## adressiert die Blöcke direkt.
##
## [method to_dict] liefert nur JSON-taugliche Typen (Dictionary, Array, String, float, int, bool).
## [method from_dict] ist tolerant: fehlende oder kaputte Felder fallen auf Standardwerte zurück,
## damit ein beschädigter Spielstand nie abstürzt.

const SAVE_VERSION: int = 11
## Startwert des Ereignis-Zufalls eines neuen Spiels (R5: nicht aus der Uhr; Zustand im
## Spielstand). Tools und Tests setzen eigene Seeds über [method reseed].
const DEFAULT_RNG_SEED: int = 0x4B41484C
## Startwert des eigenen Zufalls der Waldbörse-Wetten.
const DEFAULT_BOURSE_SEED: int = CompanyState.DEFAULT_BOURSE_SEED
## Größter Betrag einer Spieler-Koordinate beim Laden (m; weit jenseits des Amazonas).
const MAX_COORD: float = 1.0e7
## Obergrenze für Stückzahlen beim Laden (Schutz vor absurden Werten).
const MAX_COUNT: int = 1_000_000_000
## Höchstzahl Welt-Läufe beim Laden.
const MAX_WORLDS: int = DefsWorlds.MAX_WORLDS

var version: int = SAVE_VERSION
## Unix-Zeit des letzten Speicherns (vom Aufrufer gesetzt).
var last_saved_unix: float = 0.0
## Firma, Basis und Welt-Läufe (Welt-ID -> [WorldRun]; nur freigeschaltete Welten).
var company: CompanyState = CompanyState.new()
var base: BaseState = BaseState.new()
var worlds: Dictionary[String, WorldRun] = {}
## ID der aktiven Welt: auf ihren Lauf zeigen die Durchreichen (`state.felled`, `state.bought` ...).
var active_world: String = DefsWorlds.DEFAULT_ID
## Spieler (M5.6, `docs/MULTIPLAYER.md` R3/R10): Spieler-ID -> [PlayerState]; [member host_player]
## ist die ID des Hosts (im Einzelspiel der einzige Spieler).
var players: Dictionary[String, PlayerState] = {}
var host_player: String = PlayerState.DEFAULT_ID
## Nummer der nächsten Fahrzeug-Instanz.
var next_vehicle: int = 1
## Ganzzahliger Simulations-Takt (10 Hz, R8) und laufende Nummer der Ereignisse (R9).
var sim_tick: int = 0
var event_seq: int = 0
## Ereignis-Zufall (Abstände, Widerstandsart) samt laufendem Zustand (R5). Die Simulation der
## Partie benutzt genau diesen Generator ([member Simulation.rng]).
var rng: RandomNumberGenerator = RandomNumberGenerator.new()

# --- Firma (CompanyState), unter den alten Namen durchgereicht ---

var capital: float:
	get:
		return company.capital
	set(v):
		company.capital = v

var total_earned: float:
	get:
		return company.total_earned
	set(v):
		company.total_earned = v

var play_time_s: float:
	get:
		return company.play_time_s
	set(v):
		company.play_time_s = v

var clicks: int:
	get:
		return company.clicks
	set(v):
		company.clicks = v

## Aktives Werkzeug. Setzen = Leiter-Stand (Werkzeuge 0 bis v gehören dem Konzern, v ist aktiv;
## Tests, Simulator); Kauf und Ausrüsten laufen über [ToolKit].
var tool_level: int:
	get:
		return company.tool_level
	set(v):
		ToolKit.set_ladder(company, v)

var refinement_level: int:
	get:
		return company.refinement_level
	set(v):
		company.refinement_level = v

var upgrades: Dictionary[String, bool]:
	get:
		return company.upgrades
	set(v):
		company.upgrades = v

var inspector_bonus_s: float:
	get:
		return company.inspector_bonus_s
	set(v):
		company.inspector_bonus_s = v

var resistance_kind: String:
	get:
		return company.resistance_kind
	set(v):
		company.resistance_kind = v

var inspector_next_s: float:
	get:
		return company.inspector_next_s
	set(v):
		company.inspector_next_s = v

var inspector_visible_s: float:
	get:
		return company.inspector_visible_s
	set(v):
		company.inspector_visible_s = v

var resistance_next_s: float:
	get:
		return company.resistance_next_s
	set(v):
		company.resistance_next_s = v

var resistance_left_s: float:
	get:
		return company.resistance_left_s
	set(v):
		company.resistance_left_s = v

var pull_tension: float:
	get:
		return company.pull_tension
	set(v):
		company.pull_tension = v

var pull_snap_s: float:
	get:
		return company.pull_snap_s
	set(v):
		company.pull_snap_s = v

var finale_start_s: float:
	get:
		return company.finale_start_s
	set(v):
		company.finale_start_s = v

var pull_snaps: int:
	get:
		return company.pull_snaps
	set(v):
		company.pull_snaps = v

var inspector_bribes: int:
	get:
		return company.inspector_bribes
	set(v):
		company.inspector_bribes = v

var resistances_faced: int:
	get:
		return company.resistances_faced
	set(v):
		company.resistances_faced = v

var resistances_paid: int:
	get:
		return company.resistances_paid
	set(v):
		company.resistances_paid = v

var landmark_times: Dictionary[String, float]:
	get:
		return company.landmark_times
	set(v):
		company.landmark_times = v

var report_quarter: int:
	get:
		return company.report_quarter
	set(v):
		company.report_quarter = v

var report_base_felled: float:
	get:
		return company.report_base_felled
	set(v):
		company.report_base_felled = v

var report_base_earned: float:
	get:
		return company.report_base_earned
	set(v):
		company.report_base_earned = v

var report_prev_felled: float:
	get:
		return company.report_prev_felled
	set(v):
		company.report_prev_felled = v

var rate_notice_level: int:
	get:
		return company.rate_notice_level
	set(v):
		company.rate_notice_level = v

var vehicles: Dictionary[String, VehicleInstance]:
	get:
		return company.vehicles
	set(v):
		company.vehicles = v

var fleet_owned: PackedStringArray:
	get:
		return company.fleet_owned
	set(v):
		company.fleet_owned = v

var field_office_rho: float:
	get:
		return company.field_office_rho
	set(v):
		company.field_office_rho = v

var field_office_angle: float:
	get:
		return company.field_office_angle
	set(v):
		company.field_office_angle = v

var sky: SkyState:
	get:
		return company.sky
	set(v):
		company.sky = v

var incidents: IncidentState:
	get:
		return company.incidents
	set(v):
		company.incidents = v

var bourse_rng: RandomNumberGenerator:
	get:
		return company.bourse_rng
	set(v):
		company.bourse_rng = v

var bourse_bets: Array:
	get:
		return company.bourse_bets
	set(v):
		company.bourse_bets = v

## Kasino-Zufall, Hand und Zähler ([CasinoState]).
var casino: CasinoState:
	get:
		return company.casino
	set(v):
		company.casino = v

# --- aktiver Welt-Lauf (WorldRun), unter den alten Namen durchgereicht ---

var felled: float:
	get:
		return _run.felled
	set(v):
		_run.felled = v

var bought: Dictionary[String, int]:
	get:
		return _run.bought
	set(v):
		_run.bought = v

var produced: Dictionary[String, float]:
	get:
		return _run.produced
	set(v):
		_run.produced = v

var hand: HandFelled:
	get:
		return _run.hand
	set(v):
		_run.hand = v

var hand_logs: HandLogs:
	get:
		return _run.hand_logs
	set(v):
		_run.hand_logs = v

var terrain_edits: Array:
	get:
		return _run.terrain_edits
	set(v):
		_run.terrain_edits = v

var inspector_x: float:
	get:
		return _run.inspector_x
	set(v):
		_run.inspector_x = v

var inspector_z: float:
	get:
		return _run.inspector_z
	set(v):
		_run.inspector_z = v

var inspector_yaw: float:
	get:
		return _run.inspector_yaw
	set(v):
		_run.inspector_yaw = v

var inspector_player: String:
	get:
		return _run.inspector_player
	set(v):
		_run.inspector_player = v

var inspector_count: int:
	get:
		return _run.inspector_count
	set(v):
		_run.inspector_count = v

var world_seed: int:
	get:
		return _run.seed_value
	set(v):
		_run.seed_value = v

var concession_expansions: int:
	get:
		return _run.expansions
	set(v):
		_run.expansions = v

## Fortschritt (Titel, Händler-Besitz, Personal, Markierungen; [ProgressState]): Polter und
## HR-Tafel zeigen auf den aktiven Welt-Lauf.
var progress: ProgressState:
	get:
		return company.progress
	set(v):
		company.progress = v
		v.run = _run
## Das Werk der Basis ([FactoryWorks]); null = noch nichts gebaut. [member BaseState.factory_raw]
## hält den geladenen Block, bis [method sanitize] mit den Spieldaten das Werk baut.
var works: FactoryWorks:
	get:
		return base.works
	set(v):
		base.works = v
var _run: WorldRun = null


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
	var wid: String = defs.default_world_id()
	s.worlds.clear()
	s.worlds[wid] = WorldRun.create(wid, defs.get_world(wid).seed_value)
	s.active_world = wid
	s._bind()
	return s


func _init() -> void:
	rng.seed = DEFAULT_RNG_SEED
	worlds[active_world] = WorldRun.create(active_world)
	_bind()
	ensure_host()


## Setzt den Ereignis-Zufall neu (Tools, Tests, Simulator-Profile).
func reseed(p_seed: int) -> void:
	rng.seed = p_seed


# --- Welten -------------------------------------------------------------------------------


## Lauf der aktiven Welt.
func run() -> WorldRun:
	return _run


## Lauf der Welt [param id] oder null (nicht freigeschaltet).
func world_run(id: String) -> WorldRun:
	return worlds.get(id, null)


## Freigeschaltete Welten, sortiert (stabile Reihenfolge für Takt, Spielstand und Hash).
func world_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray(worlds.keys())
	ids.sort()
	return ids


## Schaltet die Durchreichen auf die Welt [param id] um (für den Takt aller Läufe; false, wenn
## sie nicht freigeschaltet ist). Wer umschaltet, stellt die vorige Welt wieder her.
func activate_world(id: String) -> bool:
	if not worlds.has(id):
		return false
	active_world = id
	_bind()
	return true


## Schaltet die Welt [param id] frei (neuer Lauf mit dem Seed der Definition); gibt den Lauf zurück.
func unlock_world(defs: Defs, id: String) -> WorldRun:
	if worlds.has(id):
		return worlds[id]
	var def: DefsWorlds.WorldEntry = defs.get_world(id)
	if def == null or worlds.size() >= MAX_WORLDS:
		return null
	var w: WorldRun = WorldRun.create(id, def.seed_value)
	worlds[id] = w
	return w


func _bind() -> void:
	if not worlds.has(active_world):
		active_world = str(worlds.keys()[0]) if not worlds.is_empty() else DefsWorlds.DEFAULT_ID
	if worlds.is_empty():
		worlds[active_world] = WorldRun.create(active_world)
	_run = worlds[active_world]
	company.progress.run = _run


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
	return hand.pattern_value(conc.world_felled(felled), notch_total())


## Fahrzeug-Instanz [param id] oder null.
func vehicle(id: String) -> VehicleInstance:
	return vehicles.get(id, null)


## Instanz-IDs sortiert (stabile Reihenfolge für Spielstand, Hash und Darstellung).
func vehicle_ids() -> PackedStringArray:
	return company.vehicle_ids()


## Zustands-Hash (`docs/MULTIPLAYER.md` 4.8): SHA-256 über die kanonische Serialisierung der
## Töpfe Firma, Basis, Welten und Spieler (sortierte Schlüssel, volle Genauigkeit). Ausgenommen
## sind die Körper (Position und Blick der Spieler samt gemerkter Lage je Ort, Lage besetzter
## Fahrzeuge; meldet der Client selbst) und die Speicherzeit.
func digest() -> String:
	var d: Dictionary = to_dict()
	d.erase("last_saved_unix")
	var pl: Dictionary = d["players"]
	for id: Variant in pl:
		var pd: Dictionary = pl[id]
		pd.erase("x")
		pd.erase("z")
		pd.erase("yaw")
		pd.erase("base_pos")
		pd.erase("world_pos")
		# Eingaben wie die Lage (M5.8): Sprint-Bit und Takt der letzten Bewegung. Ihre Wirkung
		# (SP, XP) steht in den übrigen Charakter-Feldern.
		var ch: Variant = pd.get("char", null)
		if typeof(ch) == TYPE_DICTIONARY:
			(ch as Dictionary).erase("run")
			(ch as Dictionary).erase("move_tick")
	var veh: Array = (d["company"] as Dictionary)["vehicles"]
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


## JSON-taugliche Darstellung: Blöcke `company`, `players`, `base`, `worlds`, `sim` und
## `active_world` (`docs/PLAN_BASIS.md` 3.10).
func to_dict() -> Dictionary:
	var wd: Dictionary = {}
	for id: String in world_ids():
		wd[id] = worlds[id].to_dict()
	return {
		"version": version,
		"last_saved_unix": last_saved_unix,
		"host_player": host_player,
		"company": company.to_dict(),
		"players": _players_dict(),
		"base": base.to_dict(),
		"worlds": wd,
		"sim":
		{
			"tick": sim_tick,
			"event_seq": event_seq,
			"rng_seed": hex64(rng.seed),
			"rng_state": hex64(rng.state),
			"next_vehicle": next_vehicle,
		},
		"active_world": active_world,
	}


func _players_dict() -> Dictionary:
	var out: Dictionary = {}
	for id: String in players:
		out[id] = players[id].to_dict()
	return out


static func hex64(v: int) -> String:
	var b: PackedByteArray = PackedByteArray()
	b.resize(8)
	b.encode_s64(0, v)
	return b.hex_encode()


## Ganzzahl aus [method hex64]; [param fallback] bei kaputtem Text.
static func from_hex64(v: Variant, fallback: int) -> int:
	if typeof(v) != TYPE_STRING:
		return fallback
	var t: String = v
	if t.length() != 16 or not t.is_valid_hex_number(false):
		return fallback
	return t.hex_decode().decode_s64(0)


## Baut einen Spielstand aus einem Dictionary (z. B. aus JSON). Tolerant gegenüber
## fehlenden Feldern und falschen Typen; negative oder nicht endliche Zahlen werden 0.
static func from_dict(d: Dictionary) -> GameState:
	var s: GameState = GameState.new()
	s.version = _int(d, "version", SAVE_VERSION)
	s.last_saved_unix = _num(d, "last_saved_unix")
	s.company = CompanyState.from_dict(_dict(d, "company"))
	s.base = BaseState.from_dict(d.get("base", null))
	s._read_worlds(d)
	s._read_players(d)
	s._read_sim(d)
	s._bind()
	return s


## Welt-Läufe (nur freigeschaltete) und die aktive Welt; ohne Einträge gilt der Standard-Lauf.
func _read_worlds(d: Dictionary) -> void:
	worlds.clear()
	var wd: Dictionary = _dict(d, "worlds")
	for k: Variant in wd:
		var id: String = str(k)
		if PlayerState.is_valid_id(id) and worlds.size() < MAX_WORLDS:
			worlds[id] = WorldRun.from_dict(id, wd[k])
	if worlds.is_empty():
		worlds[DefsWorlds.DEFAULT_ID] = WorldRun.create(DefsWorlds.DEFAULT_ID)
	var aw: String = _str(d.get("active_world", ""))
	active_world = aw if worlds.has(aw) else world_ids()[0]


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
	var sim: Dictionary = _dict(d, "sim")
	sim_tick = _int(sim, "tick", 0)
	event_seq = _int(sim, "event_seq", 0)
	next_vehicle = maxi(_int(sim, "next_vehicle", 1), 1)
	for id: String in vehicles:
		if id.begins_with("v") and id.substr(1).is_valid_int():
			next_vehicle = maxi(next_vehicle, id.substr(1).to_int() + 1)
	rng.seed = from_hex64(sim.get("rng_seed", ""), DEFAULT_RNG_SEED)
	var st: int = from_hex64(sim.get("rng_state", ""), 0)
	if sim.has("rng_state") and typeof(sim["rng_state"]) == TYPE_STRING:
		rng.state = st


## Entfernt alles, was zu den aktuellen Spieldaten nicht passt (unbekannte IDs,
## Indizes außerhalb des Bereichs, Überfällung), prüft Welten und Orte und legt das Werk aus
## dem Basis-Block an.
func sanitize(defs: Defs) -> void:
	ToolKit.sanitize(defs, company)
	refinement_level = clampi(refinement_level, 0, maxi(defs.refinements.size() - 1, 0))
	_sanitize_worlds(defs)
	if resistance_kind != "" and defs.get_resistance_kind(resistance_kind) == null:
		resistance_kind = ""
	if resistance_kind == "":
		resistance_left_s = 0.0
	for k: String in upgrades.keys():
		if defs.get_upgrade(k) == null:
			upgrades.erase(k)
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
	var classes: int = defs.world.tree_classes.size()
	for p: PlayerState in players.values():
		p.logs = HandLogs.sanitize_codes(p.logs, classes)
		p.truck_logs = HandLogs.sanitize_codes(p.truck_logs, classes)
		if not _loc_ok(p.loc):
			p.loc = PlayerState.LOC_BASE
		for k: String in p.world_pos.keys():
			if not worlds.has(k):
				p.world_pos.erase(k)
	_sanitize_progress(defs)
	_sanitize_base(defs)
	_load_works(defs)


## Basis (Paket B4): unbekannte Räume fallen weg, der Start-Raum bleibt offen, die Stufe liegt in
## den Daten. Ohne Abschnitt `base` (kleine Test-Daten) bleibt alles, wie geladen.
func _sanitize_base(defs: Defs) -> void:
	var bd: DefsBase.BaseDef = defs.base
	if bd.rooms.is_empty():
		return
	var kept: PackedStringArray = []
	for id: String in base.rooms:
		if bd.room(id) != null and not kept.has(id):
			kept.append(id)
	if not kept.has(bd.start_room):
		kept.insert(0, bd.start_room)
	# Gratis-Räume ohne Voraussetzung (Starträume) sind immer offen.
	for r: DefsBase.RoomDef in bd.rooms:
		if r.price <= 0.0 and r.requires.is_empty() and not kept.has(r.id):
			kept.append(r.id)
	base.rooms = kept
	if not bd.stages.is_empty():
		base.stage = clampi(base.stage, 1, bd.stages.size())


## Welten: unbekannte oder gesperrte Einträge fallen weg (mindestens der Standard-Lauf bleibt),
## je Lauf Produzenten, Zähler und Handholz bereinigen.
func _sanitize_worlds(defs: Defs) -> void:
	for id: String in worlds.keys():
		var def: DefsWorlds.WorldEntry = defs.get_world(id)
		if def == null or not def.active:
			worlds.erase(id)
	if worlds.is_empty():
		var wid: String = defs.default_world_id()
		worlds[wid] = WorldRun.create(wid, defs.get_world(wid).seed_value)
	if not worlds.has(active_world):
		active_world = world_ids()[0]
	_bind()
	for id: String in worlds:
		var w: WorldRun = worlds[id]
		var def: DefsWorlds.WorldEntry = defs.get_world(id)
		if not progress.endless:
			w.felled = minf(w.felled, def.target(defs))
		w.run_base_felled = minf(w.run_base_felled, w.felled)
		for k: String in w.bought.keys():
			if defs.get_producer(k) == null:
				w.bought.erase(k)
		for k: String in w.produced.keys():
			if defs.get_producer(k) == null:
				w.produced.erase(k)
		var classes: int = def.def.tree_classes.size()
		w.hand_logs.sanitize(classes)
		var h: DefsProgress.HaulersDef = defs.progress.haulers
		if h.enabled and not h.kinds.is_empty():
			var crews: Dictionary = {}
			for k: DefsProgress.HaulerKind in h.kinds:
				var n: int = mini(w.piles.crews.get(k.id, 0) as int, k.max_count)
				if n > 0:
					crews[k.id] = n
			w.piles.crews = crews


## true, wenn der Ort [param loc] existiert (Basis oder freigeschaltete Welt).
func _loc_ok(loc: String) -> bool:
	if loc == PlayerState.LOC_BASE:
		return true
	return (
		PlayerState.is_valid_loc(loc)
		and worlds.has(loc.substr(PlayerState.LOC_WORLD_PREFIX.length()))
	)


## Unbekannte Artikel, Geräte und Buffs entfernen.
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


## Baut das Werk aus dem Basis-Block (`base.factory`) und bucht dessen Erstattung.
func _load_works(defs: Defs) -> void:
	if not FactoryPricing.f3(defs) or works != null:
		return
	if not base.factory_raw.is_empty():
		var w: FactoryWorks = FactoryWorks.from_block(defs.factory3, base.factory_raw)
		capital += w.dropped_refund
		w.dropped_refund = 0.0
		works = w
		base.factory_raw = {}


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


## Kopie roher Listen mit ganzzahligen Zahlen als int: JSON liefert jede Zahl als float, der
## Zustands-Hash soll nach dem Rundlauf aber gleich bleiben.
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
