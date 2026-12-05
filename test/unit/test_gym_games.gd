extends GutTest
## Gym-Minigames (User-Wunsch 2026-12-05): Wertung aus der Treffer-Liste, Faktor und Stempel
## ([GymTraining]), Timing-Klick ([GymTimingGame]) und Ziele anklicken ([GymTargetsGame]) als
## deterministische Logik, Konstanten und Validator ([GymGameDef]).

var defs: Defs
var gg: GymGameDef


func before_all() -> void:
	defs = Defs.load_file()
	gg = defs.progress.gym_game


func _grades(hit: int, perfect: int, miss: int) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for _i: int in perfect:
		out.append(GymTraining.GRADE_PERFECT)
	for _i: int in hit:
		out.append(GymTraining.GRADE_HIT)
	for _i: int in miss:
		out.append(GymTraining.GRADE_MISS)
	return out


# --- Wertung, Faktor, Stempel -------------------------------------------------------------


func test_rating_from_grades() -> void:
	assert_almost_eq(GymTraining.rating(gg, _grades(0, 10, 0), 10.0), 1.0, 1e-9, "alles perfekt")
	assert_almost_eq(GymTraining.rating(gg, _grades(10, 0, 0), 10.0), gg.pts_hit, 1e-9)
	assert_eq(
		GymTraining.rating(gg, _grades(0, 0, 10), 10.0), 0.0, "nur Fehlschläge: 0, nie negativ"
	)
	assert_eq(GymTraining.rating(gg, _grades(0, 30, 0), 10.0), 1.0, "begrenzt auf 1")
	assert_eq(GymTraining.rating(gg, PackedInt32Array(), 10.0), 0.0, "leere Runde")
	var mixed: float = GymTraining.rating(gg, _grades(4, 3, 3), 10.0)
	assert_almost_eq(
		mixed, (4.0 * gg.pts_hit + 3.0 * gg.pts_perfect + 3.0 * gg.pts_miss) / 10.0, 1e-9
	)


func test_rating_is_deterministic_and_order_free() -> void:
	var a: PackedInt32Array = PackedInt32Array([2, 1, 0, 2, 1])
	var b: PackedInt32Array = PackedInt32Array([1, 2, 2, 0, 1])
	assert_eq(GymTraining.rating(gg, a, 10.0), GymTraining.rating(gg, b, 10.0))
	assert_eq(GymTraining.rating(gg, a, 10.0), GymTraining.rating(gg, a, 10.0))


func test_factor_never_zero_and_perfect_is_double_mid() -> void:
	assert_gt(GymTraining.factor(gg, 0.0), 0.0, "schlechte Runde gibt wenig, nie null")
	assert_almost_eq(GymTraining.factor(gg, GymGameDef.MID_RATING), gg.factor_mid, 1e-9)
	assert_almost_eq(GymTraining.factor(gg, 1.0), gg.factor_max, 1e-9)
	assert_almost_eq(
		GymTraining.factor(gg, 1.0) / GymTraining.factor(gg, GymGameDef.MID_RATING),
		2.0,
		0.05,
		"perfekte Runde ca. doppelt so viel wie eine mittlere"
	)
	var last: float = 0.0
	for i: int in 21:
		var f: float = GymTraining.factor(gg, float(i) / 20.0)
		assert_true(f >= last, "Faktor steigt mit der Wertung")
		last = f
	assert_eq(GymTraining.factor(gg, -3.0), GymTraining.factor(gg, 0.0), "begrenzt")
	assert_eq(GymTraining.factor(gg, 9.0), GymTraining.factor(gg, 1.0), "begrenzt")


func test_tiers() -> void:
	assert_eq(GymTraining.tier(gg, 0.0), 0)
	assert_eq(GymTraining.tier(gg, 0.5), 2)
	assert_eq(GymTraining.tier(gg, 1.0), GymGameDef.TIER_COUNT - 1)
	var last: int = 0
	for i: int in 101:
		var t: int = GymTraining.tier(gg, float(i) / 100.0)
		assert_true(t >= last and t < GymGameDef.TIER_COUNT)
		last = t


func test_grades_encode_decode() -> void:
	var g: PackedInt32Array = PackedInt32Array([2, 1, 0, 2, 1])
	assert_eq(GymTraining.encode(g), "21021")
	assert_eq(GymTraining.decode("21021"), g)
	assert_eq(GymTraining.decode("2x91-1"), PackedInt32Array([2, 0, 0, 1, 0, 1]), "Unsinn: daneben")
	var long: PackedInt32Array = PackedInt32Array()
	long.resize(GymTraining.MAX_GRADES + 50)
	long.fill(1)
	assert_eq(GymTraining.encode(long).length(), GymTraining.MAX_GRADES)
	assert_eq(GymTraining.decode("1".repeat(200)).size(), GymTraining.MAX_GRADES)
	assert_true(GymTraining.MAX_GRADES <= GameCommand.MAX_TEXT, "passt ins Befehlsargument")


