extends GutTest
## AudioManager-Autoload (M5 Schritt 4): Busse, Regler und ihre Speicherung, Anmeldung der
## Spielszene, Geräusche mit Mindestabstand, Musik- und Ambiente-Ziele je Lage, Stille in der
## Endsequenz. Die Mischung wird mit eigenen Momentaufnahmen gesteuert ([method
## update_mix]); die Wiedergabe läuft headless über den Dummy-Treiber.

const TEST_SETTINGS: String = "user://test_audio_settings.cfg"

var _old_path: String = ""
var _old_volumes: Dictionary = {}
var _old_auto: bool = true


func before_each() -> void:
	_old_path = AudioManager.settings_path
	_old_volumes = AudioManager.volumes.to_dict()
	_old_auto = AudioManager.auto_mix
	AudioManager.settings_path = TEST_SETTINGS
	AudioManager.auto_mix = false
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))
	AudioManager.attach(self)


func after_each() -> void:
	AudioManager.detach(self)
	AudioManager.settings_path = _old_path
	AudioManager.auto_mix = _old_auto
	for id: String in AudioMix.VOLUME_IDS:
		AudioManager.set_volume(id, _old_volumes[id] as float)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SETTINGS))


func _snap(progress: float = 0.0, tier: int = 0) -> AudioMix.Snapshot:
	var s: AudioMix.Snapshot = AudioMix.Snapshot.new()
	s.running = true
	s.progress = progress
	s.tier = tier
	return s


func test_buses_exist_and_send_to_master() -> void:
	for id: String in [AudioMix.VOL_MUSIC, AudioMix.VOL_SFX, AudioMix.VOL_AMBIENCE]:
		var idx: int = AudioServer.get_bus_index(AudioMix.bus_name(id))
		assert_gt(idx, 0, "Bus %s vorhanden" % AudioMix.bus_name(id))
		assert_eq(AudioServer.get_bus_send(idx), &"Master", "%s sendet an Master" % id)
	var before: int = AudioServer.bus_count
	AudioManager.ensure_buses()
	assert_eq(AudioServer.bus_count, before, "kein Bus doppelt")


func test_volume_applies_to_bus() -> void:
	AudioManager.set_volume(AudioMix.VOL_MUSIC, 0.5)
	assert_almost_eq(AudioManager.bus_db(AudioMix.VOL_MUSIC), AudioMix.slider_to_db(0.5), 0.01)
	var idx: int = AudioServer.get_bus_index(AudioMix.BUS_MUSIC)
	assert_false(AudioServer.is_bus_mute(idx))
	AudioManager.set_volume(AudioMix.VOL_MUSIC, 0.0)
	assert_true(AudioServer.is_bus_mute(idx), "Regler auf 0 schaltet stumm")
	AudioManager.set_volume(AudioMix.VOL_MASTER, 1.0)
	assert_almost_eq(AudioManager.bus_db(AudioMix.VOL_MASTER), 0.0, 0.01)


func test_settings_round_trip_keeps_other_sections() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("telemetry", "enabled", false)
	cfg.save(TEST_SETTINGS)
	AudioManager.set_volume(AudioMix.VOL_SFX, 0.33)
	AudioManager.set_volume(AudioMix.VOL_AMBIENCE, 0.0)
	assert_eq(AudioManager.save_settings(), OK)
	AudioManager.set_volume(AudioMix.VOL_SFX, 0.9)
	AudioManager.load_settings()
	assert_almost_eq(AudioManager.volume(AudioMix.VOL_SFX), 0.33, 1e-5, "geladen")
	assert_eq(AudioManager.volume(AudioMix.VOL_AMBIENCE), 0.0)
	var back: ConfigFile = ConfigFile.new()
	assert_eq(back.load(TEST_SETTINGS), OK)
	assert_false(back.get_value("telemetry", "enabled", true) as bool, "Telemetrie bleibt")
	assert_almost_eq(back.get_value("audio", "sfx", 0.0) as float, 0.33, 1e-5)


func test_corrupt_settings_fall_back_to_defaults() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "music", "sehr laut")
	cfg.set_value("audio", "master", 5.0)
	cfg.save(TEST_SETTINGS)
	AudioManager.load_settings()
	assert_eq(AudioManager.volume(AudioMix.VOL_MUSIC), AudioMix.DEFAULTS["music"])
	assert_eq(AudioManager.volume(AudioMix.VOL_MASTER), 1.0, "begrenzt")


