extends GutTest
## Sky (src/core): Tageszeit und Wetter im 10-Hz-Takt (M5.13 Punkt 4): Determinismus,
## Speichern/Laden mitten im Ereignis, Wetter-RNG im Spielstand, Daten aus balance.json.

var _defs: Defs = null


func before_all() -> void:
	_defs = Defs.load_file()


func _sky() -> DefsSky.SkyDef:
	return _defs.sky


func _run(seed_value: int, ticks: int) -> SkyState:
	var s: SkyState = SkyState.initial(_sky(), seed_value)
	SkyCycle.tick(_sky(), s, ticks)
	return s


func test_balance_data_valid() -> void:
	assert_eq(_defs.errors.size(), 0, str(_defs.errors))
	assert_eq(_sky().day_length_s, 1500.0)
	assert_eq(_sky().day_ticks(), 15000)
	assert_eq(_sky().transitions.size(), 3)


func test_deterministic_same_seed_same_state() -> void:
	var a: SkyState = _run(7, 20000)
	var b: SkyState = _run(7, 20000)
	assert_eq(JSON.stringify(a.to_dict()), JSON.stringify(b.to_dict()))
	var c: SkyState = _run(8, 20000)
	assert_ne(JSON.stringify(a.to_dict()), JSON.stringify(c.to_dict()), "anderer Seed")


func test_batch_equals_single_ticks() -> void:
	var a: SkyState = SkyState.initial(_sky(), 3)
	var b: SkyState = SkyState.initial(_sky(), 3)
	SkyCycle.tick(_sky(), a, 9000)
	for _i: int in 9000:
		SkyCycle.tick(_sky(), b, 1)
	assert_eq(JSON.stringify(a.to_dict()), JSON.stringify(b.to_dict()))


func test_day_wraps_and_counts() -> void:
	var s: SkyState = SkyState.initial(_sky(), 1)
	var start: int = s.time_tick
	SkyCycle.tick(_sky(), s, _sky().day_ticks())
	assert_eq(s.time_tick, start, "nach einem Tag wieder dieselbe Tageszeit")
	assert_eq(s.day, 1)


func test_save_load_mid_event_continues_identically() -> void:
	# Bis mitten in ein Gewitter laufen, speichern, laden, weiterlaufen: gleiches Ergebnis.
	var a: SkyState = SkyState.initial(_sky(), 11)
	SkyCycle.force_weather(_sky(), a, SkyState.STORM, 1.0)
	SkyCycle.tick(_sky(), a, 150)
	assert_eq(a.kind, SkyState.STORM)
	var text: String = JSON.stringify(a.to_dict())
	var parsed: Variant = JSON.parse_string(text)
	var b: SkyState = SkyState.from_dict(parsed as Dictionary)
	assert_eq(JSON.stringify(b.to_dict()), text, "Rundlauf verlustfrei")
	SkyCycle.tick(_sky(), a, 4000)
	SkyCycle.tick(_sky(), b, 4000)
	assert_eq(JSON.stringify(a.to_dict()), JSON.stringify(b.to_dict()))
	assert_gt(a.strike_seq, 0, "im Gewitter fällt mindestens ein Blitz")


func test_game_state_round_trip_keeps_sky_and_rng() -> void:
	var st: GameState = GameState.new_game(_defs)
	SkyCycle.tick(_defs.sky, st.sky, 3000)
	var d: Dictionary = JSON.parse_string(JSON.stringify(st.to_dict())) as Dictionary
	var back: GameState = GameState.from_dict(d)
	assert_eq(JSON.stringify(back.sky.to_dict()), JSON.stringify(st.sky.to_dict()))
	assert_eq(back.sky.rng.state, st.sky.rng.state, "Wetter-RNG-Zustand im Spielstand")
	assert_eq(back.sky.rng.seed, st.sky.rng.seed)


func test_missing_block_gives_defaults() -> void:
	var st: GameState = GameState.from_dict({})
	assert_eq(st.sky.kind, SkyState.CLEAR)
	assert_eq(st.sky.left_ticks, -1)
	var junk: SkyState = SkyState.from_dict(
		{"time_tick": "x", "kind": 99, "wet": -3.0, "strike": 5}
	)
	assert_eq(junk.kind, SkyState.STORM, "Art wird auf den Bereich begrenzt")
	assert_eq(junk.wet, 0.0)


