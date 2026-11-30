extends GutTest
## Mischlogik (M5 Schritt 4): Regler → dB, Prüfung der gespeicherten Regler, Ambiente nach
## Waldanteil und Höhe, Finale-Brummen, Überblend-Hilfen ([AudioMix]).


func _snap(progress: float, eye: float = 1.7) -> AudioMix.Snapshot:
	var s: AudioMix.Snapshot = AudioMix.Snapshot.new()
	s.running = true
	s.progress = progress
	s.eye_height = eye
	return s


func test_gain_and_slider_to_db() -> void:
	assert_eq(AudioMix.gain_to_db(0.0), AudioMix.SILENCE_DB, "0 = Stille")
	assert_almost_eq(AudioMix.gain_to_db(1.0), 0.0, 1e-5)
	assert_almost_eq(AudioMix.gain_to_db(0.5), -6.0206, 1e-3)
	assert_eq(AudioMix.slider_to_db(0.0), AudioMix.SILENCE_DB)
	assert_almost_eq(AudioMix.slider_to_db(1.0), 0.0, 1e-5)
	assert_almost_eq(AudioMix.slider_to_db(0.5), -12.04, 0.01, "quadratische Kurve")
	assert_almost_eq(AudioMix.slider_to_db(2.0), 0.0, 1e-5, "begrenzt")
	var last: float = AudioMix.SILENCE_DB - 1.0
	for i: int in 21:
		var db: float = AudioMix.slider_to_db(i / 20.0)
		assert_gt(db, last, "monoton bei %d" % i)
		last = db


func test_bus_names() -> void:
	assert_eq(AudioMix.bus_name(AudioMix.VOL_MASTER), "Master")
	assert_eq(AudioMix.bus_name(AudioMix.VOL_MUSIC), "Music")
	assert_eq(AudioMix.bus_name(AudioMix.VOL_SFX), "SFX")
	assert_eq(AudioMix.bus_name(AudioMix.VOL_AMBIENCE), "Ambience")
	assert_eq(AudioMix.VOLUME_IDS.size(), 4, "vier Regler")


func test_volumes_defaults_and_set() -> void:
	var v: AudioMix.Volumes = AudioMix.Volumes.new()
	for id: String in AudioMix.VOLUME_IDS:
		assert_eq(v.get_value(id), AudioMix.DEFAULTS[id], "Standard %s" % id)
	assert_lt(v.get_value(AudioMix.VOL_MUSIC), v.get_value(AudioMix.VOL_SFX), "Musik leiser")
	assert_true(v.set_value(AudioMix.VOL_MUSIC, 0.3))
	assert_false(v.set_value(AudioMix.VOL_MUSIC, 0.3), "unverändert")
	assert_true(v.set_value(AudioMix.VOL_SFX, 7.0))
	assert_eq(v.get_value(AudioMix.VOL_SFX), 1.0, "auf 1 begrenzt")
	assert_false(v.set_value("bass", 0.5), "unbekannter Regler")
	assert_false(v.set_value(AudioMix.VOL_SFX, NAN), "NaN abgewiesen")


func test_volumes_from_dict_validates() -> void:
	var v: AudioMix.Volumes = (
		AudioMix
		. Volumes
		. from_dict(
			{
				"master": 0.25,
				"music": "laut",
				"sfx": -3,
				"ambience": NAN,
				"bass": 1.0,
			}
		)
	)
	assert_almost_eq(v.get_value(AudioMix.VOL_MASTER), 0.25, 1e-6)
	assert_eq(v.get_value(AudioMix.VOL_MUSIC), AudioMix.DEFAULTS["music"], "falscher Typ")
	assert_eq(v.get_value(AudioMix.VOL_SFX), 0.0, "negativ begrenzt (int)")
	assert_eq(v.get_value(AudioMix.VOL_AMBIENCE), AudioMix.DEFAULTS["ambience"], "NaN")
	assert_false(v.values.has("bass"), "unbekannte Schlüssel ignoriert")
	var round_trip: AudioMix.Volumes = AudioMix.Volumes.from_dict(v.to_dict())
	assert_eq(round_trip.values, v.values, "Rundlauf")


func test_forest_share_falls_with_progress() -> void:
	assert_eq(AudioMix.forest_share_from_progress(0.0), 1.0, "Start: voller Wald")
	assert_eq(AudioMix.forest_share_from_progress(AudioMix.FOREST_FADE_START), 1.0)
	assert_eq(AudioMix.forest_share_from_progress(1.0), 0.0, "Ende: still")
	var last: float = 2.0
	for i: int in 41:
		var s: float = AudioMix.forest_share_from_progress(i / 40.0)
		assert_lte(s, last, "monoton fallend")
		last = s
	assert_between(AudioMix.forest_share_from_progress(0.575), 0.4, 0.6, "Mitte etwa halb")


func test_ambience_levels_birds_leave_first() -> void:
	for share: float in [1.0, 0.8, 0.5, 0.2, 0.0]:
		var l: Vector2 = AudioMix.ambience_levels(share, 1.7)
		assert_almost_eq(l.x, share, 1e-6, "Grund = Waldanteil am Boden")
		assert_lte(l.y, l.x + 1e-6, "Vögel nie lauter als der Grund")
	var half: Vector2 = AudioMix.ambience_levels(0.5, 1.7)
	assert_lt(half.y, half.x * 0.8, "Vögel gehen zuerst")


