extends GutTest
## Gym-Minigames Teil 2 (User-Wunsch 2026-12-05): Rhythmus (Laufband, [GymRhythmGame]), Halten
## (Klimmzug, [GymHoldGame]), Kombos (Boxsack, [GymComboGame]) und Kreisen (Hantelständer,
## [GymCircleGame]) als deterministische Logik, dazu Konstanten und Zuordnung der Geräte.

var defs: Defs
var gg: GymGameDef


func before_all() -> void:
	defs = Defs.load_file()
	gg = defs.progress.gym_game


# --- Rhythmus (Laufband) ------------------------------------------------------------------


func _rhythm(seed_value: int = 4) -> GymRhythmGame:
	return GymGame.create(GymGameDef.GAME_RHYTHM, gg, seed_value) as GymRhythmGame


## Spielt die Runde: bei jedem Schritt zur Sollzeit plus [param offset] die richtige Taste (jede
## [param wrong_every]-te falsch).
func _play_rhythm(g: GymRhythmGame, offset: float, wrong_every: int = 0) -> void:
	var i: int = 0
	while not g.done:
		if g.first < g.notes.size():
			var n: GymRhythmGame.Note = g.notes[g.first]
			if absf(g.elapsed - (n.t + offset)) < 0.005:
				var d: int = n.dir
				if wrong_every > 0 and i % wrong_every == 0:
					d = 1 - d
				g.press_dir(d)
				i += 1
		g.advance(0.01)


func test_rhythm_beat_speeds_up_and_fits_round() -> void:
	var times: PackedFloat64Array = GymRhythmGame.schedule(gg)
	assert_gt(times.size(), 14, "genug Schritte für eine Runde")
	assert_lt(times.size(), GymTraining.MAX_GRADES)
	assert_lt(times[times.size() - 1], gg.r_duration_s - gg.r_window_s, "alle vor dem Ende")
	var first_gap: float = times[1] - times[0]
	var last_gap: float = times[times.size() - 1] - times[times.size() - 2]
	assert_lt(last_gap, first_gap, "Takt wird schneller")
	assert_gte(last_gap, gg.r_beat_min_s - 1e-9)
	assert_eq(_rhythm().notes.size(), times.size())
	assert_eq(_rhythm().target(), float(times.size()))


func test_rhythm_on_beat_is_perfect() -> void:
	var g: GymRhythmGame = _rhythm()
	_play_rhythm(g, 0.0)
	assert_true(g.done)
	assert_eq(g.grades.size(), g.notes.size())
	assert_almost_eq(g.rating(), 1.0, 1e-9)
	assert_eq(g.best_combo, g.notes.size())


func test_rhythm_edge_of_window_hits_but_wrong_side_misses() -> void:
	var g: GymRhythmGame = _rhythm()
	_play_rhythm(g, gg.r_window_s * 0.8)
	assert_eq(g.perfects, 0, "am Rand des Fensters nie Perfekt")
	assert_eq(g.hits, g.notes.size(), "aber alles getroffen")
	var h: GymRhythmGame = _rhythm()
	_play_rhythm(h, 0.0, 2)
	assert_lt(h.rating(), 0.9, "jede zweite Taste falsch kostet")
	assert_gt(h.grades.count(GymTraining.GRADE_MISS), 5, "falsche Seite ist daneben")


func test_rhythm_idle_round_is_all_misses_and_stray_press_costs() -> void:
	var g: GymRhythmGame = _rhythm()
	for _i: int in 2000:
		g.advance(0.01)
	assert_true(g.done)
	assert_eq(g.grades.size(), g.notes.size(), "jeder verpasste Schritt zählt")
	assert_eq(g.rating(), 0.0)
	var s: GymRhythmGame = _rhythm()
	assert_eq(s.press_dir(GymGame.DIR_LEFT), GymTraining.GRADE_MISS, "Taste ohne Schritt")
	assert_eq(s.press_dir(GymGame.DIR_UP), -1, "oben/unten gibt es hier nicht")


