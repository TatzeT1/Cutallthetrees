extends GutTest
## Minigame-Baukasten der Hand-Stationen (Paket B10): Zonen (Perfekt, äußeres Fenster, Fehlschlag),
## Takt und Taktmarken, Halten, Kurbel, Hämmern, Determinismus, keine Auto-Einstellung und die
## Anbindung an die Station (Zone aus Tempo, Dauer aus Mindestdauer).

const DT: float = 0.01


func _run_to(m: Minigame, u: float) -> void:
	while m.progress() < u - 0.0001 and not m.done:
		m.advance(DT)


func _mk(kind: String, zone: float = 0.2, param: float = 0.0, seed_value: int = 5) -> Minigame:
	return Minigame.create(kind, zone, param, 2.0, seed_value)


func test_marks_never_too_early_or_off_the_bar() -> void:
	for kind: String in DefsHandStations.MINIGAMES:
		for sv: int in 30:
			var m: Minigame = _mk(kind, 0.2, 6.0, sv)
			assert_false(m.marks.is_empty(), kind)
			for u: float in m.marks:
				assert_gte(u, 0.1, "%s: Marke nicht am Anfang" % kind)
				assert_lte(u, Minigame.MARK_MAX + 0.001, "%s: Marke vor dem Ende" % kind)
			if kind == Minigame.TAKT:
				assert_gte(m.marks[0], Minigame.MARK_MIN, "Takt nicht vor Mindestdauer")


func test_takt_perfect_normal_and_miss_zones() -> void:
	var m: Minigame = _mk(Minigame.TAKT)
	_run_to(m, m.marks[0])
	assert_eq(m.press(), Minigame.GRADE_PERFECT, "Mitte der Zone ist perfekt")
	assert_true(m.done)
	assert_eq(m.result, Minigame.RESULT_PERFECT)
	assert_eq(m.command_grade(), 1)
	m = _mk(Minigame.TAKT)
	var mid: float = (m.inner_half() + m.outer_half()) * 0.5
	_run_to(m, m.marks[0] + mid)
	assert_eq(m.press(), Minigame.GRADE_HIT, "zwischen innen und außen ist normal")
	assert_eq(m.result, Minigame.RESULT_NORMAL)
	assert_eq(m.command_grade(), 0)
	m = _mk(Minigame.TAKT)
	_run_to(m, 0.1)
	assert_eq(m.press(), Minigame.GRADE_MISS, "zu früh ist ein Fehlschlag")
	assert_eq(m.result, Minigame.RESULT_MISS)
	assert_false(m.succeeded())


func test_zone_widths_follow_zone_and_outer_is_wider() -> void:
	var m: Minigame = _mk(Minigame.TAKT, 0.3)
	assert_almost_eq(m.inner_half(), 0.15, 0.0001)
	assert_almost_eq(m.outer_half(), 0.15 * Minigame.OUTER_MULT, 0.0001)
	var narrow: Minigame = _mk(Minigame.TAKT, 0.15)
	assert_lt(narrow.inner_half(), m.inner_half())


func test_no_input_never_becomes_a_gang() -> void:
	for kind: String in DefsHandStations.MINIGAMES:
		var m: Minigame = _mk(kind, 0.2, 6.0)
		for _i: int in 800:
			m.advance(DT)
		assert_true(m.done, "%s endet von selbst" % kind)
		assert_eq(m.result, Minigame.RESULT_MISS, "%s: ohne Eingabe kein Gang" % kind)


func test_ring_shares_the_window_logic() -> void:
	var m: Minigame = _mk(Minigame.RING)
	_run_to(m, m.marks[0])
	assert_eq(m.press(), Minigame.GRADE_PERFECT)


