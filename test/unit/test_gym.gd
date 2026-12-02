extends GutTest
## Gym (M5.10 Teil B4, `docs/FORTSCHRITT.md` 3.3): Manifest der Halle und ihrer sechs Geräte
## ([GymLayout]), Übersetzung ins Interior-Kit ([InteriorLayout]), Satz-Zählung und XP-Formel
## ([GymTraining]) gegen den echten Core ([Character.tick]), Hinweis am Gerät ([Interaction]).

const DEVICES: PackedStringArray = [
	"bench", "dumbbells", "treadmill", "pullup", "punching_bag", "chop_stump"
]
## Halbe Ausdehnung der Bodenfläche der Halle (m, Manifest `walk` „floor“).
const FLOOR_HALF: Vector2 = Vector2(5.88, 3.88)

var defs: Defs
var layout: GymLayout


func before_all() -> void:
	defs = Defs.load_file()
	layout = GymLayout.shared()


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.progress.owned.append("gym_pass")
	return GameSession.new(defs, st, 11)


# --- Manifest und Halle ------------------------------------------------------------------


func test_six_devices_with_points() -> void:
	assert_eq(layout.device_count(), 6, "sechs Geräte")
	for id: String in DEVICES:
		var g: DefsProgress.GymDef = defs.progress.gym_device(id)
		assert_not_null(g, "Gerät %s in balance.json" % id)
		var d: GymLayout.Device = layout.device_for(g.model)
		assert_not_null(d, "Modell zu %s" % id)
		for key: String in ["use_spot", "camera_use", "foot_l", "foot_r"]:
			assert_true(d.point(key).is_finite(), "%s: Punkt %s" % [id, key])
		assert_true(d.camera_forward.is_normalized(), "%s: Blickrichtung normiert" % id)
		assert_true(d.box.size.length() > 0.5, "%s: Hüllquader" % id)


func test_use_spots_and_cameras_inside_hall() -> void:
	for key: String in layout.by_model:
		var d: GymLayout.Device = layout.by_model[key]
		for pt: String in ["use_spot", "camera_use"]:
			var p: Vector3 = d.point(pt)
			assert_lt(absf(p.x), FLOOR_HALF.x, "%s.%s x in der Halle" % [key, pt])
			assert_lt(absf(p.z), FLOOR_HALF.y, "%s.%s z in der Halle" % [key, pt])
		assert_gt(d.point("camera_use").y, 1.0, "%s: Kamera über Augenhöhe der Geräte" % key)


func test_yaw_of_forward() -> void:
	assert_almost_eq(GymLayout.yaw_of(Vector3(0.0, 0.0, -1.0)), 0.0, 1e-6)
	assert_almost_eq(absf(GymLayout.yaw_of(Vector3(0.0, 0.0, 1.0))), PI, 1e-6)
	var v: Vector3 = Vector3(0.0, 0.0, -1.0).rotated(Vector3.UP, GymLayout.yaw_of(Vector3.RIGHT))
	assert_almost_eq(v.x, 1.0, 1e-5, "Front (−Z) zeigt nach +X")


func test_hall_is_a_walkable_building() -> void:
	var il: InteriorLayout = InteriorLayout.shared()
	assert_true(il.has(GymLayout.HALL), "Halle im Interior-Kit")
	var m: InteriorLayout.Model = il.model(GymLayout.HALL)
	assert_eq(m.dir, GymLayout.DIR, "Dateien liegen im Gym-Ordner")
	assert_gt(m.door_width, 1.0, "Tür")
	assert_gt(m.walk_names.find("walk_floor"), -1, "Hauptfläche")
	assert_gt(il.inner_box(GymLayout.HALL).size.y, 3.0, "Innenraum mit Decke")
	# Wände der Halle (5) und Quader der Geräte (6 Geräte, mindestens je einer).
	assert_gt(m.cols.size(), 11, "Wände, Möbel und Geräte-Quader")
	var walls: PackedFloat32Array = []
	var floors: PackedFloat32Array = []
	assert_true(il.place(GymLayout.HALL, 100.0, 0.0, 50.0, 0.0, walls, floors))
	assert_eq(walls.size() % WallBoxes.STRIDE, 0)
	assert_gt(walls.size(), m.cols.size() * WallBoxes.STRIDE, "mit Decke")
	assert_gt(floors.size(), 0, "begehbarer Boden")