func test_rhythm_same_seed_same_round() -> void:
	var a: GymRhythmGame = _rhythm(21)
	var b: GymRhythmGame = _rhythm(21)
	for i: int in a.notes.size():
		assert_eq(a.notes[i].dir, b.notes[i].dir)
	_play_rhythm(a, 0.0)
	_play_rhythm(b, 0.0)
	assert_eq(a.grades, b.grades)


func test_key_spam_is_capped_at_the_command_length() -> void:
	var g: GymRhythmGame = _rhythm()
	for _i: int in 200:
		g.press_dir(GymGame.DIR_LEFT)
	assert_lte(g.grades.size(), GymTraining.MAX_GRADES, "Anzeige und Core rechnen dasselbe")


# --- Halten (Klimmzug) --------------------------------------------------------------------


func _hold(seed_value: int = 6) -> GymHoldGame:
	return GymGame.create(GymGameDef.GAME_HOLD, gg, seed_value) as GymHoldGame


## Runde mit [param skill] 0…1: Die Maus gleicht die Störung zu diesem Anteil aus.
func _play_hold(g: GymHoldGame, holding: bool, skill: float) -> void:
	g.set_hold(holding)
	for _i: int in 3000:
		if g.done:
			break
		g.pointer(Vector2(-g.wobble(g.elapsed + 0.01) * skill, 0.0))
		g.advance(0.01)


func test_hold_perfect_tracking_rates_one() -> void:
	var g: GymHoldGame = _hold()
	_play_hold(g, true, 1.0)
	assert_true(g.done)
	assert_eq(g.grades.size(), GymHoldGame.tick_count(gg))
	assert_almost_eq(g.rating(), 1.0, 1e-9)
	assert_almost_eq(g.zone_s, gg.h_duration_s, 0.1, "die ganze Zeit im Ziel")


func test_hold_without_key_gives_nothing() -> void:
	var g: GymHoldGame = _hold()
	_play_hold(g, false, 1.0)
	assert_true(g.done)
	assert_eq(g.zone_s, 0.0)
	assert_eq(g.rating(), 0.0, "ohne Halten keine Wertung")


func test_hold_ignoring_the_wobble_rates_low() -> void:
	var g: GymHoldGame = _hold()
	_play_hold(g, true, 0.0)
	var good: GymHoldGame = _hold()
	_play_hold(good, true, 1.0)
	assert_lt(g.rating(), 0.7, "Wackeln ohne Gegensteuern kostet")
	assert_gt(good.rating(), g.rating())


func test_hold_wobble_grows_and_pointer_is_clamped() -> void:
	var g: GymHoldGame = _hold()
	var early: float = 0.0
	var late: float = 0.0
	for i: int in 300:
		early = maxf(early, absf(g.wobble(float(i) * 0.01)))
		late = maxf(late, absf(g.wobble(gg.h_duration_s - float(i) * 0.01)))
	assert_lte(late, gg.h_amp_end + 1e-9)
	assert_gt(late, early * 0.9, "Störung wächst im Lauf der Runde")
	g.pointer(Vector2(9.0, 3.0))
	assert_eq(g.pointer_x, 1.0)


# --- Kombos (Boxsack) ---------------------------------------------------------------------


func _combo(seed_value: int = 8) -> GymComboGame:
	return GymGame.create(GymGameDef.GAME_COMBO, gg, seed_value) as GymComboGame


func _do_seq(g: GymComboGame, wait: float) -> int:
	g.advance(wait)
	var last: int = -1
	for k: int in g.seq.duplicate():
		last = g.press_dir(k)
	return last


func test_combo_sequences_grow_and_have_no_repeats() -> void:
	var g: GymComboGame = _combo()
	var lens: Array[int] = []
	for _i: int in gg.c_reps:
		lens.append(g.seq.size())
		for j: int in range(1, g.seq.size()):
			assert_ne(g.seq[j], g.seq[j - 1], "nie dieselbe Taste zweimal")
		_do_seq(g, 0.0)
	assert_eq(lens[0], gg.c_len_start)
	assert_gt(lens[lens.size() - 1], lens[0], "Länge steigt")
	assert_lte(lens[lens.size() - 1], gg.c_len_max)


