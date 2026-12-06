class_name CompanyState
extends RefCounted
## Zustand der Firma (Paket B2, `docs/PLAN_BASIS.md` 3.10): alles, was über Welt-Resets und
## Welten hinweg bleibt: Kapital, Umsatz, Spielzeit, Werkzeug, Upgrades, Wahrzeichen, Berichte,
## Finale und Zähler, Fuhrpark, Fortschritt (Titel, Händler-Besitz, Personal, Markierungen),
## Himmel, Gegenwind und Waldbörse. Welt-Dinge stehen im [WorldRun], das Werk in [BaseState].
## Reine Daten, keine Logik außer (De-)Serialisierung; Block `company` des Spielstands.
## [GameState] reicht die Felder unter den alten Namen durch (`state.capital` usw.).

## Startwert des eigenen Zufalls der Waldbörse-Wetten.
const DEFAULT_BOURSE_SEED: int = 0x424F5253

var capital: float = 0.0
## Insgesamt verdientes Kapital (Statistik).
var total_earned: float = 0.0
## Gespielte Zeit in Sekunden (live, ohne Offline-Zeit).
var play_time_s: float = 0.0
var clicks: int = 0
## Index des aktuellen Klick-Werkzeugs (0 = K1).
var tool_level: int = 0
## Gekaufte Werkzeuge (Indizes in tools, [ToolKit]); K1 gehört von Anfang an dazu.
var owned_tools: Array[int] = [0]
## Index der aktuellen Veredelungsstufe (0 = Brennholz).
var refinement_level: int = 0
## Gekaufte Upgrades (ID -> true).
var upgrades: Dictionary[String, bool] = {}
## Verbleibende Sekunden des Umweltprüfer-Bonus.
var inspector_bonus_s: float = 0.0
## Aktiver Widerstand (Art-ID) oder "".
var resistance_kind: String = ""
## Sekunden bis zum nächsten Auftauchen des Umweltprüfers.
var inspector_next_s: float = 0.0
## Verbleibende Sekunden, die der Umweltprüfer noch anklickbar ist (0 = nicht sichtbar).
var inspector_visible_s: float = 0.0
## Sekunden bis zum nächsten Widerstand.
var resistance_next_s: float = 0.0
## Restzeit eines Widerstands, der sich von selbst erledigt (0 = bleibt bis zur Bezahlung).
var resistance_left_s: float = 0.0
## Kettenzug-Finale: Wärmelast 0..1, Restzeit des Kettenrisses, Spielzeit bei der ersten
## Kettenrodung (-1 = noch nicht begonnen), Kettenrisse.
var pull_tension: float = 0.0
var pull_snap_s: float = 0.0
var finale_start_s: float = -1.0
var pull_snaps: int = 0
## Zähler für die Endstatistik: Umweltprüfer-Gespräche, Widerstände insgesamt und bezahlt.
var inspector_bribes: int = 0
var resistances_faced: int = 0
var resistances_paid: int = 0
## Erreichte Wahrzeichen bzw. Erfolge: ID -> Spielzeit beim Erreichen.
var landmark_times: Dictionary[String, float] = {}
## Abgeschlossene Quartale (-1 = noch nicht eingerichtet) und Stände zu Quartalsbeginn.
var report_quarter: int = 0
var report_base_felled: float = 0.0
var report_base_earned: float = 0.0
var report_prev_felled: float = 0.0
## Bereits gemeldete Raten-Meldungen (-1 = noch nicht eingerichtet).
var rate_notice_level: int = 0
## Fahrzeug-Instanzen (Instanz-ID -> [VehicleInstance]); der Besitz steht in [member fleet_owned].
var vehicles: Dictionary[String, VehicleInstance] = {}
## Fuhrpark ([Fleet]): vom Konzern besessene Modelle in Kaufreihenfolge, Rodungsradius des
## Feldbüros (0 = keins) und seine Richtung vom Ursprung (rad).
var fleet_owned: PackedStringArray = []
var field_office_rho: float = 0.0
var field_office_angle: float = 0.0
## Fortschritt: Titel, Händler-Besitz, Personal, Markierungen ([ProgressState]).
var progress: ProgressState = ProgressState.new()
## Tageszeit und Wetter ([SkyState]) und Gegenwind ([IncidentState]).
var sky: SkyState = SkyState.new()
var incidents: IncidentState = IncidentState.new()
## Waldbörse (M5.7 Teil 7): eigener Zufall und offene Wetten.
var bourse_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var bourse_bets: Array = []
## Kasino (Raum der Basis): eigener Zufall, Blackjack-Hand, Zähler ([CasinoState]).
var casino: CasinoState = CasinoState.new()