func test_session_advance_ticks_sky() -> void:
	var sess: GameSession = GameSession.new(_defs, GameState.new_game(_defs))
	var t0: int = sess.state.sky.time_tick
	sess.advance(10.0)
	assert_eq(sess.state.sky.time_tick, t0 + 100, "100 Takte in 10 s")
	assert_ne(sess.state.sky.left_ticks, -1, "die erste Episode hat begonnen")


func test_weather_visits_all_kinds_with_tabled_probabilities() -> void:
	var seen: Dictionary = {}
	var s: SkyState = SkyState.initial(_sky(), 5)
	for _i: int in 400:
		SkyCycle.tick(_sky(), s, 600)
		seen[s.kind] = true
	assert_true(seen.has(SkyState.CLEAR) and seen.has(SkyState.RAIN) and seen.has(SkyState.STORM))


func test_transitions_never_repeat_kind() -> void:
	var s: SkyState = SkyState.initial(_sky(), 9)
	var prev: int = -1
	var changes: int = 0
	for _i: int in 60000:
		SkyCycle.tick(_sky(), s, 1)
		if s.kind != prev:
			if prev >= 0:
				assert_ne(s.kind, prev)
				changes += 1
			prev = s.kind
	assert_gt(changes, 3)


func test_rain_level_fades_in_and_out() -> void:
	var s: SkyState = SkyState.initial(_sky(), 2)
	SkyCycle.tick(_sky(), s, 1)
	SkyCycle.force_weather(_sky(), s, SkyState.RAIN, 0.8)
	assert_almost_eq(
		SkyCycle.rain_level(_sky(), s), 0.8, 0.01, "erzwungen: sofort in voller Stärke"
	)
	s.next_kind = SkyState.CLEAR
	s.left_ticks = 5
	assert_lt(SkyCycle.rain_level(_sky(), s), 0.1, "kurz vor dem Ende fast trocken")
	var lvl_prev: float = 2.0
	for _i: int in 5:
		SkyCycle.tick(_sky(), s, 1)
		var l: float = SkyCycle.rain_level(_sky(), s)
		assert_true(l <= lvl_prev + 1e-6, "monoton fallend am Ende")
		lvl_prev = l


func test_wetness_rises_in_rain_and_dries() -> void:
	var s: SkyState = SkyState.initial(_sky(), 2)
	SkyCycle.tick(_sky(), s, 1)
	SkyCycle.force_weather(_sky(), s, SkyState.RAIN, 1.0)
	s.wet = 0.0
	s.next_kind = SkyState.RAIN
	SkyCycle.tick(_sky(), s, 200)
	assert_gt(s.wet, 0.9)
	SkyCycle.force_weather(_sky(), s, SkyState.CLEAR)
	s.wet = 1.0
	SkyCycle.tick(_sky(), s, int(_sky().wet_dry_s * 10.0) + 20)
	assert_eq(s.wet, 0.0, "nach wet_dry_s ist es trocken")


func test_sun_arc_noon_matches_scene_sun_and_night_is_dark() -> void:
	var s: SkyState = SkyState.initial(_sky(), 1)
	SkyCycle.set_phase(_sky(), s, 0.5 * (_sky().sunrise + _sky().sunset))
	var noon: SkyLook = SkyCycle.look(_sky(), s)
	assert_almost_eq(rad_to_deg(noon.sun_elev), 45.0, 0.5, "Mittagshöhe aus den Daten")
	assert_almost_eq(noon.sun_dir.y, 0.7071, 0.01)
	assert_almost_eq(noon.sun_dir.x, 0.354, 0.01, "Mittagsrichtung wie die Szenen-Sonne")
	assert_almost_eq(noon.day, 1.0, 0.001)
	SkyCycle.set_phase(_sky(), s, 0.0)
	var night: SkyLook = SkyCycle.look(_sky(), s)
	assert_lt(night.sun_dir.y, 0.0, "Mitternacht: Sonne unter dem Horizont")
	assert_almost_eq(night.day, 0.0, 0.001)
	assert_gt(night.moon_dir.y, 0.3, "Mond steht hoch")


