extends GutTest
## Validator-Regeln für die Simulation (Plan 3.3/3.4): Zoomstufen und P8->P7-Kette.
## Eigene Datei, weil test_defs.gd die gdlint-Grenze für Methoden erreicht.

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


func test_zoom_stages_required() -> void:
	var defs: Defs = _defs_with(func(d: Dictionary) -> void: d.erase("zoom_stages"))
	_assert_error(defs, "zoom_stages: Pflichtfeld fehlt")
	defs = _defs_with(func(d: Dictionary) -> void: d["zoom_stages"] = [])
	_assert_error(defs, "zoom_stages: mindestens eine Stufe nötig")


func test_zoom_stages_ascending_and_end_at_target() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void:
			var zs: Array = d["zoom_stages"]
			zs[1]["trees"] = 50.0
			zs[4]["trees"] = 2.0e6
	)
	_assert_error(defs, "zoom_stages[1].trees: Grenzen müssen aufsteigen")
	_assert_error(defs, "zoom_stages[4].trees: letzte Grenze muss target_trees sein")


func test_zoom_thresholds() -> void:
	var defs: Defs = Fixture.minimal_defs()
	assert_eq(defs.zoom_thresholds(), PackedFloat64Array([100.0, 1000.0, 1e4, 1e5, 1e6]))


func test_spawn_chain_limited_to_one_level() -> void:
	# p2 wird von p3 erzeugt; erzeugt p2 selbst p1, kennt die geschlossene Form das nicht.
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void: _producers(d)[1]["spawns"] = {"producer": "p1", "rate": 0.1}
	)
	_assert_error(defs, "producers[2].spawns.producer: Ziel darf selbst nichts erzeugen")
	_assert_error(defs, "producers[1].spawns: Erzeuger darf nicht replizieren oder erzeugt werden")


func test_spawn_target_must_not_replicate() -> void:
	var defs: Defs = _defs_with(
		func(d: Dictionary) -> void:
			_producers(d)[1]["replication"] = {"doubling_s": 10.0, "max_units": 100.0}
	)
	_assert_error(defs, "Ziel darf selbst nichts erzeugen/replizieren")
