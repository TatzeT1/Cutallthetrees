extends GutTest
## Dynamische Musik (M6 Teil 5): Stimmung aus den Signalen der Welt ([MusicMood], [MusicPlan]) –
## ruhig zu Fuß, treibend beim Bauen und Fahren, Fahrstuhlmusik im Shop, eigene Stimmung im
## Finale und im Abspann; Entprellung und weiche Wechsel.


func _snap() -> AudioMix.Snapshot:
	var s: AudioMix.Snapshot = AudioMix.Snapshot.new()
	s.running = true
	return s


func test_drive_flags() -> void:
	assert_false(MusicMood.wants_drive(0))
	assert_false(MusicMood.wants_drive(MusicMood.FLAG_SHOP | MusicMood.FLAG_CREDITS))
	assert_true(MusicMood.wants_drive(MusicMood.FLAG_BUILD))
	assert_true(MusicMood.wants_drive(MusicMood.FLAG_VEHICLE))
	assert_true(MusicMood.wants_drive(MusicMood.FLAG_BUILD | MusicMood.FLAG_SHOP))


func test_context_moods() -> void:
	var s: AudioMix.Snapshot = _snap()
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.PLAY, "zu Fuß ruhig")
	s.driving = true
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.DRIVE, "Bauen und Fahren treibend")
	s.inspector_visible = true
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.INSPECTOR, "Prüfer vor Fahren")
	s.inspector_visible = false
	s.finale_active = true
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.FINALE, "Finale vor Fahren")
	s.shop_open = true
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.SHOP, "Shop vor Finale")
	s.dialog_open = true
	assert_eq(MusicPlan.context_for(s), MusicPlan.Context.DIALOG, "Dialog vor Shop")
	var e: AudioMix.Snapshot = _snap()
	e.finished = true
	assert_eq(MusicPlan.context_for(e), MusicPlan.Context.ENDED, "Endsequenz still")
	e.credits = true
	assert_eq(MusicPlan.context_for(e), MusicPlan.Context.CREDITS, "Abspann mit eigener Musik")
	e.driving = true
	assert_eq(MusicPlan.context_for(e), MusicPlan.Context.CREDITS, "Abspann vor allem")


func test_pools_and_levels() -> void:
	for ctx: MusicPlan.Context in [
		MusicPlan.Context.DRIVE, MusicPlan.Context.SHOP, MusicPlan.Context.CREDITS
	]:
		var pool: PackedStringArray = MusicPlan.pool(ctx, MusicPlan.Phase.EARLY)
		assert_false(pool.is_empty(), "Auswahl für %d" % ctx)
		for id: String in pool:
			assert_true(MusicPlan.TRACKS.has(id), "%s bekannt" % id)
			assert_true(ResourceLoader.exists(MusicPlan.TRACKS[id]), "Datei für %s" % id)
		assert_gt(MusicPlan.level(ctx, 0.0), 0.0, "hörbar")
		assert_eq(MusicPlan.gap_s(ctx, 0.5), 0.0, "ohne Pause")
	assert_eq(MusicPlan.pool(MusicPlan.Context.DRIVE, MusicPlan.Phase.LATE), MusicPlan.POOL_DRIVE)
	assert_true(MusicPlan.POOL_SHOP.has("local_forecast"), "Dialog ↔ Shop tauscht das Stück nicht")
	assert_true(MusicPlan.POOL_SHOP.has("elevator"), "Fahrstuhlmusik")
	assert_eq(MusicPlan.POOL_FINALE, PackedStringArray(["finale"]), "eigenes Finale-Stück")
	assert_lt(
		MusicPlan.level(MusicPlan.Context.DRIVE, 0.0),
		MusicPlan.level(MusicPlan.Context.PLAY, 0.0),
		"treibend etwas leiser"
	)
	assert_lt(
		MusicPlan.level(MusicPlan.Context.DRIVE, 1.0),
		MusicPlan.level(MusicPlan.Context.DRIVE, 0.0),
		"dünner gegen Ende auch beim Fahren"
	)


func test_transitions_switch_tracks() -> void:
	var early: MusicPlan.Phase = MusicPlan.Phase.EARLY
	var drive: MusicPlan.Context = MusicPlan.Context.DRIVE
	assert_true(MusicPlan.must_switch(drive, early, "carefree"), "ruhig → treibend")
	assert_false(MusicPlan.must_switch(drive, early, "drive_a"), "treibend bleibt")
	assert_true(MusicPlan.must_switch(MusicPlan.Context.PLAY, early, "drive_a"), "treibend → ruhig")
	var shop: MusicPlan.Context = MusicPlan.Context.SHOP
	assert_true(MusicPlan.must_switch(shop, early, "drive_b"), "Fahren → Shop")
	assert_false(MusicPlan.must_switch(shop, early, "local_forecast"), "Dialog → Shop gleich")
	assert_true(MusicPlan.must_switch(MusicPlan.Context.PLAY, early, "local_forecast"), "Shop zu")
	assert_true(MusicPlan.must_switch(MusicPlan.Context.FINALE, early, "drive_a"), "Finale")
	assert_true(MusicPlan.must_switch(MusicPlan.Context.CREDITS, early, "finale"), "Abspann")
	assert_false(MusicPlan.must_switch(MusicPlan.Context.CREDITS, early, "credits"))
	assert_true(MusicPlan.must_switch(MusicPlan.Context.ENDED, early, "drive_a"), "Stille")


func test_filter_debounces() -> void:
	var f: MusicMood.Filter = MusicMood.Filter.new()
	assert_false(f.update(false, 1.0))
	assert_false(f.update(true, 1.0), "zu kurz")
	assert_false(f.update(false, 0.1), "Anlauf verfällt")
	assert_false(f.update(true, 1.5), "Zähler neu gestartet")
	assert_true(f.update(true, 0.6), "nach 2 s an")
	assert_true(f.update(false, 3.0), "Nachlauf")
	assert_true(f.update(true, 0.1), "wieder gewünscht, bleibt an")
	assert_true(f.update(false, 5.0), "Nachlauf neu gestartet")
	assert_false(f.update(false, 1.5), "nach 6 s aus")
	f.update(true, 5.0)
	f.reset()
	assert_false(f.state)
