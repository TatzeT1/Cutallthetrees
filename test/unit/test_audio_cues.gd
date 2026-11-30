extends GutTest
## Geräusch-Tabelle (M5 Schritt 4, [AudioCues]): Dateien vorhanden und ladbar, Ausschnitte
## liegen in der Datei, Werkzeug-Zuordnung, Auflösung mit Zufallswerten.


func test_all_files_load_as_audio() -> void:
	var paths: PackedStringArray = AudioCues.all_paths()
	assert_gt(paths.size(), 20, "Cues, Ambiente, Brummen und Musik")
	for p: String in paths:
		var s: AudioStream = load(p) as AudioStream
		assert_not_null(s, "ladbar: %s" % p)
		if s != null:
			assert_gt(s.get_length(), 0.0, "Länge > 0: %s" % p)


func test_generated_ui_sounds_exist() -> void:
	for n: String in ["ui_click", "ui_tap", "cash", "success", "gong"]:
		assert_true(
			ResourceLoader.exists(AudioCues.GEN + n + ".wav"), "%s (tools/gen_audio.py)" % n
		)


func test_clips_lie_inside_their_files() -> void:
	for id: String in AudioCues.CUES:
		var cue: Dictionary = AudioCues.CUES[id]
		assert_true(cue.has("bus"), "%s: Bus" % id)
		assert_gt(AudioCues.min_interval(id), 0.0, "%s: Mindestabstand" % id)
		for v: Dictionary in cue["variants"] as Array:
			var s: AudioStream = load(v["path"] as String) as AudioStream
			if s == null:
				continue
			var from: float = v.get("from", 0.0) as float
			var spread: float = v.get("from_range", 0.0) as float
			var length: float = v.get("length", 0.0) as float
			assert_lte(
				from + spread + length, s.get_length() + 0.01, "%s: Ausschnitt in der Datei" % id
			)


func test_resolve() -> void:
	assert_null(AudioCues.resolve("gibt_es_nicht", 0.0, 0.0, 0.0))
	var lo: AudioCues.Shot = AudioCues.resolve(AudioCues.SAW_HIT, 0.0, 0.0, 0.0)
	var hi: AudioCues.Shot = AudioCues.resolve(AudioCues.SAW_HIT, 1.0, 1.0, 1.0)
	assert_almost_eq(lo.from_s, 0.5, 1e-6)
	assert_almost_eq(hi.from_s, 10.5, 1e-6, "zufälliger Startpunkt in der Motorsäge")
	assert_almost_eq(lo.length_s, 0.5, 1e-6)
	assert_lt(lo.pitch, 1.0)
	assert_gt(hi.pitch, 1.0)
	var fall_a: AudioCues.Shot = AudioCues.resolve(AudioCues.TREE_FALL, 0.0, 0.5, 0.5)
	var fall_b: AudioCues.Shot = AudioCues.resolve(AudioCues.TREE_FALL, 0.99, 0.5, 0.5)
	assert_ne(fall_a.path, fall_b.path, "zwei Baumfall-Varianten")
	assert_true(fall_a.positional, "Baumfall im Raum")
	assert_gt(fall_b.volume_db, 6.0, "leise Aufnahme angehoben")
	var axe: AudioCues.Shot = AudioCues.resolve(AudioCues.AXE_HIT, 0.5, 0.5, 0.5)
	assert_false(axe.positional, "eigenes Werkzeug ohne Raumklang")
	assert_eq(axe.bus, AudioMix.BUS_SFX)


func test_tool_cues() -> void:
	assert_eq(AudioCues.tool_cue(ToolSwing.Kind.AXE), AudioCues.AXE_HIT)
	assert_eq(AudioCues.tool_cue(ToolSwing.Kind.SAW), AudioCues.SAW_HIT)
	assert_eq(AudioCues.tool_cue(ToolSwing.Kind.HARVESTER), AudioCues.HARVESTER_HIT)
	assert_eq(AudioCues.tool_cue(ToolSwing.Kind.TABLET), AudioCues.TABLET_TAP)
	var saw: AudioCues.Shot = AudioCues.resolve(AudioCues.SAW_HIT, 0.0, 0.0, 0.5)
	assert_true(saw.path.contains("chainsaw"), "Motorsäge klingt nach Motorsäge")


func test_every_requested_event_has_a_cue() -> void:
	# Plan M5 Schritt 4 / Auftrag: Fällen, Baumfall, Kettensäge, Kaufen, Erfolg,
	# Quartalsbericht, Widerstand, Finale, UI.
	for id: String in [
		AudioCues.AXE_HIT,
		AudioCues.TREE_FALL,
		AudioCues.SAW_HIT,
		AudioCues.BUY,
		AudioCues.SUCCESS,
		AudioCues.REPORT,
		AudioCues.RESISTANCE,
		AudioCues.FINALE_START,
		AudioCues.FINALE_SHUTDOWN,
		AudioCues.UI_CLICK,
	]:
		assert_true(AudioCues.has_cue(id), id)


## M5.5 Teil 3: jedes Fahrzeug hat einen Antrieb mit vorhandener Aufnahme.
func test_every_vehicle_has_an_engine_loop() -> void:
	var defs: Defs = Defs.load_file()
	for v: DefsVehicles.VehicleDef in defs.vehicles:
		var kind: String = AudioCues.engine_for(v.id)
		assert_true(AudioCues.ENGINES.has(kind), "%s: Antrieb %s" % [v.id, kind])
		var path: String = AudioCues.engine_layer(kind, "idle")["path"]
		assert_true(ResourceLoader.exists(path), path)
		assert_true(AudioCues.all_paths().has(path), "im Export geprüft")
	for path: String in AudioCues.engine_paths():
		assert_true(AudioCues.all_paths().has(path), path + " im Export geprüft")
	assert_eq(AudioCues.engine_for("helicopter"), "heli")
	assert_eq(AudioCues.engine_for(""), "", "zu Fuß kein Motor")
