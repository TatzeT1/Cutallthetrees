extends GutTest
## Loader + Validator für balance.json (Plan 3.3): echte Daten und kaputte Daten.

const Fixture := preload("res://test/helpers/defs_fixture.gd")


func _defs_with(mutate: Callable) -> Defs:
	var d: Dictionary = Fixture.minimal_dict()
	mutate.call(d)
	return Defs.from_dict(d)


func _assert_error(defs: Defs, fragment: String) -> void:
	assert_false(defs.is_valid(), "Fehler erwartet: %s" % fragment)
	var found: bool = false
	for e: String in defs.errors:
		found = found or e.contains(fragment)
	assert_true(found, "Meldung '%s' nicht in %s" % [fragment, str(defs.errors)])


func _producers(d: Dictionary) -> Array:
	return d["producers"]


func _first(d: Dictionary, key: String) -> Dictionary:
	var arr: Array = d[key]
	return arr[0]


# --- echte Daten ----------------------------------------------------------------------


func test_balance_json_is_valid() -> void:
	var defs: Defs = Defs.load_file()
	assert_eq(defs.errors, PackedStringArray(), "balance.json muss gültig sein")
	assert_eq(defs.schema_version, Defs.SCHEMA_VERSION)
	assert_eq(defs.target_trees, 3.9e11, "Ziel: 390 Mrd. Bäume")


func test_balance_json_structure_matches_plan() -> void:
	var defs: Defs = Defs.load_file()
	# M5.6b: Werkzeug-Leiter von ganz unten, Zahnstocher bis Kettensäge (Mid-Game).
	var ids: PackedStringArray = []
	for t: Defs.ToolDef in defs.tools:
		ids.append(t.id)
	assert_eq(
		ids,
		PackedStringArray(
			[
				"toothpick",
				"craft_scissors",
				"pocket_knife",
				"bread_knife",
				"pruning_shears",
				"handsaw",
				"hatchet",
				"rusty_axe",
				"axe",
				"splitting_axe",
				"chainsaw"
			]
		),
		"Leiter aus PLAN M5.6b"
	)
	assert_eq(defs.tools[0].cost, 0.0)
	assert_eq(defs.start_capital, 4.4, "Start mit Taschengeld für Schere, Säge und Klappe (B6)")
	assert_gt(defs.tools[defs.tools.size() - 1].cost, 1.0e5, "Kettensäge erst im Mid-Game")
	for t: Defs.ToolDef in defs.tools:
		assert_ne(t.ticker_key, "", "Ticker-Spruch für %s" % t.id)
	assert_eq(defs.producers.size(), 10, "P1–P10")
	var counts: Array[int] = []
	for m: Defs.MilestoneDef in defs.milestones:
		counts.append(m.count)
	assert_eq(counts, [5, 10, 15, 20, 30, 40] as Array[int], "Meilensteine (Fabrik-Umbau C)")
	assert_eq(defs.offline.max_seconds, 7200.0, "Offline max. 2 h")
	assert_eq(defs.offline.efficiency, 0.5, "Offline 50 %")
	assert_gt(defs.refinements.size(), 5, "Veredelungskette")
	assert_gt(defs.resistance.kinds.size(), 0)


func test_each_producer_has_three_to_four_multipliers() -> void:
	var defs: Defs = Defs.load_file()
	for p: Defs.ProducerDef in defs.producers:
		var n: int = 0
		for u: Defs.UpgradeDef in defs.upgrades:
			for fx: Defs.EffectDef in u.effects:
				if fx.type == Defs.EFFECT_PRODUCER_MULT and fx.target == p.id:
					n += 1
		assert_between(n, 3, 4, "Multiplikatoren für %s" % p.id)