func test_device_boxes_block_at_their_slots() -> void:
	var m: InteriorLayout.Model = InteriorLayout.shared().model(GymLayout.HALL)
	var bench: GymLayout.Device = layout.device_for("gym/gym_bench_press")
	var found: bool = false
	for i: int in m.col_names.size():
		if m.col_names[i] == "gym_bench_press/col_bench":
			found = true
			var c: PackedFloat32Array = m.cols[i]
			assert_almost_eq(c[0], bench.slot.x, 1.0, "Quader der Hantelbank am Stellplatz")
			assert_almost_eq(c[2], bench.slot.z + 0.18, 1.0)
	assert_true(found, "Quader der Hantelbank")


func test_deco_boxes() -> void:
	assert_true(layout.deco.has("vending"), "Getränkeautomat")
	assert_true(layout.deco.has("ashtray"), "Aschenbecher")
	for id: String in layout.deco:
		assert_true(GymLayout.DECO_KEYS.has(id))
		assert_gt(layout.deco[id].size.y, 0.8, "%s hat Höhe" % id)


# --- Sätze und XP -----------------------------------------------------------------------


func test_sets_of_30_seconds() -> void:
	assert_eq(GymTraining.set_number(0.0), 1)
	assert_eq(GymTraining.set_number(29.9), 1)
	assert_eq(GymTraining.set_number(30.0), 2)
	assert_eq(GymTraining.set_number(95.0), 4)
	assert_almost_eq(GymTraining.set_elapsed(41.0), 11.0, 1e-9)
	assert_almost_eq(GymTraining.set_fraction(45.0), 0.5, 1e-9)
	assert_eq(GymTraining.set_number(-5.0), 1, "negativ zählt als 0")


func test_main_stat() -> void:
	assert_eq(GymTraining.main_stat(defs.progress.gym_device("bench")), DefsProgress.STAT_STR)
	assert_eq(GymTraining.main_stat(defs.progress.gym_device("treadmill")), DefsProgress.STAT_STA)
	assert_eq(
		GymTraining.main_stat(defs.progress.gym_device("punching_bag")), DefsProgress.STAT_SPD
	)


## Die Abnahme: an allen sechs Geräten per Befehl trainieren, XP und Stufe steigen genau wie die
## Formel (und damit wie [method Character.tick] im Core).
func test_every_device_trains_by_formula() -> void:
	for id: String in DEVICES:
		var s: GameSession = _session()
		var p: PlayerState = s.state.host()
		p.xp = PackedFloat64Array([250.0, 120.0, 90.0])
		var g: DefsProgress.GymDef = defs.progress.gym_device(id)
		var before: PackedFloat64Array = p.xp.duplicate()
		var m: Character.Mods = Character.mods(defs, s.state, p)
		var want: PackedFloat64Array = GymTraining.xp_gain(defs, g, p, m, 8.0)
		var level0: Array[int] = []
		for i: int in DefsProgress.STAT_COUNT:
			level0.append(Character.level_of(defs.progress.character, p.xp[i]))
		var r: CommandResult = s.apply(GameCommand.gym(id, true))
		assert_true(r.ok, "%s: Befehl gym" % id)
		assert_eq(p.gym, id)
		for _t: int in 80:
			s.advance(Simulation.TICK_DT)
		assert_eq(p.gym, id, "%s: nach 8 s noch am Gerät" % id)
		for i: int in DefsProgress.STAT_COUNT:
			assert_almost_eq(
				p.xp[i] - before[i], want[i], 1e-6, "%s: XP %d wie die Formel" % [id, i]
			)
			var lv: int = Character.level_of(defs.progress.character, p.xp[i])
			var expect: int = Character.level_of(defs.progress.character, before[i] + want[i])
			assert_eq(lv, expect, "%s: Stufe %d wie die Formel" % [id, i])
			assert_true(lv >= level0[i], "%s: Stufe sinkt nie" % id)
		# Hauptwert des Geräts hat zugelegt.
		var ms: int = GymTraining.main_stat(g)
		assert_gt(p.xp[ms], before[ms], "%s: Hauptwert steigt" % id)
		assert_true(s.apply(GameCommand.gym(id, false)).ok, "%s: Gerät verlassen" % id)
		assert_eq(p.gym, "")


