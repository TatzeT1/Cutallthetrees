extends GutTest
## Kennzahlen der Satire-Ebene (M4 Teil B): Produzentenstufe, Fläche, CO₂ und der
## Baumarten-Zähler gegen Hand-Rechnung; Erfolge je Wahrzeichen.

const Fixture := preload("res://test/helpers/defs_fixture.gd")

var defs: Defs


func before_each() -> void:
	defs = Defs.load_file()
	assert_true(defs.is_valid(), str(defs.errors))


func test_tier_counts_highest_bought_producer() -> void:
	var st: GameState = GameState.new_game(defs)
	assert_eq(Reporting.tier(defs, st), 0, "nur das Werkzeug")
	st.bought["p1"] = 3
	assert_eq(Reporting.tier(defs, st), 1)
	st.bought["p4"] = 1
	assert_eq(Reporting.tier(defs, st), 4, "höchster gekaufter zählt, Lücken egal")
	st.produced["p7"] = 50.0
	assert_eq(Reporting.tier(defs, st), 4, "erzeugte Einheiten zählen nicht")
	assert_false(Reporting.is_finale(defs, st))
	st.bought["p10"] = 1
	assert_eq(Reporting.tier(defs, st), 10)
	assert_true(Reporting.is_finale(defs, st), "Kettenrodung gekauft = Finale")


func test_area_and_co2_hand_calc() -> void:
	assert_almost_eq(Reporting.area_km2(defs, 70000.0), 1.0, 1e-12, "70.000 Bäume = 1 km²")
	assert_almost_eq(Reporting.area_km2(defs, 500.0), 500.0 / 70000.0, 1e-12)
	assert_almost_eq(Reporting.co2_tonnes(defs, 1000.0), 1100.0, 1e-9, "1,1 t je Baum")
	assert_eq(Reporting.area_km2(defs, -5.0), 0.0, "negativ zählt als 0")
	assert_eq(Reporting.co2_tonnes(defs, NAN), 0.0, "NaN zählt als 0")


func test_species_lost_hand_calc() -> void:
	# eingestellt = floor(16000 × (gefällt / 3,9e11)^0,5)
	assert_eq(Reporting.species_lost(defs, 0.0), 0)
	var first: float = defs.target_trees * pow(1.0 / 16000.0, 2.0)
	assert_eq(Reporting.species_lost(defs, first * 0.99), 0, "knapp vor der ersten Art")
	assert_eq(Reporting.species_lost(defs, first * 1.01), 1, "erste Art nach ~1.500 Bäumen")
	assert_almost_eq(first, 1523.4, 0.1)
	assert_eq(Reporting.species_lost(defs, defs.target_trees * 0.25), 8000, "Viertel = Hälfte")
	assert_eq(Reporting.species_lost(defs, defs.target_trees), 16000, "alles weg am Ende")
	assert_eq(Reporting.species_lost(defs, defs.target_trees * 2.0), 16000, "gekappt")
	assert_eq(Reporting.species_lost(defs, NAN), 0)


func test_species_lost_is_monotonic() -> void:
	var prev: int = 0
	var f: float = 1.0
	while f < defs.target_trees:
		var n: int = Reporting.species_lost(defs, f)
		assert_true(n >= prev, "monoton bei %s" % f)
		prev = n
		f *= 1.7
	assert_true(prev < 16000, "vor dem Ende nicht alle")


func test_species_notices_crossed() -> void:
	assert_eq(Reporting.species_notices_crossed(defs, 0, 0), PackedStringArray())
	assert_eq(
		Reporting.species_notices_crossed(defs, 0, 1), PackedStringArray(["TICKER_SPECIES_1"])
	)
	assert_eq(
		Reporting.species_notices_crossed(defs, 5, 150),
		PackedStringArray(["TICKER_SPECIES_10", "TICKER_SPECIES_100"]),
		"mehrere auf einmal, aufsteigend"
	)
	assert_eq(Reporting.species_notices_crossed(defs, 10, 99), PackedStringArray(), "10 schon")


