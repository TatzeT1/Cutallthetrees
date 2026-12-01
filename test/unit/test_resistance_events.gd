extends GutTest
## Widerstands-Ereignisse (M4 Teil C, Plan 2.6): Arten mit eigener Voraussetzung, Arten, die
## sich nach einer Ablaufzeit selbst erledigen, Zähler für die Endstatistik, Ticker-Meldungen
## bei Beginn und Ende, Validator und die Arten in balance.json (Texte, Ton-Regeln).

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const CSV_PATH: String = "res://data/i18n/strings.csv"
const EPS: float = 1e-9

var defs: Defs
var sim: Simulation
var s: GameState


func before_each() -> void:
	defs = Defs.from_dict(_dict_with_kinds())
	assert_eq(defs.errors, PackedStringArray(), "Defs gültig")
	sim = Simulation.new(defs, 5)
	s = GameState.new_game(defs)


## Fixture mit zwei Arten: "court" (immer, bis bezahlt) und "press" (ab 1 × p3, erledigt
## sich nach 100 s, mit Ticker-Meldungen und eigenem Button-Text).
static func _dict_with_kinds() -> Dictionary:
	var d: Dictionary = Fixture.minimal_dict()
	var res: Dictionary = (d["events"] as Dictionary)["resistance"]
	var kinds: Array = res["kinds"]
	(kinds[0] as Dictionary)["ticker_key"] = "TICKER_RES_COURT_START"
	(kinds[0] as Dictionary)["settled_ticker_key"] = "TICKER_RES_COURT_END"
	(
		kinds
		. append(
			{
				"id": "press",
				"name_key": "EVENT_PRESS_NAME",
				"desc_key": "EVENT_PRESS_DESC",
				"pay_key": "EVENT_PRESS_PAY",
				"ticker_key": "TICKER_RES_PRESS_START",
				"settled_ticker_key": "TICKER_RES_PRESS_END",
				"req_producer": "p3",
				"req_count": 1,
				"rate_mult": 0.75,
				"cost_income_seconds": 30.0,
				"min_cost": 50.0,
				"duration_s": 100.0,
			}
		)
	)
	return d


func _assert_error(d: Defs, fragment: String) -> void:
	assert_false(d.is_valid(), "Fehler erwartet: %s" % fragment)
	var found: bool = false
	for e: String in d.errors:
		found = found or e.contains(fragment)
	assert_true(found, "Meldung '%s' nicht in %s" % [fragment, str(d.errors)])


func _csv_de() -> Dictionary[String, String]:
	var de: Dictionary[String, String] = {}
	var f: FileAccess = FileAccess.open(CSV_PATH, FileAccess.READ)
	f.get_csv_line()
	while not f.eof_reached():
		var line: PackedStringArray = f.get_csv_line()
		if line.size() >= 2:
			de[line[0]] = line[1]
	return de


# --- Mechanik -------------------------------------------------------------------------------


func test_parse_kind_fields() -> void:
	var k: Defs.ResistanceKindDef = defs.get_resistance_kind("press")
	assert_eq(k.pay_key, "EVENT_PRESS_PAY")
	assert_eq(k.req_producer, "p3")
	assert_eq(k.duration_s, 100.0)
	assert_eq(defs.get_resistance_kind("court").duration_s, 0.0, "Standard: bis bezahlt")
	for key: String in ["EVENT_PRESS_PAY", "TICKER_RES_PRESS_START", "TICKER_RES_COURT_END"]:
		assert_true(key in defs.referenced_keys(), key)


func test_eligible_kinds_follow_requirements() -> void:
	var ids: PackedStringArray = []
	for k: Defs.ResistanceKindDef in sim.eligible_resistance_kinds(s):
		ids.append(k.id)
	assert_eq(ids, PackedStringArray(["court"]))
	s.bought["p3"] = 1
	assert_eq(sim.eligible_resistance_kinds(s).size(), 2)


func test_random_pick_only_from_eligible_kinds() -> void:
	s.bought["p2"] = 1
	var seen: Dictionary[String, bool] = {}
	for i: int in 30:
		sim.tick(s, 1000.0)
		if s.resistance_kind != "":
			seen[s.resistance_kind] = true
			s.resistance_kind = ""
	assert_eq(seen.keys(), ["court"], "press braucht p3")


func test_start_resistance_and_expiry() -> void:
	s.bought["p1"] = 2  # 1 Baum/s
	assert_false(sim.start_resistance(s, "gibtsnicht"))
	assert_true(sim.start_resistance(s, "press"))
	assert_eq(s.resistance_left_s, 100.0)
	assert_eq(s.resistances_faced, 1)
	s.inspector_next_s = 1e9
	assert_almost_eq(sim.time_to_next_event(s), 100.0, EPS)
	sim.tick(s, 60.0)
	assert_eq(s.resistance_kind, "press")
	assert_almost_eq(s.resistance_left_s, 40.0, 1e-9)
	assert_almost_eq(s.felled, 60.0 * 0.75, 1e-9, "−25 % solange aktiv")
	sim.tick(s, 60.0)
	assert_eq(s.resistance_kind, "", "erledigt sich nach 100 s")
	assert_eq(s.resistance_left_s, 0.0)
	assert_almost_eq(s.felled, 100.0 * 0.75 + 20.0, 1e-9, "danach wieder voll")
	assert_eq(s.resistances_paid, 0, "abgelaufen zählt nicht als bezahlt")