func test_producer_specials_from_table_2_2() -> void:
	var defs: Defs = Defs.load_file()
	assert_lt(defs.get_producer("p9").price_factor, 1.0, "P9 (Brandrodung): weniger $/Baum")
	assert_eq(defs.get_producer("p5").price_factor, 1.0, "P5 (Tagelöhner): voller Preis")
	for p: Defs.ProducerDef in defs.producers:
		assert_eq(p.spawns_producer, "", "keine erzeugten Einheiten: %s" % p.id)
		assert_eq(p.replication_doubling_s, 0.0, "keine Replikation: %s" % p.id)
	var p10: Defs.ProducerDef = defs.get_producer("p10")
	assert_lt(p10.price_factor, 1.0, "P10 (Kettenrodung): Splitt statt Brettware")
	assert_true(p10.live_only, "P10 nur live (Kettenzug unter Aufsicht)")
	var lobby: int = 0
	for u: Defs.UpgradeDef in defs.upgrades:
		if u.req_producer == "p6" and u.effects[0].type == Defs.EFFECT_EVENT_COST_MULT:
			lobby += 1
	assert_gt(lobby, 0, "P6: Lobby-Upgrades senken Ereignis-Kosten")


func test_producer_ladder_is_monotonic() -> void:
	var defs: Defs = Defs.load_file()
	for i: int in range(1, defs.producers.size()):
		var a: Defs.ProducerDef = defs.producers[i - 1]
		var b: Defs.ProducerDef = defs.producers[i]
		assert_gt(b.base_cost, a.base_cost, "Kosten steigen: %s" % b.id)
		if b.replication_doubling_s == 0.0:
			assert_gt(b.base_rate, a.base_rate, "Rate steigt: %s" % b.id)
			assert_lte(b.base_rate / a.base_rate, 10.0 * (1.0 + 1e-9), "Sprung <= x10: %s" % b.id)
		assert_lt(
			b.base_rate / b.base_cost, a.base_rate / a.base_cost, "Bäume/s je $ fallen: %s" % b.id
		)


func test_lookups() -> void:
	var defs: Defs = Fixture.minimal_defs()
	assert_eq(defs.errors, PackedStringArray())
	assert_eq(defs.producer_index("p2"), 1)
	assert_eq(defs.producer_index("nope"), -1)
	assert_null(defs.get_producer("nope"))
	assert_eq(defs.get_upgrade("lobby").cost, 400.0)
	assert_eq(defs.get_upgrade("c1_b").path, DefsProgress.PATH_WORKFORCE, "frühere Weiche")
	assert_eq(defs.get_resistance_kind("court").min_cost, 100.0)
	assert_null(defs.get_resistance_kind("x"))
	assert_eq(defs.start_capital, 5.0)
	assert_eq(defs.get_producer("p3").spawns_producer, "p2")
	assert_eq(defs.get_producer("p2").price_factor, 0.5)
	assert_eq(defs.get_producer("p1").price_factor, 1.0, "Standard-Preisfaktor")


func test_referenced_keys() -> void:
	var defs: Defs = Fixture.minimal_defs()
	var keys: PackedStringArray = defs.referenced_keys()
	assert_has(keys, "PROD_P1_NAME")
	assert_has(keys, "UPG_C1_A_DESC")
	assert_has(keys, "UPG_C1_A_NAME")
	assert_has(keys, "EVENT_COURT_STOP_DESC")
	assert_has(keys, "LM_AMAZON_NAME")
	assert_has(keys, "REF_R2_NAME")
	assert_has(keys, "TOOL_K3_DESC")
	var real: PackedStringArray = Defs.load_file().referenced_keys()
	assert_has(real, "TICKER_TOOL_CHAINSAW", "Ticker-Sprüche der Werkzeuge")


# --- kaputte Daten --------------------------------------------------------------------


func test_missing_file() -> void:
	_assert_error(Defs.load_file("res://data/gibt_es_nicht.json"), "Datei nicht gefunden")


func test_json_syntax_error_reports_line() -> void:
	var defs: Defs = Defs.from_json_string('{\n "schema_version": 1,\n "tools": [,]\n}')
	_assert_error(defs, "JSON-Fehler in Zeile 3")


func test_top_level_must_be_object() -> void:
	_assert_error(Defs.from_json_string("[1, 2]"), "oberste Ebene")


func test_missing_required_field() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: _first(d, "producers").erase("base_cost")
	)
	_assert_error(defs, "producers[0].base_cost: Pflichtfeld fehlt")