func test_play_needs_attached_scene_and_respects_interval() -> void:
	AudioManager.detach(self)
	assert_false(AudioManager.play(AudioCues.SUCCESS), "ohne Spielszene still")
	AudioManager.attach(self)
	var before: int = AudioManager.played_count(AudioCues.REPORT)
	assert_true(AudioManager.play(AudioCues.REPORT))
	assert_false(AudioManager.play(AudioCues.REPORT), "Mindestabstand")
	assert_eq(AudioManager.played_count(AudioCues.REPORT), before + 1)
	assert_false(AudioManager.play("gibt_es_nicht"))
	assert_push_warning("unbekannter Cue")


func test_detach_of_other_scene_is_ignored() -> void:
	var other: RefCounted = RefCounted.new()
	AudioManager.detach(other)
	assert_true(AudioManager.is_attached(), "nur die angemeldete Szene meldet ab")


func test_tool_hits_and_tree_fall() -> void:
	var kinds: Array[ToolSwing.Kind] = [
		ToolSwing.Kind.AXE, ToolSwing.Kind.SAW, ToolSwing.Kind.HARVESTER, ToolSwing.Kind.TABLET
	]
	for k: ToolSwing.Kind in kinds:
		var id: String = AudioCues.tool_cue(k)
		var before: int = AudioManager.played_count(id)
		assert_true(AudioManager.play_tool_hit(k), "Treffer %s" % id)
		assert_eq(AudioManager.played_count(id), before + 1)
	watch_signals(AudioManager)
	assert_true(AudioManager.play_tree_fall(Vector3(5, 0, -8), 0.8))
	assert_signal_emitted_with_parameters(AudioManager, "cue_played", [AudioCues.TREE_FALL])


func test_buttons_click() -> void:
	var b: Button = Button.new()
	add_child_autofree(b)
	var before: int = AudioManager.played_count(AudioCues.UI_CLICK)
	await wait_physics_frames(1)
	b.pressed.emit()
	assert_eq(AudioManager.played_count(AudioCues.UI_CLICK), before + 1, "jeder Button klickt")
	var quiet: Button = Button.new()
	quiet.set_meta("silent", true)
	add_child_autofree(quiet)
	await wait_physics_frames(1)
	quiet.pressed.emit()
	assert_eq(AudioManager.played_count(AudioCues.UI_CLICK), before + 1, "stumme Buttons")


func test_music_follows_context() -> void:
	AudioManager.update_mix(_snap(0.1, 1))
	assert_eq(AudioManager.music_context(), MusicPlan.Context.PLAY)
	assert_true(MusicPlan.POOL_EARLY.has(AudioManager.music_track()), "heiteres Stück zu Fuß")
	assert_gt(AudioManager.music_target(), 0.9)
	var dialog: AudioMix.Snapshot = _snap(0.1, 1)
	dialog.dialog_open = true
	AudioManager.update_mix(dialog)
	assert_eq(AudioManager.music_track(), "local_forecast", "Fahrstuhlmusik im Dialog")
	var inspector: AudioMix.Snapshot = _snap(0.1, 1)
	inspector.inspector_visible = true
	AudioManager.update_mix(inspector)
	assert_eq(AudioManager.music_track(), "sneaky_snitch", "Prüfer schleicht")
	AudioManager.update_mix(_snap(0.95, 8))
	assert_true(MusicPlan.POOL_LATE.has(AudioManager.music_track()), "zurück zur Playlist")
	assert_lt(AudioManager.music_target(), 0.75, "spät leiser")
	var fin: AudioMix.Snapshot = _snap(0.99, 10)
	fin.finale_active = true
	fin.finale_heat = 0.7
	AudioManager.update_mix(fin)
	assert_eq(AudioManager.music_track(), "finale", "Finale: eigenes Stück")
	assert_gt(AudioManager.hum_target(), 0.5, "Kettenrodung brummen")


func test_ambience_fades_with_clearing() -> void:
	AudioManager.update_mix(_snap(0.0))
	var full: Vector2 = AudioManager.ambience_target()
	AudioManager.update_mix(_snap(0.6))
	var half: Vector2 = AudioManager.ambience_target()
	AudioManager.update_mix(_snap(0.97))
	var bare: Vector2 = AudioManager.ambience_target()
	assert_eq(full, Vector2(1, 1), "voller Regenwald")
	assert_lt(half.x, full.x)
	assert_lt(half.y, half.x, "Vögel zuerst weg")
	assert_lt(bare.x, 0.02, "Ödnis fast still")