func test_every_stamp_text_exists_in_both_languages() -> void:
	var csv: String = FileAccess.get_file_as_string("res://data/i18n/strings.csv")
	for t: int in GymGameDef.TIER_COUNT:
		for v: int in 2:
			assert_true(csv.contains("GYM_RATE_%d_%d," % [t, v]), "Stempel %d/%d" % [t, v])


# --- Timing-Klick -------------------------------------------------------------------------


func _timing(seed_value: int = 5) -> GymTimingGame:
	return GymGame.create(GymGameDef.GAME_TIMING, gg, seed_value) as GymTimingGame


func test_pointer_bounces_between_edges() -> void:
	var g: GymTimingGame = _timing()
	var low: float = 1.0
	var high: float = 0.0
	for _i: int in 1600:
		g.advance(0.01)
		assert_true(g.pos >= 0.0 and g.pos <= 1.0, "Zeiger bleibt auf der Leiste")
		low = minf(low, g.pos)
		high = maxf(high, g.pos)
		if g.done:
			break
	assert_gt(high, 0.9)
	assert_true(g.done, "Ende nach der Zeit")
	assert_almost_eq(g.elapsed, g.duration, 0.02)


func test_press_in_zone_hits_and_tightens() -> void:
	var g: GymTimingGame = _timing()
	var speed0: float = g.speed
	var half0: float = g.zone_half
	g.pos = g.zone_center
	assert_eq(g.press(), GymTraining.GRADE_PERFECT, "Mitte der Zone = Perfekt")
	assert_gt(g.speed, speed0, "Zeiger wird schneller")
	assert_lt(g.zone_half, half0, "Zone wird kleiner")
	assert_eq(g.combo, 1)
	g.pos = g.zone_center + g.zone_half * 0.8
	assert_eq(g.press(), GymTraining.GRADE_HIT, "Rand der Zone = Treffer")
	assert_eq(g.combo, 2)
	assert_eq(g.hits, 2)
	assert_eq(g.perfects, 1)


func test_miss_resets_combo_but_does_not_end() -> void:
	var g: GymTimingGame = _timing()
	g.pos = g.zone_center
	g.press()
	g.pos = clampf(g.zone_center + 0.45, 0.0, 1.0)
	if absf(g.pos - g.zone_center) <= g.zone_half:
		g.pos = 0.0 if g.zone_center > 0.5 else 1.0
	assert_eq(g.press(), GymTraining.GRADE_MISS)
	assert_eq(g.combo, 0, "Fehlklick beendet die Serie")
	assert_eq(g.best_combo, 1)
	assert_false(g.done, "aber nicht die Runde")


func test_perfect_round_ends_after_reps_and_rates_one() -> void:
	var g: GymTimingGame = _timing()
	for _i: int in gg.t_reps:
		g.pos = g.zone_center
		g.press()
	assert_true(g.done, "Ende nach den Wiederholungen")
	assert_eq(g.grades.size(), gg.t_reps)
	assert_almost_eq(g.rating(), 1.0, 1e-9)
	assert_eq(g.press(), -1, "nach dem Ende keine Eingabe")


func test_zone_stays_on_bar_and_has_minimum() -> void:
	var g: GymTimingGame = _timing(9)
	for _i: int in gg.t_reps:
		assert_true(g.zone_center - g.zone_half >= 0.0 and g.zone_center + g.zone_half <= 1.0)
		g.pos = g.zone_center
		g.press()
	assert_true(g.zone_half >= gg.t_zone_min * 0.5 - 1e-9)


func test_same_seed_same_round() -> void:
	var a: GymTimingGame = _timing(42)
	var b: GymTimingGame = _timing(42)
	for _i: int in 5:
		assert_eq(a.zone_center, b.zone_center)
		a.pos = a.zone_center
		b.pos = b.zone_center
		a.press()
		b.press()
	assert_eq(a.grades, b.grades)


func test_do_nothing_round_still_gives_xp() -> void:
	var g: GymTimingGame = _timing()
	for _i: int in 2000:
		g.advance(0.01)
	assert_true(g.done)
	assert_eq(g.rating(), 0.0)
	var f: float = GymTraining.factor(gg, g.rating())
	assert_gt(f, 0.0, "auch Nichtstun gibt wenig statt nichts")


# --- Ziele anklicken ----------------------------------------------------------------------


func _targets(seed_value: int = 3) -> GymTargetsGame:
	return GymGame.create(GymGameDef.GAME_TARGETS, gg, seed_value) as GymTargetsGame


