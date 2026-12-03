extends GutTest
## Migration Werk F2 -> Fabrik F3 (M5.9 Paket D, `docs/HOLZWIRTSCHAFT.md` 9.7) mit den alten
## Ständen aus data/checkpoints: Erstattung bis `spent` plus 10 % Gutschrift, gratis Annahme
## und Lager an der alten Annahme-Stelle, Veredelungen bleiben, nichts wird doppelt erstattet.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func before_each() -> void:
	defs.factory3.active = true


func after_each() -> void:
	defs.factory3.active = true


func _raw(id: String) -> Dictionary:
	var text: String = FileAccess.get_file_as_string(DebugTools.BUILTIN[id])
	var d: Variant = JSON.parse_string(text)
	assert_eq(typeof(d), TYPE_DICTIONARY)
	return d


func _old_intake(raw: Dictionary) -> Array:
	var ents: Array = (raw["factory"] as Dictionary)["entities"]
	for e: Variant in ents:
		if (e as Array)[3] == "intake":
			return e
	return []


func test_checkpoints_migrate_with_refund_credit_and_gifts() -> void:
	for id: String in ["p3", "p5", "p10"]:
		var raw: Dictionary = _raw(id)
		var fl: Dictionary = raw["factory"]
		var spent: float = fl["spent"]
		var capital: float = raw["capital"]
		var level: int = raw["refinement_level"]
		var st: GameState = DebugTools.load_checkpoint(DebugTools.BUILTIN[id], defs)
		assert_not_null(st, id)
		# Fabrik-Umbau C: Bei P3 steht (billigere Produzenten) noch kein altes Werk: nichts zu migrieren.
		if (fl["entities"] as Array).is_empty():
			assert_null(st.works, "%s: ohne altes Werk kein F3-Werk" % id)
			continue
		assert_not_null(st.works, "%s: Werk F3 da" % id)
		assert_eq(st.refinement_level, level, "%s: Veredelungen bleiben" % id)
		assert_almost_eq(
			st.capital, capital + spent * 1.1, spent * 1e-9 + 1e-6, "%s: Erstattung + 10 %%" % id
		)
		var w: FactoryWorks = st.works
		assert_eq(w.map.count(), 2, "%s: Annahme und Lager" % id)
		assert_eq(w.map.count_type("intake"), 1)
		assert_eq(w.map.count_type("storage_s"), 1)
		assert_eq(w.spent, 0.0, "%s: Geschenke kosten nichts" % id)
		assert_eq(w.free, {"intake": 1, "storage_s": 1} as Dictionary[String, int])
		assert_true(st.factory.entities.is_empty(), "%s: altes Werk zurückgebaut" % id)
		assert_eq(st.factory.spent, 0.0)
		assert_true(st.factory.f3_migrated)
		# Die Annahme steht an der alten Stelle (kleinste Zelle der 2 x 2: 44 + x, 18 - y).
		var old: Array = _old_intake(raw)
		if not old.is_empty():
			var ip: FactoryMap.Part = w.map.part(w.intake_ids()[0])
			assert_eq(ip.cx, 44 + (old[0] as int), "%s: cx" % id)
			assert_eq(ip.cz, 18 - (old[1] as int), "%s: cz" % id)
		# Annahme -> Lager sind verbunden (Direktverbindung).
		assert_eq(w.net.segments.size(), 1, "%s: Link Annahme -> Lager" % id)


func test_no_double_refund_after_save_and_load() -> void:
	var st: GameState = DebugTools.load_checkpoint(DebugTools.BUILTIN["p5"], defs)
	var text: String = SaveCodec.serialize(st, 1.7e9)
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, 1.7e9)
	assert_true(back.ok)
	assert_eq(back.state.capital, st.capital, "zweites Laden erstattet nichts mehr")
	assert_false(back.state.factory.f3_migrated)
	assert_eq(back.state.digest(), st.digest())
	assert_eq(back.state.works.map.count(), 2)
	assert_true(back.state.factory.entities.is_empty())
	assert_true(back.state.to_dict().has("maps"))


func test_session_reports_migration_once_and_runs() -> void:
	var st: GameState = DebugTools.load_checkpoint(DebugTools.BUILTIN["p3"], defs)
	var s: GameSession = GameSession.start(defs, st, st.last_saved_unix + 1.0, 3)
	assert_false(st.factory.f3_migrated, "Flag eingelöst")
	var before: float = s.state.felled
	for _i: int in 50:
		s.advance(0.5)
	assert_gt(s.state.felled, before, "läuft weiter")


func test_old_path_keeps_the_old_layout() -> void:
	defs.factory3.active = false
	var raw: Dictionary = _raw("p3")
	var st: GameState = DebugTools.load_checkpoint(DebugTools.BUILTIN["p3"], defs)
	assert_null(st.works)
	assert_eq(
		st.factory.entities.size(), ((raw["factory"] as Dictionary)["entities"] as Array).size()
	)
	assert_false(st.to_dict().has("maps"))