func _init() -> void:
	bourse_rng.seed = DEFAULT_BOURSE_SEED


## JSON-taugliche Darstellung (Block `company`).
func to_dict() -> Dictionary:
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
	var owned: Array = []
	for id: String in fleet_owned:
		owned.append(id)
	var out: Dictionary = {
		"capital": capital,
		"total_earned": total_earned,
		"play_time_s": play_time_s,
		"clicks": clicks,
		"tool_level": tool_level,
		"owned_tools": owned_tools.duplicate(),
		"refinement_level": refinement_level,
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
		"landmark_times": landmarks_out,
		"report":
		{
			"quarter": report_quarter,
			"base_felled": report_base_felled,
			"base_earned": report_base_earned,
			"prev_felled": report_prev_felled,
			"rate_level": rate_notice_level,
		},
		"fleet":
		{"owned": owned, "office_rho": field_office_rho, "office_angle": field_office_angle},
		"vehicles": _vehicles_array(),
		"bourse":
		{
			"rng_seed": GameState.hex64(bourse_rng.seed),
			"rng_state": GameState.hex64(bourse_rng.state),
			"bets": bourse_bets.duplicate(true),
		},
		"progress": progress.to_dict(),
		"sky": sky.to_dict(),
	}
	var inc: Dictionary = incidents.to_dict()
	if not inc.is_empty():
		out["incidents"] = inc
	# Wie der Gegenwind: Der Block steht nur im Spielstand, wenn das Kasino benutzt wurde.
	if not casino.is_pristine():
		out["casino"] = casino.to_dict()
	return out


## Fahrzeug-Instanz-IDs sortiert (stabile Reihenfolge für Spielstand, Hash und Darstellung).
func vehicle_ids() -> PackedStringArray:
	var ids: PackedStringArray = PackedStringArray(vehicles.keys())
	ids.sort()
	return ids


func _vehicles_array() -> Array:
	var out: Array = []
	for id: String in vehicle_ids():
		out.append(vehicles[id].to_array())
	return out