func test_combo_quick_is_perfect_slow_is_good() -> void:
	var g: GymComboGame = _combo()
	assert_eq(_do_seq(g, 0.1), GymTraining.GRADE_PERFECT)
	assert_eq(_do_seq(g, g.seq_limit * 0.9), GymTraining.GRADE_HIT)
	assert_eq(g.combo, 2)


func test_combo_wrong_key_misses_and_restarts() -> void:
	var g: GymComboGame = _combo()
	assert_eq(g.press_dir(g.seq[0]), GymGame.PRESS_PARTIAL, "richtige erste Taste")
	assert_eq(g.step, 1)
	var wrong: int = (g.seq[1] + 1) % GymGame.DIR_COUNT
	assert_eq(g.press_dir(wrong), GymTraining.GRADE_MISS)
	assert_eq(g.step, 0, "von vorn")
	assert_eq(g.combo, 0)
	assert_false(g.done)


func test_combo_timeout_is_a_miss_and_round_ends_after_reps() -> void:
	var g: GymComboGame = _combo()
	g.advance(g.seq_limit + 0.01)
	assert_eq(g.grades[0], GymTraining.GRADE_MISS)
	assert_eq(g.sequences, 1)
	var p: GymComboGame = _combo()
	for _i: int in gg.c_reps:
		_do_seq(p, 0.05)
	assert_true(p.done, "Ende nach den Folgen")
	assert_almost_eq(p.rating(), 1.0, 1e-9)
	assert_eq(p.press_dir(GymGame.DIR_LEFT), -1)


func test_combo_idle_round_ends_with_zero_rating() -> void:
	var g: GymComboGame = _combo()
	for _i: int in 3000:
		g.advance(0.01)
	assert_true(g.done)
	assert_eq(g.rating(), 0.0)


# --- Kreisen (Hantelständer) --------------------------------------------------------------


func _circle(seed_value: int = 2) -> GymCircleGame:
	return GymGame.create(GymGameDef.GAME_CIRCLE, gg, seed_value) as GymCircleGame


## Kreist mit [param rev_at] (Umdrehungen je s als Funktion der Zeit) auf Radius [param r].
func _spin(g: GymCircleGame, rev_at: Callable, r: float = 0.75, sgn: float = 1.0) -> void:
	var ang: float = 0.0
	while not g.done:
		ang += sgn * TAU * (rev_at.call(g.elapsed) as float) * 0.01
		g.pointer(Vector2(cos(ang), sin(ang)) * r)
		g.advance(0.01)


func test_circle_steady_pace_rates_high() -> void:
	var g: GymCircleGame = _circle()
	_spin(g, func(_t: float) -> float: return 1.2)
	assert_true(g.done)
	assert_almost_eq(g.ref_tempo, 1.2, 0.1, "Bezugstempo aus dem ersten Abschnitt")
	assert_gt(g.rating(), 0.95)
	assert_lte(g.grades.size(), GymCircleGame.tick_count(gg) + 1, "ein Abschnitt läuft ein")


func test_circle_direction_does_not_matter_but_reversal_does() -> void:
	var g: GymCircleGame = _circle()
	_spin(g, func(_t: float) -> float: return 1.0, 0.75, -1.0)
	assert_gt(g.rating(), 0.95, "gegen den Uhrzeigersinn geht auch")
	var h: GymCircleGame = _circle()
	_spin(h, func(t: float) -> float: return 1.0 if int(t / 2.0) % 2 == 0 else -1.0)
	assert_lt(h.rating(), g.rating() - 0.2, "Richtungswechsel kosten")


