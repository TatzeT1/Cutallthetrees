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


# --- Runden und XP ----------------------------------------------------------------------


func _perfect(n: int) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for _i: int in n:
		out.append(GymTraining.GRADE_PERFECT)
	return out


func test_main_stat() -> void:
	assert_eq(GymTraining.main_stat(defs.progress.gym_device("bench")), DefsProgress.STAT_STR)
	assert_eq(GymTraining.main_stat(defs.progress.gym_device("treadmill")), DefsProgress.STAT_STA)
	assert_eq(
		GymTraining.main_stat(defs.progress.gym_device("punching_bag")), DefsProgress.STAT_SPD
	)


## Warte-Training ist weg: Ohne Ergebnis gibt das Gerät keine XP und kostet keine SP.
func test_standing_at_device_gives_nothing() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	var before_xp: PackedFloat64Array = p.xp.duplicate()
	var sp0: int = Character.sp_milli(defs, p, Character.mods(defs, s.state, p))
	assert_true(s.apply(GameCommand.gym("bench", true)).ok)
	for _t: int in 600:
		s.advance(Simulation.TICK_DT)
	assert_eq(p.gym, "bench", "60 s am Gerät, nie erschöpft")
	assert_eq(p.xp, before_xp, "keine XP ohne Minigame")
	assert_eq(Character.sp_milli(defs, p, Character.mods(defs, s.state, p)), sp0, "keine SP")


## Die Abnahme: an allen sechs Geräten eine Runde per Befehl, XP und Stufe steigen genau wie
## [method GymTraining.round_gain].
func test_every_device_result_by_formula() -> void:
	for id: String in DEVICES:
		var s: GameSession = _session()
		var p: PlayerState = s.state.host()
		p.xp = PackedFloat64Array([250.0, 120.0, 90.0])
		var g: DefsProgress.GymDef = defs.progress.gym_device(id)
		var grades: PackedInt32Array = _perfect(10)
		var rate: float = GymTraining.rating_for(defs.progress.gym_game, g, grades)
		var before: PackedFloat64Array = p.xp.duplicate()
		var want: PackedFloat64Array = GymTraining.round_gain(
			defs, g, p, Character.mods(defs, s.state, p), rate
		)
		assert_false(s.apply(GameCommand.gym_result(id, grades)).ok, "%s: nicht am Gerät" % id)
		assert_eq(p.xp, before, "%s: abgelehnt ohne Gerät" % id)
		assert_true(s.apply(GameCommand.gym(id, true)).ok, "%s: Befehl gym" % id)
		var r: CommandResult = s.apply(GameCommand.gym_result(id, grades))
		assert_true(r.ok, "%s: Befehl gym_result" % id)
		var got: float = r.data["rating"]
		assert_almost_eq(got, rate, 1e-9)
		for i: int in DefsProgress.STAT_COUNT:
			assert_almost_eq(p.xp[i] - before[i], want[i], 1e-9, "%s: XP %d" % [id, i])
		var ms: int = GymTraining.main_stat(g)
		assert_gt(p.xp[ms], before[ms], "%s: Hauptwert steigt" % id)
		assert_eq(p.gym, id, "%s: nach der Runde noch am Gerät" % id)
		assert_true(s.apply(GameCommand.gym(id, false)).ok, "%s: Gerät verlassen" % id)


func test_rounds_are_unlimited_and_free() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	assert_true(s.apply(GameCommand.gym("bench", true)).ok)
	var sp0: int = p.sp
	var last: float = p.xp[0]
	for _i: int in 30:
		assert_true(s.apply(GameCommand.gym_result("bench", _perfect(10))).ok)
		assert_gt(p.xp[0], last, "jede Runde bringt XP")
		last = p.xp[0]
	assert_eq(p.sp, sp0, "keine SP-Kosten")
	assert_false(p.exhausted)


func test_exhausted_player_may_train() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	p.exhausted = true
	assert_true(s.apply(GameCommand.gym("bench", true)).ok, "Erschöpfung sperrt das Gym nicht mehr")


func test_bad_result_commands() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.gym("bench", true)).ok)
	var cmd: Dictionary = GameCommand.gym_result("bench", _perfect(3))
	cmd["args"]["grades"] = [2, 2]
	assert_false(s.apply(cmd).ok, "Text nötig (Befehlsargumente sind keine Listen)")
	assert_false(s.apply(GameCommand.gym_result("unbekannt", _perfect(3))).ok, "Gerät unbekannt")
	var before: float = s.state.host().xp[0]
	var weird: Dictionary = GameCommand.gym_result("bench", _perfect(2))
	weird["args"]["grades"] = "79x-2"
	var r: CommandResult = s.apply(weird)
	assert_true(r.ok, "Unsinn zählt als Fehlschlag, nicht als Fehler")
	assert_gt(s.state.host().xp[0], before, "auch eine schlechte Runde gibt XP")
	var empty: Dictionary = GameCommand.gym_result("bench", PackedInt32Array())
	assert_true(s.apply(empty).ok, "leere Runde ist gültig und gibt wenig")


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
	var low: PackedFloat64Array = GymTraining.round_gain(defs, g, p, m, 0.5)
	p.xp[0] = Character.xp_for_level(cd, cd.gym_plateau_level) + 1.0
	var high: PackedFloat64Array = GymTraining.round_gain(defs, g, p, m, 0.5)
	assert_almost_eq(high[0], low[0] * cd.gym_plateau_mult, 1e-6, "Plateau: halbe Gym-XP")


func test_personal_trainer_and_watch_multiply() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	var g: DefsProgress.GymDef = defs.progress.gym_device("bench")
	var m: Character.Mods = Character.mods(defs, s.state, p)
	var base: float = GymTraining.round_gain(defs, g, p, m, 0.5)[0]
	m.values[DefsProgress.FX_GYM_XP_MULT] = 2.0
	assert_almost_eq(GymTraining.round_gain(defs, g, p, m, 0.5)[0], base * 2.0, 1e-9)


func test_mid_round_is_about_one_old_set() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	var g: DefsProgress.GymDef = defs.progress.gym_device("bench")
	var m: Character.Mods = Character.mods(defs, s.state, p)
	var mid: float = GymTraining.round_gain(defs, g, p, m, GymGameDef.MID_RATING)[0]
	assert_almost_eq(mid, g.xp[0] * 30.0, 1e-6, "mittlere Runde = ein 30-s-Satz Kraft-XP")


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
	assert_eq(pr.action, Interaction.Action.GYM_USE, "erschöpft: Gym geht trotzdem")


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