func test_wrong_type() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: _first(d, "producers")["base_rate"] = "viel"
	)
	_assert_error(defs, "producers[0].base_rate: muss eine Zahl sein")


func test_negative_cost() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: _first(d, "producers")["base_cost"] = -5
	)
	_assert_error(defs, "producers[0].base_cost: muss > 0 sein (ist -5")


func test_cost_growth_must_exceed_one() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: _first(d, "producers")["cost_growth"] = 1.0
	)
	_assert_error(defs, "producers[0].cost_growth")


func test_unknown_field_is_reported() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: _first(d, "producers")["base_cots"] = 1
	)
	_assert_error(defs, "producers[0].base_cots: unbekanntes Feld")


func test_underscore_fields_are_ignored() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: _first(d, "producers")["_kommentar"] = "frei"
	)
	assert_true(defs.is_valid(), str(defs.errors))


func test_wrong_schema_version() -> void:
	var defs: Defs = _defs_with(func(d: Dictionary) -> void: d["schema_version"] = 99)
	_assert_error(defs, "schema_version: erwartet 1, ist 99")


func test_schema_version_must_be_integer() -> void:
	var defs: Defs = _defs_with(func(d: Dictionary) -> void: d["schema_version"] = 1.5)
	_assert_error(defs, "schema_version: muss eine ganze Zahl sein")


func test_duplicate_producer_id() -> void:
	var defs: Defs = _defs_with(func(d: Dictionary) -> void: _producers(d)[1]["id"] = "p1")
	_assert_error(defs, "doppelte ID 'p1'")


func test_duplicate_upgrade_and_option_id() -> void:
	var defs: Defs = _defs_with(func(d: Dictionary) -> void: _first(d, "upgrades")["id"] = "c1_a")
	_assert_error(defs, "doppelte ID 'c1_a'")


func test_invalid_id_and_key_format() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void:
			_first(d, "tools")["id"] = "K 1"
			_first(d, "tools")["name_key"] = "tool k1"
	)
	_assert_error(defs, "tools[0].id: ungültige ID")
	_assert_error(defs, "tools[0].name_key: ungültiger Übersetzungs-Key")


func test_unknown_effect_type_and_target() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void:
			var ups: Array = d["upgrades"]
			var e0: Dictionary = (ups[0]["effects"] as Array)[0]
			e0["type"] = "magic"
			var e1: Dictionary = (ups[1]["effects"] as Array)[0]
			e1["target"] = "p99"
	)
	_assert_error(defs, "upgrades[0].effects[0].type: unbekannter Effekt-Typ 'magic'")
	_assert_error(defs, "upgrades[1].effects[0].target: unbekannter Produzent 'p99'")


func test_global_effect_must_not_have_target() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void:
			var ups: Array = d["upgrades"]
			var e: Dictionary = (ups[2]["effects"] as Array)[0]
			e["target"] = "p1"
	)
	_assert_error(defs, "hat kein Ziel")


func test_spawn_mult_needs_spawning_producer() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void:
			var ups: Array = d["upgrades"]
			var e: Dictionary = (ups[6]["effects"] as Array)[0]
			e["target"] = "p1"
	)
	_assert_error(defs, "'p1' erzeugt keine Einheiten")


func test_unknown_requirement_producer() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: _first(d, "upgrades")["req_producer"] = "p42"
	)
	_assert_error(defs, "upgrades[0].req_producer: unbekannter Produzent 'p42'")


func test_upgrade_paths_and_predecessors_are_checked() -> void:
	# G12 (`docs/FORTSCHRITT.md` 2): req nur im eigenen Pfad und vorher definiert, eine
	# Produzenten-Voraussetzung nur in Belegschaft/Effizienz, kein unbekannter Pfad.
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void:
			var ups: Array = d["upgrades"]
			ups[0]["path"] = "magic"
			ups[1]["req"] = "c1_b"
			ups[3]["path"] = "character"
			ups[3]["req"] = "p1_m1"
			ups[5]["path"] = "logistics"
	)
	_assert_error(defs, "upgrades[0].path: unbekannter Pfad 'magic'")
	_assert_error(defs, "upgrades[1].req: Vorgänger 'c1_b' fehlt oder steht später")
	_assert_error(defs, "upgrades[3].req: Vorgänger 'p1_m1' liegt in einem anderen Pfad")
	_assert_error(defs, "upgrades[5].req_producer: Produzenten-Voraussetzung nur in")


