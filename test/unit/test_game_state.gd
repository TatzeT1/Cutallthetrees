extends GutTest
## Datenmodell GameState: to_dict/from_dict, Toleranz gegenüber kaputten Daten, sanitize.

const Fixture := preload("res://test/helpers/defs_fixture.gd")


func _filled_state() -> GameState:
	var s: GameState = GameState.new()
	s.capital = 1234.5678901234567
	s.total_earned = 9.87654321e14
	s.felled = 123456789012.25
	s.play_time_s = 7322.5
	s.clicks = 4711
	s.tool_level = 2
	s.refinement_level = 1
	s.bought = {"p1": 12, "p3": 1}
	s.produced = {"p2": 3.75}
	s.upgrades = {"p1_m1": true, "price": true}
	s.inspector_bonus_s = 12.5
	s.resistance_kind = "court"
	s.inspector_next_s = 77.25
	s.inspector_visible_s = 3.5
	s.resistance_next_s = 412.125
	s.last_saved_unix = 1795000000.0
	return s


func _assert_same(a: GameState, b: GameState) -> void:
	assert_eq(a.version, b.version)
	assert_eq(a.capital, b.capital)
	assert_eq(a.total_earned, b.total_earned)
	assert_eq(a.felled, b.felled)
	assert_eq(a.play_time_s, b.play_time_s)
	assert_eq(a.clicks, b.clicks)
	assert_eq(a.tool_level, b.tool_level)
	assert_eq(a.refinement_level, b.refinement_level)
	assert_eq(a.bought, b.bought)
	assert_eq(a.produced, b.produced)
	assert_eq(a.upgrades, b.upgrades)
	assert_eq(a.progress.rank, b.progress.rank)
	assert_eq(a.progress.owned, b.progress.owned)
	assert_eq(a.inspector_bonus_s, b.inspector_bonus_s)
	assert_eq(a.resistance_kind, b.resistance_kind)
	assert_eq(a.inspector_next_s, b.inspector_next_s)
	assert_eq(a.inspector_visible_s, b.inspector_visible_s)
	assert_eq(a.resistance_next_s, b.resistance_next_s)
	assert_eq(a.last_saved_unix, b.last_saved_unix)


func test_new_game_uses_start_values() -> void:
	var defs: Defs = Fixture.minimal_defs()
	var s: GameState = GameState.new_game(defs)
	assert_eq(s.capital, 5.0)
	assert_eq(s.felled, 0.0)
	assert_eq(s.tool_level, 0)
	assert_eq(s.version, GameState.SAVE_VERSION)
	assert_eq(s.get_bought("p1"), 0)
	assert_eq(s.get_produced("p1"), 0.0)
	assert_eq(s.inspector_next_s, 60.0, "erster Umweltprüfer nach interval_min_s")
	assert_eq(s.resistance_next_s, 300.0, "erster Widerstand nach first_after_s")


func test_dict_round_trip() -> void:
	var a: GameState = _filled_state()
	_assert_same(a, GameState.from_dict(a.to_dict()))


func test_json_round_trip_keeps_full_precision() -> void:
	var a: GameState = _filled_state()
	var text: String = JSON.stringify(a.to_dict(), "", true, true)
	var parsed: Variant = JSON.parse_string(text)
	assert_eq(typeof(parsed), TYPE_DICTIONARY)
	var d: Dictionary = parsed
	var b: GameState = GameState.from_dict(d)
	_assert_same(a, b)
	assert_eq(typeof(b.bought["p1"]), TYPE_INT, "Stückzahlen bleiben ganzzahlig")


func test_progress_blocks_roundtrip() -> void:
	# Spielstand v7 (M5.8 B2): Titel, Besitz, typisierte Logistik-, Wald- und Plantagenblöcke.
	var s: GameState = _filled_state()
	s.ensure_host()
	# Nur Blöcke prüfen: einfache Zahlen, damit die (nicht exakte) JSON-Ausgabe nichts rundet.
	s.capital = 100.5
	s.total_earned = 200.5
	s.felled = 300.5
	s.play_time_s = 400.5
	s.inspector_bonus_s = 12.5
	s.resistance_next_s = 412.125
	s.inspector_next_s = 77.25
	s.progress.rank = 3
	s.progress.owned = PackedStringArray(["strap"])
	var pr: ProgressState = s.progress
	pr.piles.backlog_st = 412.0
	pr.piles.backlog_value = 1834.25
	pr.piles.hand_carry = 0.5
	pr.piles.crews = {"carrier": 12, "forwarder": 3}
	pr.piles.hand_piles = [[17, 1240, -880, "hand", [3, 259], 81230]]
	pr.piles.next_id = 18
	pr.front_log = [[81000, 41230.0], [81150, 41291.5]]
	pr.rot_hand = [[123456789, 80990]]
	pr.plantation.staff = {"gardener": 8}
	pr.plantation.planted = 12
	pr.plantation.earned = 9120.0
	pr.plantation.lots = [[3, -2, 76000, "gardener", Plantation.bits_empty()]]
	var d: Dictionary = s.to_dict()
	for k: String in ["haul", "piles", "forest", "plantation", "staff", "disturbances"]:
		assert_true(d.has(k), "Block %s angelegt" % k)
	var back: GameState = GameState.from_dict(JSON.parse_string(JSON.stringify(d)) as Dictionary)
	assert_eq(back.progress.rank, 3)
	assert_eq(back.progress.owned, PackedStringArray(["strap"]))
	assert_eq(back.progress.piles.backlog_st, 412.0)
	assert_eq(back.progress.piles.crews, {"carrier": 12, "forwarder": 3})
	assert_eq(back.progress.piles.hand_piles, [[17, 1240, -880, "hand", [3, 259], 81230]])
	assert_eq(back.progress.front_log, [[81000, 41230.0], [81150, 41291.5]])
	assert_eq(typeof((back.progress.front_log[0] as Array)[1]), TYPE_FLOAT, "Zahl bleibt float")
	assert_eq(back.progress.rot_hand, [[123456789, 80990]])
	assert_eq(back.progress.plantation.staff, {"gardener": 8})
	assert_eq(back.progress.plantation.lots.size(), 1)
	assert_eq(back.digest(), s.digest(), "Digest vor und nach Speichern/Laden gleich")


