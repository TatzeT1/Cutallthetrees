extends GutTest
## Debug-Werkzeuge (M2 Teil D, src/core/debug_tools.gd): Kapital, Vorspulen, Stufen,
## Checkpoint-Dateien. Schreibt nur in einen eigenen Testordner unter user://.

const DIR: String = "user://test_debug_tools"

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func after_each() -> void:
	if not DirAccess.dir_exists_absolute(DIR):
		return
	for f: String in DirAccess.get_files_at(DIR):
		DirAccess.remove_absolute(DIR.path_join(f))
	DirAccess.remove_absolute(DIR)


func test_multiply_capital() -> void:
	var st: GameState = GameState.new_game(defs)
	st.capital = 0.0
	assert_eq(DebugTools.multiply_capital(st, 10.0), 100.0, "0 $ startet bei 10 $")
	assert_eq(DebugTools.multiply_capital(st, 10.0), 1000.0)
	assert_eq(DebugTools.multiply_capital(st, -2.0), 1000.0, "ungültiger Faktor ändert nichts")
	assert_eq(DebugTools.multiply_capital(st, INF), 1000.0)


func test_skip_time_matches_ticks() -> void:
	var a: GameState = GameState.new_game(defs)
	a.bought["p1"] = 10
	var b: GameState = a.copy()
	var sim_a: Simulation = Simulation.new(defs, 5)
	var sim_b: Simulation = Simulation.new(defs, 5)
	var felled: float = DebugTools.skip_time(sim_a, a, 600.0)
	for i: int in 6000:
		sim_b.tick(b, Simulation.TICK_DT)
	assert_gt(felled, 0.0)
	assert_almost_eq(a.felled, b.felled, 1e-6 * maxf(b.felled, 1.0), "wie 6000 Ticks")
	assert_almost_eq(a.play_time_s, 600.0, 1e-6)
	assert_eq(DebugTools.skip_time(sim_a, a, -5.0), 0.0)
	assert_eq(DebugTools.skip_time(sim_a, a, NAN), 0.0)
	var c: GameState = GameState.new_game(defs)
	DebugTools.skip_time(Simulation.new(defs, 1), c, 1e9)
	assert_almost_eq(c.play_time_s, DebugTools.MAX_SKIP_S, 1e-6, "Sprung begrenzt")


func test_unlock_next_producer() -> void:
	var st: GameState = GameState.new_game(defs)
	st.bought.clear()
	assert_eq(DebugTools.unlock_next_producer(defs, st), "p1")
	assert_eq(DebugTools.unlock_next_producer(defs, st), "p2")
	assert_eq(st.get_bought("p2"), 1)
	var eco: Economy = Economy.new(defs)
	assert_true(eco.is_producer_unlocked(st, "p3"), "übernächste Stufe kaufbar")
	for p: Defs.ProducerDef in defs.producers:
		st.bought[p.id] = 1
	assert_eq(DebugTools.unlock_next_producer(defs, st), "", "alles gekauft")


func test_jump_to_next_stage() -> void:
	var th: PackedFloat64Array = defs.zoom_thresholds()
	var st: GameState = GameState.new_game(defs)
	assert_eq(DebugTools.jump_to_next_stage(st, th), 1)
	assert_eq(st.felled, th[0])
	assert_eq(DebugTools.jump_to_next_stage(st, th), 2)
	assert_eq(st.felled, th[1])
	st.felled = th[th.size() - 2] + 5.0
	assert_eq(DebugTools.jump_to_next_stage(st, th), -1, "letzte Stufe endet mit dem Spiel")
	assert_eq(st.felled, th[th.size() - 2] + 5.0, "unverändert")
	assert_eq(DebugTools.jump_to_next_stage(st, PackedFloat64Array([5.0])), -1)


func test_checkpoint_roundtrip_with_meta() -> void:
	var st: GameState = GameState.new_game(defs)
	st.bought["p2"] = 7
	st.capital = 1234.5678901234567
	var path: String = DIR.path_join("cp.json")
	assert_eq(DebugTools.save_checkpoint(st, path, 42.0, {"tier": "x"}), OK)
	var back: GameState = DebugTools.load_checkpoint(path, defs)
	assert_not_null(back)
	assert_eq(back.get_bought("p2"), 7)
	assert_eq(back.capital, st.capital, "bitgenau")
	assert_eq(back.last_saved_unix, 42.0)
	assert_eq(DebugTools.checkpoint_meta(path), {"tier": "x"})
	var text: String = DebugTools.checkpoint_text(st, 1.0)
	assert_false(text.contains(DebugTools.META_KEY), "ohne Herkunft kein Zusatzfeld")


func test_bad_checkpoints() -> void:
	assert_null(DebugTools.load_checkpoint(DIR.path_join("fehlt.json"), defs))
	assert_null(DebugTools.parse_checkpoint("{kaputt", defs))
	assert_null(DebugTools.parse_checkpoint("[1, 2]", defs))
	assert_eq(DebugTools.checkpoint_meta(DIR.path_join("fehlt.json")), {})
