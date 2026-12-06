extends GutTest
## Welt-Definitionen (Paket B2, `docs/PLAN_BASIS.md` 4.5): Abschnitt `worlds[]` in balance.json,
## Validator, Standard-Welt, gesperrte Einträge, Rückfall auf den älteren Abschnitt `world`.

const Fixture := preload("res://test/helpers/defs_fixture.gd")

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _raw() -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	var d: Dictionary = v
	return d


func _worlds(raw: Dictionary) -> Array:
	var w: Array = raw["worlds"]
	return w


func _has_error(d: Defs, fragment: String) -> bool:
	for e: String in d.errors:
		if e.contains(fragment):
			return true
	return false


func test_balance_json_has_the_amazon_and_two_locked_worlds() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	var ids: PackedStringArray = []
	for w: DefsWorlds.WorldEntry in defs.worlds:
		ids.append(w.id)
	assert_eq(ids, PackedStringArray(["amazon", "winter", "rainforest"]))
	var amazon: DefsWorlds.WorldEntry = defs.get_world("amazon")
	assert_true(amazon.active)
	assert_ne(amazon.scene, "")
	assert_true(amazon.terrain.begins_with("res://assets/terrain/"))
	assert_eq(amazon.seed_value, ForestState.DEFAULT_SEED)
	for id: String in ["winter", "rainforest"]:
		var w: DefsWorlds.WorldEntry = defs.get_world(id)
		assert_false(w.active, "%s gesperrt" % id)
		assert_eq(w.scene, "", "%s ohne Szene" % id)
		assert_gt(w.price_mult, 1.0, "%s zahlt mehr je Baum" % id)
		assert_gt(w.unlock_price, 0.0)
	assert_lt(defs.get_world("winter").price_mult, defs.get_world("rainforest").price_mult)
	assert_eq(defs.get_world("winter").unlock_requires, "amazon")
	assert_null(defs.get_world("gibtsnicht"))


func test_default_world_is_the_first_active_one() -> void:
	assert_eq(defs.default_world_id(), "amazon")
	assert_eq(defs.world, defs.get_world("amazon").def, "defs.world bleibt die Standard-Welt")
	assert_eq(defs.world.concession_trees, 280000.0)
	assert_eq(defs.world.tree_classes.size(), 5)
	assert_eq(defs.get_world("amazon").target(defs), defs.target_trees, "0 = globales Ziel")
	assert_eq(defs.get_world("winter").target(defs), 3.9e11)


func test_concession_of_a_world_matches_the_default() -> void:
	var a: Concession = Concession.from_defs(defs)
	var b: Concession = Concession.from_defs(defs, 0, "amazon")
	var c: Concession = defs.get_world("amazon").concession(defs)
	assert_almost_eq(a.knee, b.knee, 1e-9)
	assert_almost_eq(a.knee, c.knee, 1e-9)
	assert_eq(a.pass_trees, b.pass_trees)
	var unknown: Concession = Concession.from_defs(defs, 0, "gibtsnicht")
	assert_almost_eq(unknown.knee, a.knee, 1e-9, "unbekannte Welt: Standard-Welt")


func test_fixed_stat_knee_overrides_the_solved_one() -> void:
	var raw: Dictionary = _raw()
	(_worlds(raw)[0] as Dictionary)["stat_a"] = 20000
	var d: Defs = Defs.from_dict(raw)
	assert_true(d.is_valid(), str(d.errors))
	assert_eq(d.get_world("amazon").concession(d).knee, 20000.0)


func test_world_name_and_class_keys_are_referenced() -> void:
	var keys: PackedStringArray = defs.referenced_keys()
	for k: String in ["WORLD_AMAZON", "WORLD_WINTER", "WORLD_RAINFOREST", "TREE_CLASS_SPRUCE"]:
		assert_true(keys.has(k), k)


func test_legacy_data_without_worlds_gets_one_amazon() -> void:
	var small: Defs = Fixture.minimal_defs()
	assert_eq(small.worlds.size(), 1)
	assert_eq(small.worlds[0].id, "amazon")
	assert_true(small.worlds[0].legacy)
	assert_eq(small.default_world_id(), "amazon")
	assert_eq(small.world, small.worlds[0].def)