func test_end_sequence_is_silent() -> void:
	AudioManager.update_mix(_snap(0.5, 5))
	AudioManager.settle()
	assert_false(AudioManager.is_silencing())
	var ended: AudioMix.Snapshot = _snap(1.0, 10)
	ended.finished = true
	AudioManager.update_mix(ended)
	assert_eq(AudioManager.music_context(), MusicPlan.Context.ENDED)
	assert_true(AudioManager.is_silencing(), "Musik, Ambiente und Brummen aus")
	for i: int in 40:
		AudioManager.advance(0.25)
	var music: AudioStreamPlayer = AudioManager.get_node("Music0") as AudioStreamPlayer
	var music2: AudioStreamPlayer = AudioManager.get_node("Music1") as AudioStreamPlayer
	var bed: AudioStreamPlayer = AudioManager.get_node("Ambience0") as AudioStreamPlayer
	assert_false(music.playing or music2.playing, "Musik gestoppt")
	assert_false(bed.playing, "Ambiente gestoppt")


func test_detach_silences_everything() -> void:
	AudioManager.update_mix(_snap(0.2, 2))
	AudioManager.settle()
	var bed: AudioStreamPlayer = AudioManager.get_node("Ambience0") as AudioStreamPlayer
	assert_true(bed.playing, "Ambiente läuft")
	AudioManager.detach(self)
	assert_false(bed.playing, "abgemeldet: still")
	assert_eq(AudioManager.music_track(), "")
	AudioManager.attach(self)


## M5.5 Teil 3: Motorton am eigenen Fahrzeug – Antrieb wechseln, ausschalten, beim
## Abmelden verstummen.
func test_engine_loop_switches_and_stops() -> void:
	AudioManager.set_engine("heli", 0.8)
	assert_eq(AudioManager.engine_kind(), "heli")
	AudioManager.advance(1.0)
	var engine: AudioStreamPlayer = AudioManager.get_node("Engine") as AudioStreamPlayer
	assert_not_null(engine.stream, "Hubschrauber-Schleife geladen")
	assert_true(engine.playing)
	AudioManager.set_engine("propeller", 0.2)
	assert_eq(AudioManager.engine_kind(), "propeller")
	AudioManager.set_engine("ufo", 1.0)
	assert_eq(AudioManager.engine_kind(), "", "unbekannter Antrieb = aus")
	AudioManager.advance(2.0)
	assert_false(engine.playing, "ausgeblendet")
	AudioManager.set_engine("motor", 1.0)
	AudioManager.detach(self)
	assert_eq(AudioManager.engine_kind(), "", "Abmelden setzt zurück")
	AudioManager.attach(self)


## Playtest-Runde 2, Paket A: Motor in Schichten – Leerlauf hörbar, Gas hebt Drehzahl und
## Last-Schicht, beim Fahren Reifen und Fahrtwind; Hupe als Geräusch.
func test_engine_layers_follow_gas_and_speed() -> void:
	AudioManager.set_engine("motor", 0.0, 0.0, 0.0, true)
	AudioManager.advance(1.0)
	var idle: AudioStreamPlayer = AudioManager.get_node("Engine") as AudioStreamPlayer
	var load_p: AudioStreamPlayer = AudioManager.get_node("EngineLoad") as AudioStreamPlayer
	assert_true(idle.playing, "Leerlauf läuft")
	assert_gt(idle.volume_db, -30.0, "Leerlauf nicht im Rauschen versteckt")
	var g0: PackedFloat32Array = AudioManager.engine_gains()
	var pitch0: float = idle.pitch_scale
	AudioManager.set_engine("motor", 1.0, 0.8, 24.0, true)
	for _i: int in 30:
		AudioManager.advance(0.1)
	var g1: PackedFloat32Array = AudioManager.engine_gains()
	assert_gt(g1[1], g0[1], "Last-Schicht lauter")
	assert_true(load_p.playing, "Last-Schicht läuft")
	assert_gt(idle.pitch_scale, pitch0, "Drehzahl hörbar höher")
	assert_gt(g1[2], 0.0, "Reifen")
	assert_gt(g1[3], 0.0, "Fahrtwind")
	assert_gt(AudioManager.engine_state().gear, 0, "im Gang")
	watch_signals(AudioManager)
	AudioManager.horn()
	assert_signal_emitted_with_parameters(AudioManager, "cue_played", [AudioCues.HORN])
	AudioManager.set_engine("", 0.0)
	for _i: int in 30:
		AudioManager.advance(0.1)
	assert_false(idle.playing, "aus")
	assert_false((AudioManager.get_node("Tires") as AudioStreamPlayer).playing)