func test_progress_blocks_tolerate_garbage() -> void:
	var d: Dictionary = {
		"haul": {"backlog_st": "x", "crews": {"carrier": "many", 5: 1}},
		"piles": [[1, 2], "x", [1, 2, 3, "hand", "no", 4], [1, 2, 3, "hand", [1, "a"], 4]],
		"forest": {"front_log": [[1], "x", [5, 6.5]], "rot_hand": 7},
		"plantation": {"lots": [[1, 2], "x"], "staff": [], "auto": "yes"},
	}
	var s: GameState = GameState.from_dict(d)
	assert_eq(s.progress.piles.backlog_st, 0.0)
	assert_eq(s.progress.piles.hand_piles.size(), 1, "nur der gueltige Polter")
	assert_eq(s.progress.front_log, [[5, 6.5]])
	assert_true(s.progress.rot_hand.is_empty())
	assert_true(s.progress.plantation.lots.is_empty())
	assert_false(s.progress.plantation.auto)


func test_to_dict_is_json_friendly() -> void:
	var d: Dictionary = _filled_state().to_dict()
	assert_eq(typeof(d["upgrades"]), TYPE_ARRAY)
	var ups: Array = d["upgrades"]
	assert_eq(ups, ["p1_m1", "price"], "sortiert")
	assert_eq(typeof(d["bought"]), TYPE_DICTIONARY)
	assert_true(d.has("version"))


func test_from_empty_dict_gives_defaults() -> void:
	var s: GameState = GameState.from_dict({})
	assert_eq(s.version, GameState.SAVE_VERSION)
	assert_eq(s.capital, 0.0)
	assert_eq(s.bought.size(), 0)
	assert_eq(s.resistance_kind, "")


func test_from_dict_tolerates_garbage() -> void:
	var s: GameState = (
		GameState
		. from_dict(
			{
				"capital": "viel",
				"felled": -5.0,
				"total_earned": NAN,
				"play_time_s": INF,
				"clicks": -3,
				"tool_level": 1.9,
				"bought": {"p1": 2.0, "p2": -4, "p3": "x", "p4": 0},
				"produced": [1, 2],
				"upgrades": {"nicht": "liste"},
				"company": {"rank": "hoch"},
				"progress": {"owned": [3, "strap", "strap"]},
				"resistance_kind": 7,
			}
		)
	)
	assert_eq(s.capital, 0.0, "Text statt Zahl")
	assert_eq(s.felled, 0.0, "negativ")
	assert_eq(s.total_earned, 0.0, "NaN")
	assert_eq(s.play_time_s, 0.0, "unendlich")
	assert_eq(s.clicks, 0)
	assert_eq(s.tool_level, 1, "abgerundet")
	var exp_bought: Dictionary[String, int] = {"p1": 2}
	assert_eq(s.bought, exp_bought)
	assert_eq(s.produced.size(), 0)
	assert_eq(s.upgrades.size(), 0)
	assert_eq(s.progress.rank, 0, "Titel: Text statt Zahl")
	assert_eq(s.progress.owned, PackedStringArray(["strap"]), "nur Texte, keine Doppel")
	assert_eq(s.resistance_kind, "")


func test_from_dict_caps_absurd_counts() -> void:
	var s: GameState = GameState.from_dict({"bought": {"p1": 1e30}})
	assert_eq(s.get_bought("p1"), GameState.MAX_COUNT)


func test_sanitize_against_defs() -> void:
	var defs: Defs = Fixture.minimal_defs()
	var s: GameState = _filled_state()
	s.tool_level = 99
	s.refinement_level = -1
	s.felled = 1e12
	s.bought["alt"] = 3
	s.produced["alt"] = 1.0
	s.upgrades["abgeschafft"] = true
	s.resistance_kind = "streik"
	s.sanitize(defs)
	assert_eq(s.tool_level, defs.tools.size() - 1)
	assert_eq(s.refinement_level, 0)
	assert_eq(s.felled, defs.target_trees, "nicht mehr als der ganze Wald")
	assert_false(s.bought.has("alt"))
	assert_false(s.produced.has("alt"))
	assert_false(s.upgrades.has("abgeschafft"))
	assert_true(s.upgrades.has("p1_m1"), "gültige Upgrades bleiben")
	assert_eq(s.progress.owned.size(), 0, "Händler-Artikel ohne Daten entfernt")
	assert_eq(s.resistance_kind, "")
	assert_eq(s.get_bought("p1"), 12)


func test_sanitize_keeps_valid_state() -> void:
	var defs: Defs = Fixture.minimal_defs()
	var a: GameState = _filled_state()
	a.felled = 10.0
	var b: GameState = a.copy()
	b.sanitize(defs)
	_assert_same(a, b)


func test_copy_is_independent() -> void:
	var a: GameState = _filled_state()
	var b: GameState = a.copy()
	b.bought["p1"] = 99
	b.upgrades["neu"] = true
	b.capital = 0.0
	assert_eq(a.get_bought("p1"), 12)
	assert_false(a.has_upgrade("neu"))
	assert_eq(a.capital, 1234.5678901234567)