func test_expiry_dt_independent() -> void:
	s.bought["p1"] = 2
	s.inspector_next_s = 1e9
	sim.start_resistance(s, "press")
	var fine: GameState = s.copy()
	sim.tick(s, 150.0)
	for i: int in 1500:
		sim.tick(fine, 0.1)
	assert_almost_eq(fine.felled, s.felled, 1e-6)
	assert_eq(fine.resistance_kind, s.resistance_kind)


func test_pay_resets_and_counts() -> void:
	sim.start_resistance(s, "press")
	s.capital = 1000.0
	assert_true(sim.eco.pay_resistance(s))
	assert_eq(s.resistance_kind, "")
	assert_eq(s.resistance_left_s, 0.0)
	assert_eq(s.resistances_paid, 1)


func test_offline_expires_timed_resistance() -> void:
	s.bought["p1"] = 2
	sim.start_resistance(s, "press")
	sim.integrate_offline(s, 300.0)
	assert_eq(s.resistance_kind, "", "Nachrichtenzyklus läuft in Echtzeit ab")
	sim.start_resistance(s, "court")
	sim.integrate_offline(s, 300.0)
	assert_eq(s.resistance_kind, "court", "bis bezahlt: bleibt offline bestehen")


func test_offline_splits_production_at_resistance_expiry() -> void:
	s.bought["p1"] = 2
	sim.start_resistance(s, "press")
	var left: float = s.resistance_left_s
	var slow: float = sim.eco.trees_per_second(s)
	var probe: GameState = GameState.from_dict(s.to_dict())
	probe.resistance_kind = ""
	probe.resistance_left_s = 0.0
	var fast: float = sim.eco.trees_per_second(probe)
	assert_lt(slow, fast, "Widerstand bremst")
	var eff: float = defs.offline.efficiency
	var r: Simulation.OfflineResult = sim.integrate_offline(s, 300.0)
	var expected: float = slow * left * eff + fast * (300.0 - left) * eff
	assert_almost_eq(r.felled, expected, 1e-6 * expected, "bis zum Ablauf gebremst, danach voll")
	assert_eq(s.resistance_kind, "")
	# Läuft der Widerstand in der Spanne nicht ab, bremst er die ganze Spanne.
	var s2: GameState = GameState.new_game(defs)
	s2.bought["p1"] = 2
	sim.start_resistance(s2, "press")
	var r2: Simulation.OfflineResult = sim.integrate_offline(s2, 50.0)
	assert_almost_eq(r2.felled, slow * 50.0 * eff, 1e-6 * slow * 50.0)
	assert_almost_eq(s2.resistance_left_s, left - 50.0, EPS)


func test_session_ticker_on_start_and_end() -> void:
	var session: GameSession = GameSession.new(defs, s, 1)
	session.sim.start_resistance(s, "court")
	assert_eq(_change(session.refresh()), PackedStringArray(["court", ""]))
	assert_eq(session.ticker.next_key(0), "TICKER_RES_COURT_START")
	# Skilltree schon frei, damit dessen Konzern-Meldung die Ticker-Reihenfolge nicht stört.
	s.progress.tree_unlocked = true
	s.capital = 1e6
	var r: CommandResult = session.apply(GameCommand.pay_resistance())
	assert_true(r.ok)
	assert_eq(_change(r.events), PackedStringArray(["", "court"]))
	assert_eq(session.ticker.next_key(0), "TICKER_RES_COURT_END")
	assert_eq(_change(session.refresh()), PackedStringArray(["", ""]), "keine Änderung")


func test_session_events_expose_pay_key_and_timer() -> void:
	var session: GameSession = GameSession.new(defs, s, 1)
	session.sim.start_resistance(s, "press")
	var e: GameSession.EventStatus = session.events()
	assert_eq(e.resistance_pay_key, "EVENT_PRESS_PAY")
	assert_eq(e.resistance_left_s, 100.0)
	assert_eq(e.resistance_duration_s, 100.0)
	assert_eq(e.resistance_rate_mult, 0.75)