## M5.5 Teil 4: 3D-Schleifen an den Crews (höchstens drei, unbekannte Arten aus).
func test_crew_loops() -> void:
	var pos: Array[Vector3] = [
		Vector3(1, 0, 2), Vector3(5, 0, 5), Vector3(9, 0, 1), Vector3(3, 3, 3)
	]
	AudioManager.set_crew_loops(pos, PackedStringArray(["saw", "ufo", "motor", "saw"]))
	var kinds: PackedStringArray = AudioManager.crew_loop_kinds()
	assert_eq(kinds.size(), AudioManager.CREW_LOOPS)
	assert_eq(kinds[0], "saw")
	assert_eq(kinds[1], "", "unbekannte Art = aus")
	assert_eq(kinds[2], "motor")
	assert_lte(AudioManager.CREW_LOOPS + AudioManager.VOICES_3D, 8, "höchstens 8 3D-Stimmen")
	AudioManager.set_crew_loops([], PackedStringArray())
	assert_eq(AudioManager.crew_loop_kinds()[0], "", "verstummt")
	AudioManager.set_crew_loops(pos, PackedStringArray(["drone"]))
	AudioManager.detach(self)
	assert_eq(AudioManager.crew_loop_kinds()[0], "", "Abmelden setzt zurück")
	AudioManager.attach(self)


## M6 Teil 5: Stimmungswechsel blenden weich über (neuer Player startet leise, der alte
## läuft aus); Signale der Szene laufen über die Sonde und die Entprellung.
func test_dynamic_mood_transitions() -> void:
	AudioManager.update_mix(_snap(0.1, 1))
	AudioManager.settle()
	var calm: String = AudioManager.music_track()
	var drive: AudioMix.Snapshot = _snap(0.1, 1)
	drive.driving = true
	AudioManager.update_mix(drive)
	assert_true(MusicPlan.POOL_DRIVE.has(AudioManager.music_track()), "treibend im Fahrzeug")
	assert_ne(AudioManager.music_track(), calm)
	assert_eq(AudioManager.music_context(), MusicPlan.Context.DRIVE)
	var shop: AudioMix.Snapshot = _snap(0.1, 1)
	shop.shop_open = true
	AudioManager.update_mix(shop)
	assert_true(MusicPlan.POOL_SHOP.has(AudioManager.music_track()), "Fahrstuhlmusik im Shop")
	AudioManager.update_mix(_snap(0.1, 1))
	assert_eq(AudioManager.music_context(), MusicPlan.Context.PLAY, "wieder ruhig")
	var credits: AudioMix.Snapshot = _snap(1.0, 10)
	credits.finished = true
	AudioManager.update_mix(credits)
	assert_true(AudioManager.is_silencing(), "Endsequenz still")
	credits.credits = true
	AudioManager.update_mix(credits)
	assert_eq(AudioManager.music_track(), "credits", "Abspann mit eigenem Stück")
	assert_gt(AudioManager.music_target(), 0.0)


func test_mood_probe_is_debounced() -> void:
	var flags: Array[int] = [MusicMood.FLAG_VEHICLE]
	AudioManager.mood_probe = func() -> int: return flags[0]
	var s: AudioMix.Snapshot = AudioManager.snapshot()
	assert_false(s.driving, "erst nach der Anlaufzeit")
	var steps: int = ceili(MusicMood.DRIVE_ON_S / AudioManager.MIX_INTERVAL)
	for _i: int in steps:
		s = AudioManager.snapshot()
	assert_true(s.driving, "nach der Anlaufzeit treibend")
	flags[0] = MusicMood.FLAG_SHOP
	s = AudioManager.snapshot()
	assert_true(s.shop_open)
	assert_true(s.driving, "Nachlauf hält die Stimmung kurz")