func test_circle_wobbly_pace_rates_lower_than_steady() -> void:
	var steady: GymCircleGame = _circle()
	_spin(steady, func(_t: float) -> float: return 1.5)
	var wild: GymCircleGame = _circle()
	_spin(wild, func(t: float) -> float: return 1.5 + 0.9 * sin(t * 2.5))
	assert_lt(wild.rating(), steady.rating() - 0.2, "Bewertung nach Gleichmäßigkeit")


func test_circle_idle_or_too_close_to_center_is_nothing() -> void:
	var g: GymCircleGame = _circle()
	for _i: int in 2000:
		g.advance(0.01)
	assert_true(g.done)
	assert_eq(g.rating(), 0.0)
	assert_eq(g.ref_tempo, 0.0, "ohne Kreisen kein Bezugstempo")
	var c: GymCircleGame = _circle()
	_spin(c, func(_t: float) -> float: return 1.2, gg.k_min_radius * 0.5)
	assert_eq(c.rating(), 0.0, "zu nah an der Mitte zählt nicht")


func test_circle_too_slow_misses() -> void:
	var slow: GymCircleGame = _circle()
	_spin(slow, func(_t: float) -> float: return gg.k_rev_min * 0.4)
	assert_eq(slow.rating(), 0.0)


# --- Alle Spiele --------------------------------------------------------------------------


func test_every_game_has_a_device_and_texts() -> void:
	var csv: String = FileAccess.get_file_as_string("res://data/i18n/strings.csv")
	var used: Dictionary[String, bool] = {}
	for g: DefsProgress.GymDef in defs.progress.gym:
		used[g.game] = true
		var game: GymGame = GymGame.create(g.game, gg, 3)
		assert_eq(game.kind(), g.game)
		if g.game != GymGameDef.GAME_TARGETS:
			assert_eq(GymTraining.target_of(gg, g, 5), game.target(), "%s: Nenner gleich" % g.id)
		assert_true(csv.contains("GYM_GAME_HINT_%s," % g.game.to_upper()), "Anleitung %s" % g.game)
	assert_eq(used.size(), GymGameDef.GAMES.size(), "jedes Spiel hat ein Gerät")
	assert_eq(defs.progress.gym_device("treadmill").game, GymGameDef.GAME_RHYTHM)
	assert_eq(defs.progress.gym_device("pullup").game, GymGameDef.GAME_HOLD)
	assert_eq(defs.progress.gym_device("punching_bag").game, GymGameDef.GAME_COMBO)
	assert_eq(defs.progress.gym_device("dumbbells").game, GymGameDef.GAME_CIRCLE)


func test_all_games_fit_the_command_and_round_length() -> void:
	for id: String in GymGameDef.GAMES:
		var game: GymGame = GymGame.create(id, gg, 1)
		assert_lte(game.target(), float(GymTraining.MAX_GRADES), "%s: Treffer-Liste passt" % id)
		assert_lte(game.duration, 20.0, "%s: Runde ähnlich lang wie die anderen" % id)
		assert_gte(game.duration, 12.0, id)


func test_validator_rejects_bad_new_constants() -> void:
	var path: String = "res://data/balance.json"
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	raw["gym_game"]["rhythm"]["window_s"] = 0.5
	assert_true(Defs.from_dict(raw).errors.size() > 0, "Fenster größer als der halbe Takt")
	raw = JSON.parse_string(FileAccess.get_file_as_string(path))
	raw["gym_game"]["circle"]["tick_s"] = 0.0
	assert_true(Defs.from_dict(raw).errors.size() > 0, "Abschnitt 0 s")
	raw = JSON.parse_string(FileAccess.get_file_as_string(path))
	raw["gym_game"]["combo"]["reps"] = 2.5
	assert_true(Defs.from_dict(raw).errors.size() > 0, "ganze Zahl")
	raw = JSON.parse_string(FileAccess.get_file_as_string(path))
	raw["gym_game"]["hold"]["zonee"] = 0.2
	assert_true(Defs.from_dict(raw).errors.size() > 0, "Tippfehler im Schlüssel")
