extends GutTest
## Concession im Plantagen-Kreislauf (FORTSCHRITT 7.5): Ziel jenseits des Urwalds (goal_mult),
## Urwald-Rang getrennt vom Gesamtstand (offset), Fortschreiben von F ohne Kappung.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _conc(mult: float) -> Concession:
	return Concession.new(defs.world, defs.target_trees, -1.0, 0, mult)


func test_mult_one_is_unchanged() -> void:
	var a: Concession = _conc(1.0)
	assert_eq(a.total_world(), a.urwald_world())
	assert_almost_eq(a.world_felled(defs.target_trees), a.total_world(), 1e-6)
	assert_almost_eq(a.stat_felled(a.total_world()), defs.target_trees, 1.0)
	assert_eq(a.urwald_cap(), defs.target_trees, "ohne Mehrziel ist der Urwald das Ziel")


func test_goal_larger_than_urwald() -> void:
	var a: Concession = _conc(1.2)
	assert_almost_eq(a.total_world(), a.urwald_world() * 1.2, 1e-6)
	# Gesamtstand am Ziel = Gesamtwelt, der Urwald endet deutlich vorher.
	assert_almost_eq(a.raw_world(defs.target_trees), a.total_world(), 1e-3)
	assert_lt(a.urwald_cap(), defs.target_trees * 0.5, "Urwald endet weit vor dem Ziel")
	assert_almost_eq(a.world_felled(a.urwald_cap()), a.urwald_world(), 1e-3)
	assert_almost_eq(a.world_felled(defs.target_trees), a.urwald_world(), 1e-6, "Front gekappt")


func test_raw_mapping_inverts_and_is_not_capped() -> void:
	var a: Concession = _conc(1.1)
	for f: float in [1.0, 1.0e3, 5.0e4, 1.0e8, 1.0e11, defs.target_trees, defs.target_trees * 50.0]:
		assert_almost_eq(a.raw_stat(a.raw_world(f)) / f, 1.0, 1e-9, "umkehrbar bei %s" % f)
	assert_gt(a.raw_world(defs.target_trees * 10.0), a.total_world(), "Endlos läuft weiter")
	assert_eq(a.raw_world(-5.0), 0.0)
	assert_eq(a.raw_stat(-5.0), 0.0)


func test_offset_moves_the_front_back() -> void:
	var a: Concession = _conc(1.1)
	var f: float = 1.0e9
	var c0: float = a.world_felled(f)
	a.offset = 5000.0
	assert_almost_eq(a.world_felled(f), c0 - 5000.0, 1e-6, "Urwald-Rang = Gesamtstand - Plantage")
	a.offset = 1.0e9
	assert_eq(a.world_felled(f), 0.0, "nie negativ")
	a.offset = 0.0
	assert_almost_eq(a.stat_felled(c0), f, f * 1e-9)


func test_advance_stat_adds_world_equivalents() -> void:
	var a: Concession = _conc(1.1)
	var f: float = 1.0e9
	var f2: float = a.advance_stat(f, 100.0)
	assert_almost_eq(a.raw_world(f2) - a.raw_world(f), 100.0, 1e-6)
	assert_almost_eq(f2 / f, exp(100.0 / a.knee), 1e-9, "F wächst um exp(dc / A)")
	assert_eq(a.advance_stat(f, 0.0), f)
	assert_eq(a.advance_stat(f, -3.0), f)
	# Früh (linearer Bereich): ein Weltbaum ein Baum.
	assert_almost_eq(a.advance_stat(100.0, 50.0), 150.0, 1e-9)
	# Jenseits des Ziels bleibt N endlich und wächst weiter.
	var g: float = defs.target_trees * 4.0
	assert_gt(a.advance_stat(g, 10.0), g)
	assert_gt(a.factor(g), a.factor(defs.target_trees))


func test_stat_factor_stays_sane_beyond_the_urwald() -> void:
	var a: Concession = _conc(1.1)
	var n_end: float = a.factor(defs.target_trees)
	assert_between(n_end, 1.0e6, 1.0e9, "N am Ziel in der Größenordnung des Urwald-Endes")
	assert_true(is_finite(a.factor(defs.target_trees * 1.0e6)))
	assert_almost_eq(a.world_rate(1000.0, 10.0), 1000.0, 1e-9)


func test_urwald_cap_follows_the_plantation() -> void:
	var a: Concession = _conc(1.1)
	var c0: float = a.urwald_cap()
	a.offset = 1000.0
	assert_gt(a.urwald_cap(), c0, "mehr Plantagenernte, mehr F bei erschöpftem Urwald")
	assert_almost_eq(a.urwald_cap(), a.raw_stat(a.urwald_world() + 1000.0), 1.0)


func test_small_linear_targets() -> void:
	var w: DefsWorld.WorldDef = DefsWorld.default_world()
	var a: Concession = Concession.new(w, 1000.0, -1.0, 0, 1.5)
	assert_eq(a.knee, 0.0, "kleines Ziel: linear")
	assert_almost_eq(a.raw_stat(a.raw_world(500.0)), 500.0, 1e-9)
	assert_almost_eq(a.urwald_cap(), a.raw_stat(a.urwald_world()), 1e-9)
	assert_gt(a.world_felled(1.0e12), 0.0)


func test_balance_goal_mult_is_valid() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	assert_between(defs.world.goal_mult, 1.0, 3.0)
