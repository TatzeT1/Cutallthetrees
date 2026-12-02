extends GutTest
## ConsumeFx (M6 Teil 1): Zeitleisten der Hand-Animation und Nebenwirkungs-Effekte aus Buffs.

var defs: Defs = Defs.load_file()


func test_kinds_and_durations() -> void:
	assert_eq(ConsumeFx.kind_of("beer"), ConsumeFx.KIND_DRINK)
	assert_eq(ConsumeFx.kind_of("cig"), ConsumeFx.KIND_SMOKE)
	assert_eq(ConsumeFx.kind_of("flask"), ConsumeFx.KIND_FLASK)
	assert_eq(ConsumeFx.kind_of("sapling"), "", "Setzling wird gepflanzt, nicht eingenommen")
	assert_almost_eq(ConsumeFx.duration(ConsumeFx.KIND_SMOKE), 5.0, 0.001, "Rauchpause 5 s")
	assert_eq(ConsumeFx.duration("nix"), 0.0)


func test_hand_comes_and_goes() -> void:
	for kind: String in [ConsumeFx.KIND_DRINK, ConsumeFx.KIND_SMOKE, ConsumeFx.KIND_FLASK]:
		assert_almost_eq(ConsumeFx.beat(kind, 0.0).away, 1.0, 0.001, "%s: kommt von unten" % kind)
		var mid: float = ConsumeFx.duration(kind) * 0.45
		assert_lt(ConsumeFx.beat(kind, mid).away, 0.01, "%s: mittendrin im Bild" % kind)
		assert_true(ConsumeFx.beat(kind, ConsumeFx.duration(kind) - 0.01).away > 0.9)
		assert_false(ConsumeFx.beat(kind, ConsumeFx.duration(kind) + 0.1).active, "danach vorbei")


func test_drink_tilts_and_empties_then_drops() -> void:
	var up: ConsumeFx.Beat = ConsumeFx.beat(ConsumeFx.KIND_DRINK, 1.7)
	assert_gt(up.tilt, 0.9, "beim Trinken gekippt")
	assert_almost_eq(up.open, 1.0, 0.001, "Bügel offen")
	assert_eq(up.released, -1.0)
	assert_false(ConsumeFx.beat(ConsumeFx.KIND_DRINK, 1.0).empty, "erst voll")
	var late: ConsumeFx.Beat = ConsumeFx.beat(ConsumeFx.KIND_DRINK, 3.1)
	assert_true(late.empty, "nach dem Trinken leer")
	assert_gt(late.released, 0.0, "leere Flasche wird losgelassen")
	assert_lt(ConsumeFx.beat(ConsumeFx.KIND_DRINK, 2.0).released, 0.0)


func test_smoke_glow_exhale_and_flick() -> void:
	var draw: ConsumeFx.Beat = ConsumeFx.beat(ConsumeFx.KIND_SMOKE, 0.95)
	assert_gt(draw.draw, 0.9, "Zug lässt die Glut aufleuchten")
	var out: ConsumeFx.Beat = ConsumeFx.beat(ConsumeFx.KIND_SMOKE, 1.7)
	assert_gt(out.exhale, 0.0, "Rauch kommt aus dem Mund")
	assert_gt(out.wisp, 0.0, "Rauchfaden aus der Glut")
	assert_eq(ConsumeFx.beat(ConsumeFx.KIND_SMOKE, 0.2).exhale, 0.0)
	var end: ConsumeFx.Beat = ConsumeFx.beat(ConsumeFx.KIND_SMOKE, 4.6)
	assert_gt(end.released, 0.0, "Kippe wird weggeschnippt")
	assert_eq(end.wisp, 0.0, "kein Faden mehr")


func test_flask_goes_into_the_pocket() -> void:
	assert_false(ConsumeFx.beat(ConsumeFx.KIND_FLASK, 1.3).stowed)
	assert_true(ConsumeFx.beat(ConsumeFx.KIND_FLASK, 3.0).stowed)
	assert_eq(ConsumeFx.beat(ConsumeFx.KIND_FLASK, 3.0).released, -1.0, "wird nicht weggeworfen")


func test_look_follows_buffs() -> void:
	var p: PlayerState = PlayerState.new()
	assert_true(ConsumeFx.look(p, 10).is_off(), "ohne Buffs keine Effekte")
	Character.add_buff(defs, p, "beer", 0, 1800)
	var l: ConsumeFx.Look = ConsumeFx.look(p, 100)
	assert_gt(l.sway, 0.0)
	assert_lt(l.sway, 0.5, "dezent")
	assert_gt(l.tint, 0.0)
	assert_eq(l.haze, 0.0)
	assert_true(ConsumeFx.look(p, 1800).is_off(), "nach Ablauf aus")
	Character.add_buff(defs, p, "flask_after", 0, 1800)
	Character.add_buff(defs, p, "residual", 0, 1800)
	assert_lte(ConsumeFx.look(p, 100).sway, 1.0, "begrenzt")
	assert_gt(ConsumeFx.look(p, 100).sway, l.sway, "Nebenwirkungen addieren sich")


func test_smoke_gives_haze_only() -> void:
	var p: PlayerState = PlayerState.new()
	Character.add_buff(defs, p, "smoke", 0, 900)
	var l: ConsumeFx.Look = ConsumeFx.look(p, 10)
	assert_gt(l.haze, 0.0)
	assert_eq(l.sway, 0.0, "Rauch lässt das Bild nicht schwanken")


func test_look_switched_off_by_setting() -> void:
	var p: PlayerState = PlayerState.new()
	Character.add_buff(defs, p, "beer", 0, 1800)
	assert_true(ConsumeFx.look(p, 10, 0.0).is_off(), "Barrierefreiheit: aus")
	assert_true(ConsumeFx.look(null, 10).is_off())


func test_sway_is_gentle_and_scales() -> void:
	var worst: float = 0.0
	for i: int in 400:
		var a: Vector3 = ConsumeFx.sway_angles(float(i) * 0.1, 1.0)
		worst = maxf(worst, maxf(absf(a.x), maxf(absf(a.y), absf(a.z))))
	assert_lt(worst, deg_to_rad(1.5), "höchstens etwa ein Grad")
	assert_eq(ConsumeFx.sway_angles(3.0, 0.0), Vector3.ZERO)


func test_setting_roundtrip_keeps_other_sections() -> void:
	var path: String = "user://test_body_fx.cfg"
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("audio", "master", 0.4)
	cfg.save(path)
	BodyFxSetting.enabled = false
	assert_eq(BodyFxSetting.save_to(path), OK)
	BodyFxSetting.enabled = true
	assert_false(BodyFxSetting.load_from(path), "gespeichert: aus")
	var back: ConfigFile = ConfigFile.new()
	back.load(path)
	var master: float = back.get_value("audio", "master", 0.0)
	assert_almost_eq(master, 0.4, 0.0001)
	assert_true(BodyFxSetting.load_from("user://gibt_es_nicht.cfg"), "Standard: an")
	DirAccess.remove_absolute(path)