func test_dawn_and_dusk_have_twilight_and_monotone_day() -> void:
	var s: SkyState = SkyState.initial(_sky(), 1)
	var prev: float = -1.0
	var tw_max: float = 0.0
	for i: int in 200:
		SkyCycle.set_phase(_sky(), s, _sky().sunrise - 0.1 + float(i) * 0.001)
		var l: SkyLook = SkyCycle.look(_sky(), s)
		assert_true(l.day >= prev - 1e-6, "Morgens wird es nur heller")
		prev = l.day
		tw_max = maxf(tw_max, l.twilight)
	assert_gt(tw_max, 0.9, "Dämmerung erreicht ihren Höchstwert")


func test_solar_phase_roundtrip() -> void:
	for i: int in 20:
		var p: float = float(i) / 20.0
		var sp: float = SkyCycle.solar_phase(_sky(), p)
		assert_almost_eq(SkyCycle.phase_at_solar(_sky(), sp), p, 1e-6)


func test_mist_only_at_dawn_on_misty_days() -> void:
	var s: SkyState = SkyState.initial(_sky(), 1)
	s.mist_today = true
	assert_gt(SkyCycle.mist_level(_sky(), s, _sky().sunrise + 0.01), 0.9)
	assert_eq(SkyCycle.mist_level(_sky(), s, 0.6), 0.0, "mittags kein Nebel")
	assert_eq(SkyCycle.mist_level(_sky(), s, 0.05), 0.0, "tief in der Nacht kein Nebel")
	s.mist_today = false
	assert_eq(SkyCycle.mist_level(_sky(), s, _sky().sunrise + 0.01), 0.0)


func test_mist_chance_roughly_matches_data() -> void:
	var s: SkyState = SkyState.initial(_sky(), 123)
	var misty: int = 0
	var days: int = 400
	for _i: int in days:
		SkyCycle.tick(_sky(), s, _sky().day_ticks())
		if s.mist_today:
			misty += 1
	var share: float = float(misty) / float(days)
	assert_almost_eq(share, _sky().mist_chance, 0.1)


func test_lightning_schedule_and_thunder_delay() -> void:
	var s: SkyState = SkyState.initial(_sky(), 17)
	SkyCycle.tick(_sky(), s, 1)
	SkyCycle.force_weather(_sky(), s, SkyState.STORM, 1.0)
	var last: int = s.strike_seq
	var gaps: PackedInt32Array = []
	var since: int = 0
	for _i: int in 1500:
		SkyCycle.tick(_sky(), s, 1)
		since += 1
		if s.strike_seq != last:
			last = s.strike_seq
			gaps.append(since)
			since = 0
			assert_eq(s.strike_age, 0)
			assert_true(s.strike_dist >= 150 and s.strike_dist <= 2200)
	assert_gt(gaps.size(), 3)
	var look: SkyLook = SkyCycle.look(_sky(), s)
	assert_almost_eq(look.thunder_delay_s, look.strike_dist / 340.0, 1e-6)
	assert_true(SkyCycle.is_stormy(_sky(), s))


func test_no_lightning_without_storm() -> void:
	var s: SkyState = SkyState.initial(_sky(), 4)
	SkyCycle.tick(_sky(), s, 1)
	SkyCycle.force_weather(_sky(), s, SkyState.RAIN, 1.0)
	s.next_kind = SkyState.RAIN
	s.left_ticks = 3000
	SkyCycle.tick(_sky(), s, 2000)
	assert_eq(s.strike_seq, 0)
	assert_false(SkyCycle.is_stormy(_sky(), s))


func test_always_day_keeps_weather_but_noon_sun() -> void:
	var s: SkyState = SkyState.initial(_sky(), 1)
	SkyCycle.set_phase(_sky(), s, 0.0)
	SkyCycle.force_weather(_sky(), s, SkyState.RAIN, 0.7)
	var l: SkyLook = SkyCycle.look(_sky(), s, true)
	assert_almost_eq(l.day, 1.0, 0.001)
	assert_gt(l.rain, 0.6)


func test_defs_validation_rejects_bad_sky() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	(d["sky"] as Dictionary)["day_length_s"] = 5
	(d["sky"] as Dictionary)["transitions"] = {"clear": {"rain": 0.0}}
	var bad: Defs = Defs.from_dict(d)
	assert_true(bad.errors.size() >= 2, str(bad.errors))
	var found: bool = false
	for e: String in bad.errors:
		if e.begins_with("sky.day_length_s"):
			found = true
	assert_true(found)