func test_validator_rejects_bad_worlds() -> void:
	var raw: Dictionary = _raw()
	var w: Array = _worlds(raw)
	(w[1] as Dictionary)["id"] = "amazon"
	assert_true(_has_error(Defs.from_dict(raw), "doppelte ID"), "doppelte ID")

	raw = _raw()
	(_worlds(raw)[1] as Dictionary)["scene"] = "res://scenes/winter.tscn"
	assert_true(_has_error(Defs.from_dict(raw), "keine Szene"), "gesperrt mit Szene")

	raw = _raw()
	(_worlds(raw)[0] as Dictionary)["scene"] = ""
	assert_true(_has_error(Defs.from_dict(raw), "braucht scene"), "aktiv ohne Szene")

	raw = _raw()
	(_worlds(raw)[0] as Dictionary)["active"] = false
	assert_true(_has_error(Defs.from_dict(raw), "aktiv sein"), "Standard-Welt gesperrt")

	raw = _raw()
	((_worlds(raw)[1] as Dictionary)["unlock"] as Dictionary)["requires"] = "nirgends"
	assert_true(_has_error(Defs.from_dict(raw), "unbekannte oder eigene Welt"), "Verweis")

	raw = _raw()
	(_worlds(raw)[1] as Dictionary)["reset_min_share"] = 2.0
	assert_true(_has_error(Defs.from_dict(raw), "reset_min_share"), "Schwelle")

	raw = _raw()
	(_worlds(raw)[1] as Dictionary).erase("look")
	assert_true(_has_error(Defs.from_dict(raw), "Aussehen"), "Look fehlt")

	raw = _raw()
	(_worlds(raw)[1] as Dictionary)["tippfehler"] = 1
	assert_true(_has_error(Defs.from_dict(raw), "unbekanntes Feld"), "unbekanntes Feld")

	raw = _raw()
	raw["worlds"] = []
	assert_false(Defs.from_dict(raw).is_valid(), "ohne Welt")

	raw = _raw()
	raw["world"] = {"concession_trees": 280000, "tree_classes": []}
	assert_true(_has_error(Defs.from_dict(raw), "neben 'worlds'"), "beides zugleich")


func test_helpers_parse_validate_and_hex() -> void:
	# parse_def( / validate( / validate_def( / legacy( laufen über Defs.from_dict; hier direkt.
	var small: Defs = Fixture.minimal_defs()
	var w: DefsWorld.WorldDef = small.world
	DefsWorld.validate_def(small, w, "world")
	DefsWorld.validate(small)
	DefsWorlds.validate(small)
	var legacy: Array[DefsWorlds.WorldEntry] = DefsWorlds.legacy(w)
	assert_eq(legacy.size(), 1)
	var parsed: DefsWorld.WorldDef = DefsWorld.parse_def(small, {"tree_classes": []}, "x")
	assert_not_null(parsed)
	# GameState.hex64( / from_hex64( : Rundreise.
	assert_eq(GameState.from_hex64(GameState.hex64(123456789), 0), 123456789)
	assert_eq(GameState.from_hex64("zz", 7), 7)
	# PlayerState.is_valid_loc( / is_valid_dest( / move_to( / stash_pos( .
	assert_true(PlayerState.is_valid_loc("base"))
	assert_false(PlayerState.is_valid_loc("nirgends"))
	assert_true(PlayerState.is_valid_dest("amazon"))
	var p: PlayerState = PlayerState.new()
	p.stash_pos()
	p.move_to(PlayerState.world_loc("amazon"))
	assert_eq(p.loc, PlayerState.world_loc("amazon"))
	# ProgressState.clean_haul( / clean_piles( ; goal_cap( ; reseed( / notch_total( .
	var haul: Dictionary = ProgressState.clean_haul({})
	assert_not_null(haul)
	var piles: Array = ProgressState.clean_piles(null)
	assert_not_null(piles)
	var s: GameState = GameState.new()
	assert_gte(Simulation.new(small).goal_cap(s), 0.0)
	s.reseed(5)
	assert_gte(s.notch_total(), 0.0)