func test_fixture_without_sections_uses_defaults() -> void:
	var d: Defs = Defs.from_dict(Fixture.minimal_dict())
	assert_true(d.is_valid(), str(d.errors))
	assert_eq(d.reporting.species_total, 16000)
	assert_eq(d.quarterly.interval_s, 0.0, "ohne Abschnitt keine Quartalsberichte")
	assert_eq(d.ticker.messages.size(), 0)


func test_achievements_collect_once_in_order() -> void:
	var st: GameState = GameState.new_game(defs)
	assert_eq(Achievements.collect_new(defs, st).size(), 0)
	st.felled = defs.landmarks[2].trees
	st.play_time_s = 300.0
	var got: Array[Defs.LandmarkDef] = Achievements.collect_new(defs, st)
	assert_eq(got.size(), 3, "genau auf der Schwelle zählt")
	assert_eq(got[0].id, defs.landmarks[0].id)
	assert_eq(got[2].id, defs.landmarks[2].id)
	assert_eq(st.landmark_times[got[1].id], 300.0, "Spielzeit gemerkt")
	assert_eq(Achievements.collect_new(defs, st).size(), 0, "nie doppelt")
	assert_eq(Achievements.unlocked_count(defs, st), 3)
	st.felled = defs.target_trees
	assert_eq(Achievements.collect_new(defs, st).size(), defs.landmarks.size() - 3)
	assert_eq(Achievements.unlocked(defs, st).size(), defs.landmarks.size())


func test_mark_reached_silently() -> void:
	var st: GameState = GameState.new_game(defs)
	st.felled = defs.landmarks[4].trees + 1.0
	assert_eq(Achievements.mark_reached_silently(defs, st), 5)
	assert_eq(Achievements.collect_new(defs, st).size(), 0, "danach nichts mehr zu melden")


func test_landmark_times_survive_save_and_sanitize() -> void:
	var st: GameState = GameState.new_game(defs)
	st.landmark_times["football"] = 12.5
	st.landmark_times["gibt_es_nicht"] = 3.0
	st.report_quarter = 4
	st.report_base_felled = 1234.5
	st.report_base_earned = 99.0
	st.report_prev_felled = 77.0
	var back: GameState = SaveCodec.deserialize(SaveCodec.serialize(st, 0.0)).state
	assert_eq(back.landmark_times["football"], 12.5)
	assert_eq(back.report_quarter, 4)
	assert_eq(back.report_base_felled, 1234.5)
	assert_eq(back.report_base_earned, 99.0)
	assert_eq(back.report_prev_felled, 77.0)
	back.sanitize(defs)
	assert_false(back.landmark_times.has("gibt_es_nicht"), "unbekannte IDs fallen weg")
	assert_true(back.landmark_times.has("football"))


func test_old_save_without_report_gets_started_now() -> void:
	var d: Dictionary = GameState.new_game(defs).to_dict()
	var co: Dictionary = d["company"]
	co.erase("report")
	co.erase("landmark_times")
	((d["worlds"] as Dictionary)["amazon"] as Dictionary)["felled"] = 5.0e5
	co["play_time_s"] = 2000.0
	co["total_earned"] = 3000.0
	var st: GameState = GameState.from_dict(d)
	assert_eq(st.report_quarter, -1, "Spielstand von vor M4")
	assert_eq(st.landmark_times.size(), 0)
	var session: GameSession = GameSession.new(defs, st)
	assert_eq(st.report_quarter, 2, "laufendes Quartal = floor(2000 / 900)")
	assert_eq(st.report_base_felled, 5.0e5, "Quartal beginnt beim aktuellen Stand")
	assert_eq(st.report_base_earned, 3000.0)
	assert_eq(st.landmark_times.size(), 6, "Erreichtes still nachgetragen")
	assert_eq(_of(session.refresh(), GameEvent.LANDMARK).size(), 0, "keine Flut alter Erfolge")


