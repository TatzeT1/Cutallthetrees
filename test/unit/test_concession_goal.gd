extends GutTest
## Concession mit einem Durchgang: Der Urwald ist das Ziel, Gesamtstand und Versatz (offset),
## Zuordnung Statistik-Bäume zu Weltbäumen ohne Kappung.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _conc() -> Concession:
	return Concession.new(defs.world, defs.target_trees, -1.0, 0)


func test_goal_is_the_whole_urwald() -> void:
	var a: Concession = _conc()
	assert_almost_eq(a.world_felled(defs.target_trees), a.total_world(), 1e-6)
	assert_almost_eq(a.stat_felled(a.total_world()), defs.target_trees, 1.0)
	assert_eq(a.urwald_cap(), defs.target_trees, "ohne Versatz ist der Urwald das Ziel")


func test_raw_mapping_inverts_and_is_not_capped() -> void:
	var a: Concession = _conc()
	for f: float in [1.0, 1.0e3, 5.0e4, 1.0e8, 1.0e11, defs.target_trees, defs.target_trees * 50.0]:
		assert_almost_eq(a.raw_stat(a.raw_world(f)) / f, 1.0, 1e-9, "umkehrbar bei %s" % f)
	assert_gt(a.raw_world(defs.target_trees * 10.0), a.total_world(), "Endlos läuft weiter")
	assert_eq(a.raw_world(-5.0), 0.0)
	assert_eq(a.raw_stat(-5.0), 0.0)


func test_offset_moves_the_front_back() -> void:
	var a: Concession = _conc()
	var f: float = 1.0e9
	var c0: float = a.world_felled(f)
	a.offset = 5000.0
	assert_almost_eq(a.world_felled(f), c0 - 5000.0, 1e-6, "Rang = Gesamtstand - Versatz")
	a.offset = 1.0e9
	assert_eq(a.world_felled(f), 0.0, "nie negativ")
	a.offset = 0.0
	assert_almost_eq(a.stat_felled(c0), f, f * 1e-9)


func test_urwald_cap_follows_the_offset() -> void:
	var a: Concession = _conc()
	var c0: float = a.urwald_cap()
	a.offset = 1000.0
	assert_gt(a.urwald_cap(), c0, "mit Versatz endet der Urwald später")
	assert_almost_eq(a.urwald_cap(), a.raw_stat(a.total_world() + 1000.0), 1.0)


func test_stat_factor_stays_sane_beyond_the_goal() -> void:
	var a: Concession = _conc()
	var n_end: float = a.factor(defs.target_trees)
	assert_between(n_end, 1.0e6, 1.0e9, "N am Ziel in der Größenordnung des Urwald-Endes")
	assert_true(is_finite(a.factor(defs.target_trees * 1.0e6)))
	assert_almost_eq(a.world_rate(1000.0, 10.0), 1000.0, 1e-9)


func test_small_linear_targets() -> void:
	var w: DefsWorld.WorldDef = DefsWorld.default_world()
	var a: Concession = Concession.new(w, 1000.0, -1.0, 0)
	assert_eq(a.knee, 0.0, "kleines Ziel: linear")
	assert_almost_eq(a.raw_stat(a.raw_world(500.0)), 500.0, 1e-9)
	assert_almost_eq(a.urwald_cap(), 1000.0, 1e-9)
	assert_gt(a.world_felled(1.0e12), 0.0)