func test_height_factor() -> void:
	assert_eq(AudioMix.height_factor(1.7), 1.0)
	assert_eq(AudioMix.height_factor(AudioMix.GROUND_HEIGHT), 1.0)
	assert_almost_eq(AudioMix.height_factor(AudioMix.SPACE_HEIGHT), AudioMix.HEIGHT_FLOOR, 1e-6)
	assert_almost_eq(AudioMix.height_factor(1e9), AudioMix.HEIGHT_FLOOR, 1e-6, "begrenzt")
	assert_lt(AudioMix.height_factor(3000.0), AudioMix.height_factor(300.0), "höher = leiser")
	assert_gt(AudioMix.height_factor(3000.0), AudioMix.HEIGHT_FLOOR)


func test_ambience_for_snapshot() -> void:
	var start: Vector2 = AudioMix.ambience_for(_snap(0.0))
	assert_eq(start, Vector2(1.0, 1.0), "voller Regenwald zu Beginn")
	var late: Vector2 = AudioMix.ambience_for(_snap(0.9))
	assert_lt(late.x, 0.1, "kurz vor dem Ende fast still")
	var high: Vector2 = AudioMix.ambience_for(_snap(0.0, 400000.0))
	assert_almost_eq(high.x, AudioMix.HEIGHT_FLOOR, 1e-6, "aus dem Orbit gedämpft")
	var ended: AudioMix.Snapshot = _snap(0.3)
	ended.finished = true
	assert_eq(AudioMix.ambience_for(ended), Vector2.ZERO, "Endsequenz still")
	var idle: AudioMix.Snapshot = _snap(0.0)
	idle.running = false
	assert_eq(AudioMix.ambience_for(idle), Vector2.ZERO, "ohne Partie still")


func test_finale_hum() -> void:
	var s: AudioMix.Snapshot = _snap(0.99)
	assert_eq(AudioMix.finale_hum_level(s), 0.0, "ohne Finale kein Brummen")
	s.finale_active = true
	s.finale_heat = 0.0
	var cool: float = AudioMix.finale_hum_level(s)
	s.finale_heat = 1.0
	assert_gt(AudioMix.finale_hum_level(s), cool, "heißer = lauter")
	assert_lt(AudioMix.finale_hum_pitch(0.0), AudioMix.finale_hum_pitch(1.0), "heißer = höher")
	s.finished = true
	assert_eq(AudioMix.finale_hum_level(s), 0.0, "Endsequenz still")


func test_approach_and_pitch() -> void:
	assert_almost_eq(AudioMix.approach(0.0, 1.0, 0.5, 0.5), 0.25, 1e-6)
	assert_eq(AudioMix.approach(0.9, 1.0, 0.5, 0.5), 1.0, "rastet am Ziel ein")
	assert_almost_eq(AudioMix.approach(1.0, 0.0, 2.0, 0.1), 0.8, 1e-6, "abwärts")
	assert_eq(AudioMix.approach(0.3, 0.7, 1.0, -1.0), 0.3, "negative Zeit ändert nichts")
	assert_almost_eq(AudioMix.jittered_pitch(1.0, 0.1, 0.0), 0.9, 1e-6)
	assert_almost_eq(AudioMix.jittered_pitch(1.0, 0.1, 1.0), 1.1, 1e-6)
	assert_almost_eq(AudioMix.jittered_pitch(1.0, 0.1, 0.5), 1.0, 1e-6)


## M5.5 Teil 3: Motorton – im Leerlauf leise und tief, unter Volllast laut und hoch.
func test_engine_level_and_pitch_follow_throttle() -> void:
	assert_lt(AudioMix.engine_level(0.0), AudioMix.engine_level(1.0))
	assert_gt(AudioMix.engine_level(0.0), 0.0, "Leerlauf hörbar")
	assert_eq(AudioMix.engine_level(5.0), AudioMix.engine_level(1.0), "begrenzt")
	assert_lt(AudioMix.engine_pitch(0.0), AudioMix.engine_pitch(1.0))
	assert_between(AudioMix.engine_pitch(0.5), 0.8, 1.25)


## M5.5 Teil 4 (Konzept 5.6): Ambiente nach dem Waldanteil im 150-m-Umkreis.
func test_ambience_from_local_forest_share() -> void:
	var pts: PackedVector2Array = AudioMix.forest_sample_offsets()
	assert_eq(pts.size(), 25, "Mitte + 3 Ringe à 8")
	for p: Vector2 in pts:
		assert_lte(p.length(), AudioMix.FOREST_RADIUS + 1e-6)
	assert_eq(AudioMix.forest_share_of([]), 0.0)
	assert_almost_eq(AudioMix.forest_share_of([true, false, true, true]), 0.75, 1e-9)
	var snap: AudioMix.Snapshot = AudioMix.Snapshot.new()
	snap.running = true
	snap.progress = 0.0
	snap.local_forest = 0.0
	assert_eq(AudioMix.ambience_for(snap), Vector2.ZERO, "Ödnis um den Spieler: still")
	snap.local_forest = 1.0
	assert_almost_eq(AudioMix.ambience_for(snap).x, 1.0, 1e-6, "mitten im Wald: voll")
	snap.local_forest = -1.0
	snap.progress = 1.0
	assert_almost_eq(AudioMix.ambience_for(snap).x, 0.0, 1e-6, "unbekannt: Fortschritt zählt")


## M5.6b: Das Hauptmenü zeigt den unberührten Regenwald im Titelbild: volles Ambiente ohne Partie.
func test_ambience_in_title_menu() -> void:
	var menu: AudioMix.Snapshot = AudioMix.Snapshot.new()
	menu.title_menu = true
	assert_eq(AudioMix.ambience_for(menu), Vector2(1.0, 1.0))