func test_rate_notice_industry_in_balance() -> void:
	assert_eq(defs.reporting.rate_notices.size(), 1)
	var n: Defs.RateNoticeDef = defs.reporting.rate_notices[0]
	assert_eq(n.key, "TICKER_RATE_INDUSTRY")
	# Plan 1.3: ~5.800 km²/Jahr × 70.000 Bäume/km² ≈ 400 Mio. Bäume/Jahr ≈ 12,7 Bäume/s.
	var per_s: float = 5800.0 * defs.reporting.trees_per_km2 / (365.25 * 86400.0)
	assert_almost_eq(n.trees_per_s, per_s, 0.2)


func test_rate_level_and_notices_crossed() -> void:
	var d: Dictionary = Fixture.minimal_dict()
	var rep: Dictionary = d.get("reporting", {})
	rep["rate_notices"] = [
		{"trees_per_s": 10.0, "key": "TICKER_A"},
		{"trees_per_s": 100.0, "key": "TICKER_B"},
	]
	d["reporting"] = rep
	var fx: Defs = Defs.from_dict(d)
	assert_eq(fx.errors, PackedStringArray())
	assert_eq(Reporting.rate_level(fx, 0.0), 0)
	assert_eq(Reporting.rate_level(fx, 9.99), 0)
	assert_eq(Reporting.rate_level(fx, 10.0), 1, "genau auf der Schwelle zählt")
	assert_eq(Reporting.rate_level(fx, 1e6), 2)
	assert_eq(Reporting.rate_level(fx, NAN), 0)
	assert_eq(Reporting.rate_notices_crossed(fx, 0, 2), PackedStringArray(["TICKER_A", "TICKER_B"]))
	assert_eq(Reporting.rate_notices_crossed(fx, 1, 2), PackedStringArray(["TICKER_B"]))
	assert_eq(Reporting.rate_notices_crossed(fx, 2, 2), PackedStringArray())


func test_rate_notices_validator() -> void:
	var d: Dictionary = Fixture.minimal_dict()
	var rep: Dictionary = d.get("reporting", {})
	rep["rate_notices"] = [
		{"trees_per_s": 10.0, "key": "TICKER_A"},
		{"trees_per_s": 5.0, "key": "TICKER_B"},
		{"trees_per_s": -1.0, "key": "TICKER_C"},
	]
	d["reporting"] = rep
	var fx: Defs = Defs.from_dict(d)
	var all: String = "\n".join(fx.errors)
	assert_string_contains(all, "rate_notices[1].trees_per_s")
	assert_string_contains(all, "rate_notices[2].trees_per_s")


func test_silent_achievements_have_unknown_time() -> void:
	var st: GameState = GameState.new_game(defs)
	st.felled = defs.landmarks[2].trees
	st.play_time_s = 5000.0
	Achievements.mark_reached_silently(defs, st)
	assert_eq(st.landmark_times[defs.landmarks[0].id], Achievements.UNKNOWN_TIME)
	var back: GameState = GameState.from_dict(st.to_dict())
	assert_eq(back.landmark_times[defs.landmarks[0].id], Achievements.UNKNOWN_TIME, "bleibt -1")
	back.felled = defs.target_trees
	var rep: EndReport = EndReport.build(defs, back)
	assert_false(rep.achievements[0].has_time(), "keine erfundene Zeit")
	assert_eq(rep.achievements.size(), 3)


func test_old_save_end_report_has_no_invented_times() -> void:
	var d: Dictionary = GameState.new_game(defs).to_dict()
	var co: Dictionary = d["company"]
	co.erase("report")
	co.erase("landmark_times")
	((d["worlds"] as Dictionary)["amazon"] as Dictionary)["felled"] = defs.landmarks[4].trees + 1.0
	co["play_time_s"] = 9000.0
	var st: GameState = GameState.from_dict(d)
	var session: GameSession = GameSession.new(defs, st)
	for e: EndReport.AchievementEntry in session.end_report().achievements:
		assert_false(e.has_time(), "%s: Zeitpunkt unbekannt" % e.id)
	st.felled = defs.landmarks[5].trees
	st.play_time_s = 9100.0
	session.refresh()
	assert_eq(st.landmark_times[defs.landmarks[5].id], 9100.0, "neue Erfolge mit echter Zeit")


func _of(events: Array[Dictionary], type: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in events:
		if GameEvent.type_of(e) == type:
			out.append(e)
	return out