func test_bench_levels_up_strength() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	p.xp = PackedFloat64Array([280.0, 0.0, 0.0])
	assert_eq(Character.level_of(defs.progress.character, p.xp[0]), 0)
	assert_true(s.apply(GameCommand.gym("bench", true)).ok)
	for _t: int in 20:
		s.advance(Simulation.TICK_DT)
	assert_eq(Character.level_of(defs.progress.character, p.xp[0]), 1, "Kraft Stufe 1 nach 2 s")


func test_level_fraction_bar() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	var m: Character.Mods = Character.mods(defs, s.state, p)
	var cd: DefsProgress.CharacterDef = defs.progress.character
	p.xp[0] = 0.0
	assert_almost_eq(GymTraining.level_fraction(defs, p, 0, m), 0.0, 1e-9)
	p.xp[0] = Character.xp_for_level(cd, 1) * 0.5
	assert_almost_eq(GymTraining.level_fraction(defs, p, 0, m), 0.5, 1e-6)
	p.xp[0] = Character.xp_for_level(cd, 3) + 1.0e-3
	var f: float = GymTraining.level_fraction(defs, p, 0, m)
	assert_true(f >= 0.0 and f < 0.01, "knapp über einer Stufe fast leer")
	p.xp[0] = Character.xp_for_level(cd, Character.cap(defs, m)) * 2.0
	assert_eq(GymTraining.level_fraction(defs, p, 0, m), 1.0, "an der Obergrenze voll")


func test_plateau_halves_gym_xp() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var m: Character.Mods = Character.mods(defs, s.state, p)
	var g: DefsProgress.GymDef = defs.progress.gym_device("bench")
	var low: PackedFloat64Array = GymTraining.xp_gain(defs, g, p, m, 1.0)
	p.xp[0] = Character.xp_for_level(cd, cd.gym_plateau_level) + 1.0
	var high: PackedFloat64Array = GymTraining.xp_gain(defs, g, p, m, 1.0)
	assert_almost_eq(high[0], low[0] * cd.gym_plateau_mult, 1e-6, "Plateau: halbe Gym-XP")


# --- Hinweis am Gerät ----------------------------------------------------------------------


func test_prompt_needs_pass_then_offers_training() -> void:
	var st: GameState = GameState.new_game(defs)
	var p: PlayerState = st.host()
	var eco: Economy = Economy.new(defs)
	var t: Interaction.Target = Interaction.Target.of(Interaction.Kind.GYM_DEVICE, 2.0)
	t.id = "bench"
	var pr: Interaction.Prompt = Interaction.resolve(defs, eco, null, st, p, t)
	assert_eq(pr.action, Interaction.Action.INFO, "ohne Abo nur Name und Zustand")
	assert_eq(pr.status_key, "GYM_STATUS_NO_PASS")
	assert_false(pr.uses_e())
	st.progress.owned.append("gym_pass")
	pr = Interaction.resolve(defs, eco, null, st, p, t)
	assert_eq(pr.action, Interaction.Action.GYM_USE)
	assert_true(pr.uses_e(), "E am Gerät")
	assert_eq(pr.name_key, "GYM_BENCH_NAME")
	var cmd: Dictionary = Interaction.command(pr, t)
	assert_eq(str(cmd["type"]), GameCommand.GYM)
	assert_eq(GameCommand.arg_str(cmd, "device"), "bench")
	p.exhausted = true
	pr = Interaction.resolve(defs, eco, null, st, p, t)
	assert_eq(pr.status_key, "GYM_STATUS_TIRED", "erschöpft: kein E")


func test_device_busy_for_second_player() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.gym("bench", true)).ok)
	var join: Dictionary = GameCommand.join("Kollege")
	join["player"] = "p-kollege"
	assert_true(s.apply(join).ok)
	var other: PlayerState = s.state.player("p-kollege")
	assert_not_null(other)
	var eco: Economy = Economy.new(defs)
	s.state.progress.owned.append("gym_pass")
	var t: Interaction.Target = Interaction.Target.of(Interaction.Kind.GYM_DEVICE, 1.0)
	t.id = "bench"
	var pr: Interaction.Prompt = Interaction.resolve(defs, eco, null, s.state, other, t)
	assert_eq(pr.status_key, "GYM_STATUS_BUSY")