## Liest die Firma tolerant (fehlende oder kaputte Felder fallen auf Standardwerte).
static func from_dict(d: Dictionary) -> CompanyState:
	var s: CompanyState = CompanyState.new()
	s.capital = GameState._num(d, "capital")
	s.total_earned = GameState._num(d, "total_earned")
	s.play_time_s = GameState._num(d, "play_time_s")
	s.clicks = GameState._int(d, "clicks", 0)
	s.tool_level = GameState._int(d, "tool_level", 0)
	s.owned_tools = ToolKit.read(d.get("owned_tools", null), s.tool_level)
	s.refinement_level = GameState._int(d, "refinement_level", 0)
	s.inspector_bonus_s = GameState._num(d, "inspector_bonus_s")
	s.resistance_kind = GameState._str(d.get("resistance_kind", ""))
	s.inspector_next_s = GameState._num(d, "inspector_next_s")
	s.inspector_visible_s = GameState._num(d, "inspector_visible_s")
	s.resistance_next_s = GameState._num(d, "resistance_next_s")
	s.resistance_left_s = GameState._num(d, "resistance_left_s")
	var fin: Dictionary = GameState._dict(d, "finale")
	s.pull_tension = minf(GameState._num(fin, "heat"), 1.0)
	s.pull_snap_s = GameState._num(fin, "shutdown_s")
	# Fehlt der Wert oder ist er negativ, gilt das Finale als nicht begonnen.
	var start_v: Variant = fin.get("start_s", -1.0)
	var started: bool = typeof(start_v) == TYPE_FLOAT or typeof(start_v) == TYPE_INT
	var start_f: float = start_v if started else -1.0
	s.finale_start_s = GameState._num(fin, "start_s") if start_f >= 0.0 else -1.0
	s.pull_snaps = GameState._int(fin, "shutdowns", 0)
	var cnt: Dictionary = GameState._dict(d, "counters")
	s.inspector_bribes = GameState._int(cnt, "inspector_bribes", 0)
	s.resistances_faced = GameState._int(cnt, "resistances_faced", 0)
	s.resistances_paid = GameState._int(cnt, "resistances_paid", 0)
	var up: Variant = d.get("upgrades", [])
	if typeof(up) == TYPE_ARRAY:
		for v: Variant in up as Array:
			if typeof(v) == TYPE_STRING:
				s.upgrades[str(v)] = true
	var lt: Dictionary = GameState._dict(d, "landmark_times")
	for k: Variant in lt:
		# Negative Zeiten stehen für „still nachgetragen, Zeitpunkt unbekannt“.
		var raw: Variant = lt[k]
		var unknown: bool = false
		if typeof(raw) == TYPE_FLOAT or typeof(raw) == TYPE_INT:
			var t: float = raw
			unknown = is_finite(t) and t < 0.0
		s.landmark_times[str(k)] = Achievements.UNKNOWN_TIME if unknown else GameState._num(lt, k)
	if d.has("report") and typeof(d["report"]) == TYPE_DICTIONARY:
		var rep: Dictionary = GameState._dict(d, "report")
		s.report_quarter = GameState._int(rep, "quarter", 0)
		s.report_base_felled = GameState._num(rep, "base_felled")
		s.report_base_earned = GameState._num(rep, "base_earned")
		s.report_prev_felled = GameState._num(rep, "prev_felled")
		s.rate_notice_level = maxi(GameState._int(rep, "rate_level", -1), -1)
	else:
		s.report_quarter = -1
		s.rate_notice_level = -1
	s._read_fleet(d)
	var bo: Dictionary = GameState._dict(d, "bourse")
	s.bourse_rng.seed = GameState.from_hex64(bo.get("rng_seed", ""), DEFAULT_BOURSE_SEED)
	if typeof(bo.get("rng_state")) == TYPE_STRING:
		s.bourse_rng.state = GameState.from_hex64(bo["rng_state"], 0)
	var bets: Variant = bo.get("bets", [])
	s.bourse_bets = GameState._ints(bets) if typeof(bets) == TYPE_ARRAY else []
	s.casino = CasinoState.from_dict(GameState._dict(d, "casino"))
	s.progress = ProgressState.from_dict(GameState._dict(d, "progress"))
	s.sky = SkyState.from_dict(GameState._dict(d, "sky"))
	s.incidents = IncidentState.from_dict(d.get("incidents", null))
	return s


func _read_fleet(d: Dictionary) -> void:
	var fl: Dictionary = GameState._dict(d, "fleet")
	var owned: Variant = fl.get("owned", [])
	if typeof(owned) == TYPE_ARRAY:
		for v: Variant in owned as Array:
			var id: String = GameState._str(v)
			if id != "" and not fleet_owned.has(id):
				fleet_owned.append(id)
	field_office_rho = minf(GameState._num(fl, "office_rho"), GameState.MAX_COORD)
	field_office_angle = wrapf(GameState._signed(fl, "office_angle", 1e6), -PI, PI)
	var arr: Variant = d.get("vehicles", [])
	if typeof(arr) == TYPE_ARRAY:
		for e: Variant in arr as Array:
			var v: VehicleInstance = VehicleInstance.from_array(e)
			if v != null and not vehicles.has(v.id) and vehicles.size() < Fleet.MAX_INSTANCES:
				vehicles[v.id] = v
