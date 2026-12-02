extends GutTest
## Musik-Playlist (M5 Schritt 4, [MusicPlan]): Lage nach Vorrang, Auswahl je Phase, dünner
## werdende Musik gegen Ende, Stille in der Endsequenz.


func _snap() -> AudioMix.Snapshot:
	var s: AudioMix.Snapshot = AudioMix.Snapshot.new()
	s.running = true
	return s


func test_tracks_exist() -> void:
	assert_eq(MusicPlan.TRACKS.size(), 14, "sechs von Kevin MacLeod, vier von OGA, vier eigene")
	for id: String in MusicPlan.TRACKS:
		assert_true(ResourceLoader.exists(MusicPlan.TRACKS[id]), "Datei für %s" % id)
	for p: PackedStringArray in [
		MusicPlan.POOL_EARLY,
		MusicPlan.POOL_MACHINES,
		MusicPlan.POOL_LATE,
		MusicPlan.POOL_FINALE,
		MusicPlan.POOL_DIALOG,
		MusicPlan.POOL_INSPECTOR,
	]:
		assert_false(p.is_empty())
		for id: String in p:
			assert_true(MusicPlan.TRACKS.has(id), "%s bekannt" % id)


func test_context_priority() -> void:
	var s: AudioMix.Snapshot = AudioMix.Snapshot.new()
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.SILENT, "ohne Partie")
	s = _snap()
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.PLAY)
	s.inspector_visible = true
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.INSPECTOR)
	s.finale_active = true
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.FINALE, "Finale vor Prüfer")
	s.dialog_open = true
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.DIALOG, "Dialog vor Finale")
	s.finished = true
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.ENDED, "Ende vor allem")


func test_phase_and_pools() -> void:
	assert_eq(MusicPlan.phase_for_tier(0), MusicPlan.Phase.EARLY)
	assert_eq(MusicPlan.phase_for_tier(2), MusicPlan.Phase.EARLY)
	assert_eq(MusicPlan.phase_for_tier(3), MusicPlan.Phase.MACHINES)
	assert_eq(MusicPlan.phase_for_tier(7), MusicPlan.Phase.LATE)
	assert_eq(MusicPlan.phase_for_tier(10), MusicPlan.Phase.LATE)
	var play: MusicPlan.Context = MusicPlan.Context.PLAY
	assert_true(MusicPlan.pool(play, MusicPlan.Phase.EARLY).has("carefree"), "heiter zu Fuß")
	assert_true(MusicPlan.pool(play, MusicPlan.Phase.MACHINES).has("monkeys"), "Maschinen")
	assert_true(MusicPlan.pool(play, MusicPlan.Phase.LATE).has("wallpaper"), "spät")
	assert_eq(
		MusicPlan.pool(MusicPlan.Context.DIALOG, MusicPlan.Phase.EARLY),
		PackedStringArray(["local_forecast"]),
		"Fahrstuhlmusik im Dialog"
	)
	assert_eq(
		MusicPlan.pool(MusicPlan.Context.INSPECTOR, MusicPlan.Phase.LATE),
		PackedStringArray(["sneaky_snitch"])
	)
	assert_true(MusicPlan.pool(MusicPlan.Context.ENDED, MusicPlan.Phase.LATE).is_empty())
	assert_true(MusicPlan.pool(MusicPlan.Context.SILENT, MusicPlan.Phase.EARLY).is_empty())