func test_placeholder_nodes_have_no_effect() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void:
			var ups: Array = d["upgrades"]
			ups[0]["placeholder"] = true
			ups[1]["effects"] = []
	)
	_assert_error(defs, "upgrades[0].effects: Platzhalter-Knoten haben keine Wirkung")
	_assert_error(defs, "upgrades[1].effects: mindestens ein Effekt nötig")


func test_former_choices_section_is_rejected() -> void:
	var defs: Defs = _defs_with(func(d: Dictionary) -> void: d["choices"] = [])
	_assert_error(defs, "choices: unbekanntes Feld")


func test_spawn_target_must_exist_and_not_be_self() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: (_producers(d)[2]["spawns"] as Dictionary)["producer"] = "p3"
	)
	_assert_error(defs, "darf sich nicht selbst erzeugen")


func test_tools_must_start_free_and_ascend() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void:
			var tools: Array = d["tools"]
			tools[0]["cost"] = 1.0
			tools[2]["cost"] = 10.0
	)
	_assert_error(defs, "das Startwerkzeug muss 0 kosten")
	_assert_error(defs, "tools[2].cost: Kosten müssen aufsteigen")


func test_tools_have_no_producer_requirement() -> void:
	# M5.8: Werkzeug k setzt nur Werkzeug k−1 voraus (Shop-Reihe), kein Produzent mehr.
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: (d["tools"] as Array)[1]["req_producer"] = "p1"
	)
	_assert_error(defs, "tools[1].req_producer: unbekanntes Feld")


func test_refinement_prices_must_ascend() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: (d["refinements"] as Array)[2]["price_per_tree"] = 2.0
	)
	_assert_error(defs, "refinements[2].price_per_tree: Preise müssen aufsteigen")


func test_milestones_must_ascend() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: (d["milestones"] as Array)[1]["count"] = 10
	)
	_assert_error(defs, "milestones[1].count: Anzahlen müssen aufsteigen")


func test_landmarks_ascending_and_below_target() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void:
			var lms: Array = d["landmarks"]
			lms[0]["trees"] = 2.0e6
	)
	_assert_error(defs, "landmarks[0].trees: liegt über target_trees")
	_assert_error(defs, "landmarks[1].trees: Schwellen müssen aufsteigen")


func test_offline_and_event_ranges() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void:
			(d["offline"] as Dictionary)["efficiency"] = 1.5
			var ev: Dictionary = d["events"]
			(ev["inspector"] as Dictionary)["interval_max_s"] = 1.0
			var kinds: Array = (ev["resistance"] as Dictionary)["kinds"]
			kinds[0]["rate_mult"] = 0.0
	)
	_assert_error(defs, "offline.efficiency: muss in [0.0, 1.0] liegen (ist 1.5)")
	_assert_error(defs, "events.inspector.interval_max_s: muss >= interval_min_s sein")
	_assert_error(defs, "events.resistance.kinds[0].rate_mult: muss in (0, 1] liegen")


func test_list_entries_must_be_objects() -> void:
	var defs: Defs = _defs_with(func(d: Dictionary) -> void: (d["tools"] as Array).append(3))
	_assert_error(defs, "tools[3]: muss ein Objekt sein")


func test_missing_section() -> void:
	var defs: Defs = _defs_with(func(d: Dictionary) -> void: d.erase("events"))
	_assert_error(defs, "events: Pflichtfeld fehlt")


func test_parse_errors_skip_cross_validation() -> void:
	# Ein Typfehler soll nicht zu Folgefehlern ("muss > 0") führen.
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: _first(d, "producers")["base_cost"] = "x"
	)
	assert_eq(defs.errors.size(), 1, str(defs.errors))