func _play_perfect(g: GymTargetsGame) -> void:
	for _i: int in 4000:
		g.advance(0.01)
		for m: GymTargetsGame.Marker in g.alive.duplicate():
			if m.age < 0.05:
				g.click(m.pos)
		if g.done:
			return


func test_markers_spawn_and_expire_as_misses() -> void:
	var g: GymTargetsGame = _targets()
	for _i: int in 4000:
		g.advance(0.01)
		assert_true(g.alive.size() <= gg.g_max_alive)
		for m: GymTargetsGame.Marker in g.alive:
			assert_lte(m.pos.length(), 1.0, "Markierung liegt im Feld")
		if g.done:
			break
	assert_true(g.done)
	assert_gt(g.spawned, 10, "genug Ziele in einer Runde")
	assert_eq(g.hits, 0)
	assert_eq(g.grades.size(), g.spawned, "jedes verblasste Ziel ist ein Fehlschlag")
	assert_eq(g.rating(), 0.0)


func test_quick_clicks_are_perfect_and_late_clicks_good() -> void:
	var g: GymTargetsGame = _targets()
	while g.alive.is_empty():
		g.advance(0.05)
	var m: GymTargetsGame.Marker = g.alive[0]
	assert_eq(g.click(m.pos), GymTraining.GRADE_PERFECT, "frisch angeklickt")
	while g.alive.is_empty():
		g.advance(0.05)
	var late: GymTargetsGame.Marker = g.alive[0]
	while late.age / late.life < gg.g_perfect_frac + 0.1 and g.alive.has(late):
		g.advance(0.05)
	assert_eq(g.click(late.pos), GymTraining.GRADE_HIT, "spät, aber noch da")
	assert_eq(g.combo, 2)


func test_stray_click_is_a_miss() -> void:
	var g: GymTargetsGame = _targets()
	assert_eq(g.click(Vector2(0.9, 0.9)), GymTraining.GRADE_MISS)
	assert_eq(g.combo, 0)
	assert_false(g.done)


func test_perfect_play_rates_high_and_doubles_a_mid_round() -> void:
	var g: GymTargetsGame = _targets()
	_play_perfect(g)
	assert_true(g.done)
	assert_gt(g.rating(), 0.95, "alles sofort angeklickt = fast voll")
	assert_gt(g.best_combo, 10)
	var f: float = GymTraining.factor(gg, g.rating())
	assert_gt(f, gg.factor_mid * 1.85)


func test_targets_same_seed_same_round() -> void:
	var a: GymTargetsGame = _targets(11)
	var b: GymTargetsGame = _targets(11)
	_play_perfect(a)
	_play_perfect(b)
	assert_eq(a.grades, b.grades)
	assert_eq(a.spawned, b.spawned)


func test_game_target_matches_device_mapping() -> void:
	for g: DefsProgress.GymDef in defs.progress.gym:
		var game: GymGame = GymGame.create(g.game, gg, 1)
		assert_eq(game.kind(), g.game, "%s: Spiel wie in balance.json" % g.id)
	assert_eq(defs.progress.gym_device("bench").game, GymGameDef.GAME_TIMING)
	assert_eq(defs.progress.gym_device("chop_stump").game, GymGameDef.GAME_TARGETS)
	var play: GymTimingGame = _timing()
	play.pos = play.zone_center
	play.press()
	var dev: DefsProgress.GymDef = defs.progress.gym_device("bench")
	assert_almost_eq(
		GymTraining.rating_for(gg, dev, play.grades),
		play.rating(),
		1e-9,
		"Spiel und Core rechnen gleich"
	)


# --- Konstanten ---------------------------------------------------------------------------


func test_validator_rejects_bad_constants() -> void:
	var raw: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string("res://data/balance.json")
	)
	raw["gym_game"]["factor"]["min"] = 0.0
	var d: Defs = Defs.from_dict(raw)
	assert_true(d.errors.size() > 0, "Faktor 0 (null XP) ist verboten")
	raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance.json"))
	raw["gym"][0]["game"] = "schach"
	assert_true(Defs.from_dict(raw).errors.size() > 0, "unbekanntes Spiel")
	raw = JSON.parse_string(FileAccess.get_file_as_string("res://data/balance.json"))
	raw["gym_game"]["tiers"] = [0.5, 0.2, 0.6, 0.8]
	assert_true(Defs.from_dict(raw).errors.size() > 0, "Stempel-Grenzen aufsteigend")


func test_old_save_with_gym_state_loads() -> void:
	var st: GameState = GameState.new_game(defs)
	st.host().gym = "bench"
	var back: GameState = GameState.from_dict(st.to_dict())
	assert_not_null(back)
	assert_eq(back.host().gym, "bench", "Gerät bleibt im Spielstand, nichts Neues nötig")