func test_state_round_trip_of_new_fields() -> void:
	sim.start_resistance(s, "press")
	s.resistance_left_s = 33.5
	s.inspector_bribes = 4
	s.resistances_paid = 2
	s.nano_heat = 0.4
	s.nano_shutdown_s = 3.0
	s.nano_shutdowns = 2
	s.finale_start_s = 7000.0
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict())) as Dictionary
	var back: GameState = GameState.from_dict(parsed)
	assert_eq(back.resistance_left_s, 33.5)
	assert_eq(back.resistances_faced, 1)
	assert_eq(back.resistances_paid, 2)
	assert_eq(back.inspector_bribes, 4)
	assert_eq(back.nano_heat, 0.4)
	assert_eq(back.nano_shutdown_s, 3.0)
	assert_eq(back.nano_shutdowns, 2)
	assert_eq(back.finale_start_s, 7000.0)


func test_old_save_without_new_fields() -> void:
	var old: GameState = GameState.from_dict({"version": 1, "felled": 5.0})
	assert_eq(old.finale_start_s, -1.0, "Finale nicht begonnen")
	assert_eq(old.resistance_left_s, 0.0)
	assert_eq(old.nano_shutdowns, 0)
	var broken: GameState = GameState.from_dict({"finale": {"start_s": -5.0, "heat": 9.0}})
	assert_eq(broken.finale_start_s, -1.0)
	assert_lte(broken.nano_heat, 1.0, "Wärmelast begrenzt")


func test_inspector_bribe_counts() -> void:
	s.inspector_visible_s = 5.0
	assert_true(sim.click_inspector(s))
	assert_eq(s.inspector_bribes, 1)


# --- Validator ------------------------------------------------------------------------------


func test_validator_kind_fields() -> void:
	var d: Dictionary = _dict_with_kinds()
	var kinds: Array = ((d["events"] as Dictionary)["resistance"] as Dictionary)["kinds"]
	(kinds[1] as Dictionary)["duration_s"] = -1.0
	_assert_error(Defs.from_dict(d), "kinds[1].duration_s")
	d = _dict_with_kinds()
	kinds = ((d["events"] as Dictionary)["resistance"] as Dictionary)["kinds"]
	(kinds[1] as Dictionary)["req_producer"] = "p99"
	_assert_error(Defs.from_dict(d), "unbekannter Produzent 'p99'")
	d = _dict_with_kinds()
	kinds = ((d["events"] as Dictionary)["resistance"] as Dictionary)["kinds"]
	(kinds[0] as Dictionary)["req_producer"] = "p1"
	(kinds[0] as Dictionary)["req_count"] = 1
	_assert_error(Defs.from_dict(d), "mindestens eine Art ohne eigene Voraussetzung")


# --- balance.json ---------------------------------------------------------------------------


func test_balance_resistance_kinds() -> void:
	var real: Defs = Defs.load_file()
	assert_true(real.is_valid(), str(real.errors))
	var kinds: Array[Defs.ResistanceKindDef] = real.resistance.kinds
	assert_gte(kinds.size(), 5, "Gerichtsstopp, Blockade und weitere")
	assert_not_null(real.get_resistance_kind("court_stop"))
	assert_not_null(real.get_resistance_kind("blockade"))
	var timed: int = 0
	var later: int = 0
	for k: Defs.ResistanceKindDef in kinds:
		assert_lte(k.rate_mult, 0.75, "%s bremst spürbar" % k.id)
		assert_gte(k.rate_mult, 0.5, "%s höchstens −50 %% (Plan 2.6)" % k.id)
		timed += 1 if k.duration_s > 0.0 else 0
		later += 1 if k.req_producer != "" else 0
	assert_gte(timed, 1, "mindestens eine Art erledigt sich selbst")
	assert_gte(later, 2, "neue Arten kommen erst im Lauf des Spiels dazu")


func test_balance_resistance_texts() -> void:
	var real: Defs = Defs.load_file()
	var de: Dictionary[String, String] = _csv_de()
	for k: Defs.ResistanceKindDef in real.resistance.kinds:
		for key: String in [k.name_key, k.desc_key, k.pay_key, k.ticker_key, k.settled_ticker_key]:
			assert_ne(key, "", "%s: alle Texte gesetzt" % k.id)
			var text: String = de.get(key, "") as String
			assert_ne(text.strip_edges(), "", "DE-Text für %s" % key)
			assert_false(text.contains("!"), "%s: nüchtern, ohne Ausrufezeichen" % key)
		assert_true((de.get(k.pay_key, "") as String).contains("%s"), "%s: Preis im Button" % k.id)
		for key: String in [k.desc_key, k.ticker_key, k.settled_ticker_key]:
			assert_true((de.get(key, "") as String).ends_with("."), "%s: ganzer Satz" % key)


## [Beginn, Ende] des Ereignisses `resistance` (["", ""] ohne).
func _change(events: Array[Dictionary]) -> PackedStringArray:
	for e: Dictionary in events:
		if GameEvent.type_of(e) == GameEvent.RESISTANCE:
			return PackedStringArray([GameEvent.text(e, "started"), GameEvent.text(e, "ended")])
	return PackedStringArray(["", ""])