func test_music_thins_towards_the_end() -> void:
	var play: MusicPlan.Context = MusicPlan.Context.PLAY
	assert_lt(MusicPlan.POOL_LATE.size(), MusicPlan.POOL_EARLY.size(), "kleinere Auswahl am Ende")
	assert_lt(
		MusicPlan.POOL_FINALE.size(), MusicPlan.POOL_LATE.size(), "im Finale nur noch ein Stück"
	)
	assert_eq(MusicPlan.level(play, 0.0), 1.0)
	assert_almost_eq(MusicPlan.level(play, 1.0), MusicPlan.LEVEL_END, 1e-6)
	assert_almost_eq(MusicPlan.gap_s(play, 0.0), MusicPlan.GAP_START_S, 1e-6)
	assert_almost_eq(MusicPlan.gap_s(play, 1.0), MusicPlan.GAP_END_S, 1e-6)
	var last_level: float = 2.0
	var last_gap: float = -1.0
	for i: int in 21:
		var p: float = i / 20.0
		assert_lte(MusicPlan.level(play, p), last_level, "Pegel fällt")
		assert_gte(MusicPlan.gap_s(play, p), last_gap, "Pausen wachsen")
		last_level = MusicPlan.level(play, p)
		last_gap = MusicPlan.gap_s(play, p)
	assert_lt(MusicPlan.level(MusicPlan.Context.FINALE, 0.99), MusicPlan.level(play, 0.99))
	assert_eq(MusicPlan.level(MusicPlan.Context.ENDED, 1.0), 0.0, "Endsequenz still")
	assert_eq(MusicPlan.gap_s(MusicPlan.Context.DIALOG, 0.5), 0.0, "Dialog wiederholt")


func test_pick_next_avoids_repeat() -> void:
	var pool: PackedStringArray = ["a", "b", "c"]
	for i: int in 10:
		var roll: float = i / 10.0
		assert_ne(MusicPlan.pick_next(pool, "b", roll), "b", "keine direkte Wiederholung")
	assert_eq(MusicPlan.pick_next(pool, "", 0.0), "a")
	assert_eq(MusicPlan.pick_next(pool, "", 1.0), "c", "roll 1 bleibt im Bereich")
	assert_eq(MusicPlan.pick_next(PackedStringArray(["x"]), "x", 0.5), "x", "einziges Stück")
	assert_eq(MusicPlan.pick_next(PackedStringArray(), "x", 0.5), "")


func test_must_switch() -> void:
	var play: MusicPlan.Context = MusicPlan.Context.PLAY
	var early: MusicPlan.Phase = MusicPlan.Phase.EARLY
	assert_false(MusicPlan.must_switch(play, early, ""), "nichts läuft")
	assert_false(MusicPlan.must_switch(play, early, "carefree"), "passt")
	assert_false(
		MusicPlan.must_switch(play, MusicPlan.Phase.LATE, "carefree"),
		"Stück der vorigen Phase läuft zu Ende"
	)
	assert_true(MusicPlan.must_switch(play, early, "local_forecast"), "Dialogmusik endet")
	assert_true(MusicPlan.must_switch(play, early, "sneaky_snitch"), "Prüfermusik endet")
	assert_true(MusicPlan.must_switch(MusicPlan.Context.DIALOG, early, "carefree"), "Dialog")
	assert_false(MusicPlan.must_switch(MusicPlan.Context.DIALOG, early, "local_forecast"))
	assert_true(MusicPlan.must_switch(MusicPlan.Context.ENDED, early, "carefree"), "Ende")


## M5.6b: Im Hauptmenü (keine Partie) läuft Menümusik statt Stille; mit einer Partie zählt das
## Menü-Flag nicht.
func test_title_menu_music() -> void:
	var s: AudioMix.Snapshot = AudioMix.Snapshot.new()
	s.title_menu = true
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.MENU)
	var pool: PackedStringArray = MusicPlan.pool(MusicPlan.Context.MENU, MusicPlan.Phase.EARLY)
	assert_eq(pool, MusicPlan.POOL_MENU)
	for id: String in pool:
		assert_true(MusicPlan.TRACKS.has(id), "%s bekannt" % id)
	assert_gt(MusicPlan.level(MusicPlan.Context.MENU, 0.0), 0.0, "hörbar")
	assert_eq(MusicPlan.gap_s(MusicPlan.Context.MENU, 0.0), 0.0, "ohne Pause")
	assert_true(MusicPlan.must_switch(MusicPlan.Context.MENU, MusicPlan.Phase.EARLY, "wallpaper"))
	s.running = true
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.PLAY, "in der Partie normal")
