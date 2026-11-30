extends GutTest
## Motorton (Playtest-Runde 2, Paket A; User: „beim Fahren höre ich nichts“): Drehzahl, Gänge,
## Schichten, Reifen/Wind, Zuordnung je Fahrzeug und hörbare Pegel der Dateien.

const DT: float = 1.0 / 30.0
## Ziel-Pegel (dBFS vor den Bussen) der Leerlauf-Schicht: hörbar über dem Regenwald-Ambiente
## (Grundrauschen im Mittel −36 dBFS) und unter den Werkzeug-Treffern.
const IDLE_MIN_DB: float = -25.0
const IDLE_MAX_DB: float = -12.0


func _run(es: EngineSound, gas: float, frac: float, seconds: float) -> void:
	for _i: int in roundi(seconds / DT):
		es.step(gas, frac, frac * 30.0, true, DT)


func test_rev_in_place_and_idle() -> void:
	var es: EngineSound = EngineSound.new()
	es.reset("motor")
	_run(es, 0.0, 0.0, 1.0)
	assert_almost_eq(es.rpm, EngineSound.RPM_IDLE, 1e-4, "Leerlauf")
	var idle_pitch: float = es.pitch()
	assert_gt(es.idle_gain(), es.load_gain(), "im Leerlauf tuckert die Leerlauf-Schicht")
	_run(es, 1.0, 0.0, 1.0)
	assert_almost_eq(es.rpm, EngineSound.RPM_REV_STANDING, 1e-3, "Gasstoß im Stand")
	assert_gt(es.pitch(), idle_pitch, "dreht hoch")
	assert_almost_eq(es.load_level, 1.0, 1e-3)
	assert_eq(es.tire_gain(), 0.0, "im Stand keine Reifen")


func test_gears_shift_and_layers_crossfade() -> void:
	var es: EngineSound = EngineSound.new()
	es.reset("motor")
	var last_gear: int = 0
	var drops: int = 0
	var prev_target: float = 0.0
	for i: int in range(3, 101):
		var frac: float = float(i) / 100.0
		es.step(1.0, frac, frac * 30.0, true, DT)
		var target: float = es.target_rpm(1.0)
		if es.gear > last_gear:
			drops += 1 if target < prev_target else 0
			last_gear = es.gear
		prev_target = target
	assert_eq(last_gear, EngineSound.GEARS - 1, "bis in den höchsten Gang")
	assert_eq(drops, EngineSound.GEARS - 1, "beim Hochschalten fällt die Drehzahl")
	_run(es, 1.0, 0.9, 2.0)
	assert_gt(es.load_gain(), es.idle_gain(), "unter Last die Last-Schicht")
	assert_gt(es.tire_gain(), 0.3, "Reifen hörbar")
	assert_lte(es.tire_gain(), EngineSound.TIRE_MAX)
	assert_gt(es.wind_gain(), 0.0, "Fahrtwind")
	assert_lte(es.wind_gain(), EngineSound.WIND_MAX, "dezent")
	es.step(0.0, 0.9, 27.0, false, DT)
	assert_eq(es.tire_gain(), 0.0, "ohne Bodenkontakt keine Reifen")


func test_aircraft_follow_power_and_off_is_silent() -> void:
	var es: EngineSound = EngineSound.new()
	es.reset("heli")
	assert_false(EngineSound.is_ground_kind("heli"))
	assert_true(EngineSound.is_ground_kind("motor"))
	_run(es, 0.2, 0.2, 2.0)
	var low: float = es.idle_gain()
	_run(es, 1.0, 1.0, 2.0)
	assert_gt(es.idle_gain(), low, "lauter unter Last")
	assert_eq(es.tire_gain(), 0.0)
	assert_eq(es.load_gain(), es.load_gain(), "keine NaN")
	es.reset("")
	assert_eq(es.idle_gain(), 0.0)
	assert_eq(es.load_gain(), 0.0)
	assert_eq(es.wind_gain(), 0.0)


func test_every_vehicle_maps_to_layers() -> void:
	var defs: Defs = Defs.load_file()
	for v: DefsVehicles.VehicleDef in defs.vehicles:
		var kind: String = AudioCues.engine_for(v.id)
		assert_true(AudioCues.ENGINES.has(kind), "%s: Antrieb %s" % [v.id, kind])
		var idle: Dictionary = AudioCues.engine_layer(kind, "idle")
		assert_false(idle.is_empty(), "%s: Leerlauf-Schicht" % v.id)
		assert_true(ResourceLoader.exists(str(idle["path"])), str(idle["path"]))
	assert_false(AudioCues.engine_layer("motor", "load").is_empty(), "Bodenfahrzeuge mit Last")
	assert_true(AudioCues.engine_layer("ufo", "idle").is_empty())


## Effektiver Pegel jeder Leerlauf-Schicht im Leerlauf (Datei-Mittel + Grundpegel + Faktor).
func test_idle_levels_are_audible() -> void:
	for kind: String in AudioCues.ENGINES:
		var es: EngineSound = EngineSound.new()
		es.reset(kind)
		_run(es, 0.0, 0.0, 1.0)
		var idle: Dictionary = AudioCues.engine_layer(kind, "idle")
		var db: float = (
			(idle["rms_db"] as float) + (idle["db"] as float) + AudioMix.gain_to_db(es.idle_gain())
		)
		assert_between(db, IDLE_MIN_DB, IDLE_MAX_DB, "%s: %.1f dBFS im Leerlauf" % [kind, db])
	# Reifen und Wind dezent: unter dem Motor.
	var tire: float = (
		(AudioCues.TIRE_LOOP["rms_db"] as float) + (AudioCues.TIRE_LOOP["db"] as float)
	)
	assert_lt(tire, IDLE_MIN_DB + 3.0, "Reifen leiser als der Motor")


## Die gemessenen Mittelpegel der eigenen WAV-Dateien stimmen (±1,5 dB), damit die Tabelle
## nicht lügt; die Schleifen sind im Import vorwärts geloopt.
func test_wav_levels_match_table() -> void:
	var layers: Array[Dictionary] = [
		AudioCues.engine_layer("motor", "idle"),
		AudioCues.engine_layer("motor", "load"),
		AudioCues.TIRE_LOOP,
		AudioCues.WIND_LOOP,
	]
	for layer: Dictionary in layers:
		var path: String = str(layer["path"])
		var rms: float = _wav_rms_db(path)
		assert_almost_eq(rms, layer["rms_db"] as float, 1.5, "%s: %.1f dB" % [path, rms])
		var w: AudioStreamWAV = load(path) as AudioStreamWAV
		assert_eq(w.loop_mode, AudioStreamWAV.LOOP_FORWARD, path + " geloopt")


## Mittelpegel (dBFS) einer 16-Bit-Mono-WAV (Kopf 44 Bytes, wie tools/gen_audio.py schreibt).
func _wav_rms_db(path: String) -> float:
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	var n: int = floori((bytes.size() - 44) / 2.0)
	var acc: float = 0.0
	for i: int in n:
		var s: float = float(bytes.decode_s16(44 + i * 2)) / 32768.0
		acc += s * s
	return 10.0 * log(acc / float(maxi(n, 1))) / log(10.0)