func test_hold_releases_in_zone() -> void:
	var m: Minigame = _mk(Minigame.HALTEN)
	m.advance(0.3)
	m.press()
	assert_true(m.holding)
	var target: float = m.marks[0] * m.cycle_s
	var t: float = 0.0
	while t < target - 0.0001:
		m.advance(DT)
		t += DT
	assert_eq(m.release(), Minigame.GRADE_PERFECT)
	assert_eq(m.result, Minigame.RESULT_PERFECT)
	m = _mk(Minigame.HALTEN)
	m.press()
	m.advance(0.2)
	assert_eq(m.release(), Minigame.GRADE_MISS, "zu früh losgelassen")
	assert_eq(m.result, Minigame.RESULT_MISS)


func test_crank_needs_both_marks() -> void:
	var m: Minigame = _mk(Minigame.KREISEN)
	assert_eq(m.marks.size(), 2)
	_run_to(m, m.marks[0])
	assert_eq(m.press(), Minigame.GRADE_PERFECT)
	assert_false(m.done, "nach der ersten Marke läuft die Kurbel weiter")
	_run_to(m, m.marks[1])
	assert_eq(m.press(), Minigame.GRADE_PERFECT)
	assert_true(m.done)
	assert_eq(m.result, Minigame.RESULT_PERFECT)


func test_hammer_beats_and_stray_clicks() -> void:
	var m: Minigame = _mk(Minigame.HAEMMERN, 0.2, 5.0)
	assert_eq(m.marks.size(), 5)
	# Ein Fehlschlag zwischen den Takten wird verziehen.
	_run_to(m, (m.marks[0] + m.marks[1]) * 0.5)
	m.press()
	for i: int in m.marks.size():
		_run_to(m, m.marks[i])
		m.press()
	assert_true(m.done)
	assert_true(m.succeeded(), "alle Marken getroffen, trotz Fehlschlag dazwischen")
	var lazy: Minigame = _mk(Minigame.HAEMMERN, 0.2, 5.0)
	for i: int in 3:
		_run_to(lazy, lazy.marks[i])
		lazy.press()
	for _k: int in 400:
		lazy.advance(DT)
	assert_eq(lazy.result, Minigame.RESULT_MISS, "fehlende Schläge: Fehlschlag")


func test_deterministic_with_same_seed() -> void:
	var a: Minigame = _mk(Minigame.TAKT, 0.2, 0.0, 99)
	var b: Minigame = _mk(Minigame.TAKT, 0.2, 0.0, 99)
	assert_eq(a.marks, b.marks)
	var c: Minigame = _mk(Minigame.TAKT, 0.2, 0.0, 100)
	assert_ne(a.marks, c.marks)


func test_unknown_kind_runs_as_takt() -> void:
	var m: Minigame = Minigame.create("quatsch", 0.2, 0.0, 2.0, 1)
	assert_eq(m.kind, Minigame.TAKT)


func test_signals() -> void:
	var m: Minigame = _mk(Minigame.TAKT)
	watch_signals(m)
	_run_to(m, m.marks[0])
	m.press()
	assert_signal_emitted(m, "graded")
	assert_signal_emitted_with_parameters(m, "finished", [Minigame.RESULT_PERFECT])


func test_for_station_uses_tempo_zone_and_gap() -> void:
	var defs: Defs = Defs.load_file()
	var st: GameState = GameState.new_game(defs)
	var p: PlayerState = st.host()
	var sd: DefsHandStations.StationDef = defs.base.hand.station("saw_bench")
	var rec: Dictionary = {"boost": 1000}
	var m: Minigame = Minigame.for_station(defs, st, p, sd, rec, 1)
	assert_eq(m.kind, sd.minigame_type)
	assert_gte(m.zone, defs.base.hand.hand.zone_min, "Perfekt-Zone nie unter 15 %")
	assert_almost_eq(m.cycle_s, float(HandStations.gap_ticks(defs, st, p, sd, rec)) / 10.0, 0.001)
	# Nach einem Perfekt-Gang (Bonus-Tempo) wird der Lauf kürzer.
	var fast: Minigame = Minigame.for_station(defs, st, p, sd, {"boost": 1500}, 1)
	assert_lt(fast.cycle_s, m.cycle_s)
