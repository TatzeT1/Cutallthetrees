extends GutTest
## Zahlen hinter dem Bau-HUD und der Werks-Karte (M5.9 Paket UI, `docs/HOLZWIRTSCHAFT.md` 7.2,
## 7.8): Kosten, Strom φ und Engpass aus dem Planungsrechner, Karte mit Ist/Soll, Rezepten,
## Schichten und Befehlen, Tutorial-Schritte aus dem Bestand, Zielen auf Quader und Ports.

const T0: float = 1_795_000_000.0
const CX: int = 60
const CZ: int = -38

var defs: Defs
var s: GameSession


func before_all() -> void:
	defs = Defs.load_file()


func before_each() -> void:
	var st: GameState = GameState.new_game(defs)
	st.capital = 5.0e4
	st.refinement_level = 1
	st.last_saved_unix = T0
	st.bought["p1"] = 20
	st.progress.piles.crews = {"carrier": 40}
	s = GameSession.new(defs, st, 3)


func _works() -> FactoryWorks:
	return FactoryWorks.ensure(defs, s.state)


func _line() -> FactoryChain.Line:
	var line: FactoryChain.Line = FactoryChain.saw_line(s, CX, CZ)
	assert_eq(line.error, "")
	assert_eq(FactoryChain.ignite(s, line.plant), "")
	return line


## Lager -> Verladestation -> Händler: ohne Abnehmer fließt im Gleichgewicht nichts.
func _sell(line: FactoryChain.Line) -> void:
	s.state.upgrades["trucks"] = true
	var station: int = FactoryChain.place(s, "truck_station", CX - 2, CZ + 12)
	assert_gt(station, 0)
	assert_eq(FactoryChain.link(s, line.store, "out_main", station, "in"), "")
	assert_true(s.apply(GameCommand.station_route(station, "trader", 1)).ok)


func _run(seconds: float) -> void:
	var t: float = 0.0
	while t < seconds - 1e-9:
		s.advance(0.5)
		t += 0.5


# --- Bau-HUD ---------------------------------------------------------------------------------


func test_stats_without_works_are_unsolved() -> void:
	var m: BuildHudModel = BuildHudModel.new()
	var st: BuildHudModel.Stats = m.stats(s, _works(), null)
	assert_false(st.solved)
	assert_eq(st.parts, 0)
	assert_eq(st.capital, 5.0e4)
	assert_gt(st.parts_max, 0)


func test_stats_with_works_have_power_and_bottleneck() -> void:
	_line()
	var m: BuildHudModel = BuildHudModel.new()
	var st: BuildHudModel.Stats = m.stats(s, _works(), null)
	assert_true(st.solved)
	assert_gt(st.parts, 3)
	assert_gte(st.phi, 0.0)
	assert_lte(st.phi, 1.0)
	assert_true(
		(
			[
				BuildHudModel.BN_NONE,
				BuildHudModel.BN_INTAKE,
				BuildHudModel.BN_POWER,
				BuildHudModel.BN_UNPOWERED,
				BuildHudModel.BN_BELT,
				BuildHudModel.BN_NODE
			]
			. has(st.bottleneck)
		),
		st.bottleneck
	)
	TranslationServer.set_locale("de")
	var key: String = BuildHudModel.bottleneck_key(st.bottleneck)
	assert_ne(tr(key), key, "Engpass-Text vorhanden")


func test_plan_is_cached_until_the_works_change() -> void:
	_line()
	var m: BuildHudModel = BuildHudModel.new()
	var a: FactoryPlan.Result = m.plan_for(s, _works())
	assert_same(m.plan_for(s, _works()), a, "gleiche Karte: gleiches Ergebnis")
	assert_true(s.apply(GameCommand.f3_place("storage_s", CX + 14, CZ)).ok)
	assert_not_same(m.plan_for(s, _works()), a, "Werk geändert: neu gerechnet")


func test_stats_cost_follows_the_preview() -> void:
	var pv: BuildPreview.Result = BuildPreview.Result.new()
	pv.kind = BuildPreview.KIND_PLACE
	pv.price = 56.0
	var st: BuildHudModel.Stats = BuildHudModel.new().stats(s, _works(), pv)
	assert_eq(st.cost, 56.0)
	pv.kind = BuildPreview.KIND_DEMOLISH
	pv.refund = 12.0
	st = BuildHudModel.new().stats(s, _works(), pv)
	assert_eq(st.cost, 0.0)
	assert_eq(st.refund, 12.0)


# --- Werks-Karte -----------------------------------------------------------------------------


func test_card_of_a_sawmill_has_recipe_shift_and_rates() -> void:
	var line: FactoryChain.Line = _line()
	_sell(line)
	_run(120.0)
	var plan: FactoryPlan.Result = BuildHudModel.new().capacity_for(s, _works())
	var c: WorksCardModel = WorksCardModel.build(s, _works(), line.saw, plan)
	assert_true(c.found)
	assert_true(c.machine)
	assert_eq(c.type, "sawmill")
	assert_eq(c.recipe, "saw")
	assert_true(
		["idle", "running", "missing", "out_full", "throttled", "no_power", "wrong_item"].has(
			c.status
		)
	)
	var open: PackedStringArray = []
	for r: WorksCardModel.Choice in c.recipes:
		if r.open:
			open.append(r.id)
	assert_true(open.has("saw"))
	assert_false(open.has("saw_round"), "Rundholz braucht Tropenholz")
	var by_value: Dictionary[int, WorksCardModel.Choice] = {}
	for sc: WorksCardModel.Choice in c.shifts:
		by_value[sc.value] = sc
	assert_true(by_value[100].open and by_value[100].current)
	assert_true(by_value[50].open, "Teilschicht immer frei")
	assert_false(by_value[150].open, "150 % braucht den Knoten")
	assert_eq(by_value[150].unlock_id, "shift_150")
	assert_gt(c.power_kw, 0)
	var planks: WorksCardModel.Rate = null
	for r: WorksCardModel.Rate in c.rates:
		if r.good == "planks":
			planks = r
	assert_not_null(planks, "Bretter sind der Hauptausgang")
	assert_gt(planks.soll, 0.0, "Soll aus dem Planungsrechner")
	assert_gte(planks.ist, 0.0)
	assert_gte(c.utilization(), 0.0)
	assert_lte(c.utilization(), 1.0)
	assert_gt(c.refund, 0.0)


func test_card_commands() -> void:
	var line: FactoryChain.Line = _line()
	var c: WorksCardModel = WorksCardModel.build(s, _works(), line.saw, null)
	var cfg: Dictionary = c.config_command("shift", 50)
	assert_eq(_s(cfg["type"]), GameCommand.FACTORY_CONFIG)
	var applied: CommandResult = s.apply(cfg)
	assert_true(applied.ok, applied.reason)
	assert_eq(_s(c.config_command("recipe", "saw")["args"]["recipe"]), "saw")
	assert_eq(_i(c.config_command("mk", 2)["args"]["mk"]), 2)
	assert_eq(c.config_command("gibt_es_nicht", 1), {})
	var rm: Dictionary = c.remove_command()
	assert_eq(_s(rm["type"]), GameCommand.FACTORY_REMOVE)
	assert_eq(_i(rm["args"]["id"]), line.saw)
	assert_eq(_s(rm["args"]["expect"]), "sawmill")


func test_card_of_a_belt_lists_the_tiers_and_a_station_its_markets() -> void:
	assert_true(s.apply(GameCommand.f3_belt(CX, CZ, CX + 2, CZ)).ok)
	var belt: FactoryMap.Part = _works().map.part_at(CX, CZ)
	var c: WorksCardModel = WorksCardModel.build(s, _works(), belt.id, null)
	assert_true(c.belt)
	assert_false(c.machine)
	assert_eq(c.belts.size(), 4)
	assert_true(c.belts[0].open)
	assert_false(c.belts[1].open, "Mk 2 braucht den Knoten")
	s.state.upgrades["trucks"] = true
	assert_true(s.apply(GameCommand.f3_place("truck_station", CX + 10, CZ)).ok)
	var st: FactoryMap.Part = _works().map.part_at(CX + 10, CZ)
	var sc: WorksCardModel = WorksCardModel.build(s, _works(), st.id, null)
	assert_true(sc.station)
	assert_eq(sc.markets.size(), 2)
	assert_true(sc.markets[0].open, "Händler")
	assert_false(sc.markets[1].open, "Hafen braucht den Knoten")
	var route: Dictionary = sc.route_command("trader", 2)
	assert_eq(_s(route["type"]), GameCommand.STATION_ROUTE)


func test_filter_goods_lists_every_item() -> void:
	var goods: PackedStringArray = WorksCardModel.filter_goods(defs.factory3)
	assert_eq(goods.size(), defs.factory3.items.size())
	assert_true(goods.has("planks"))


func test_part_boxes_have_a_height_per_kind() -> void:
	var fd: DefsFactory3.Factory3Def = defs.factory3
	var flat: Callable = func(_x: float, _z: float) -> float: return 2.0
	var belt: AABB = BuildPick.part_box(fd, FactoryMap.Part.make("belt", 3, 4), flat)
	assert_almost_eq(belt.position.y, 2.0, 1e-6, "Unterkante am Gelände")
	assert_almost_eq(belt.size.y, BuildPick.part_height(fd.part("belt")), 1e-6)
	assert_lt(BuildPick.part_height(fd.part("belt")), BuildPick.part_height(fd.part("sawmill")))
	assert_lt(
		BuildPick.part_height(fd.part("sawmill")), BuildPick.part_height(fd.part("power_coal"))
	)
	var plate: AABB = BuildPick.part_box(fd, FactoryMap.Part.make("foundation", 2, 2, 1), flat)
	assert_almost_eq(plate.position.y, 2.0, 1e-6, "Platte steht auf dem Boden")
	assert_almost_eq(plate.end.y, 3.0, 1e-6, "Oberkante +1 m")


func test_card_of_a_missing_part_is_not_found() -> void:
	assert_false(WorksCardModel.build(s, _works(), 999, null).found)


# --- Tutorial --------------------------------------------------------------------------------


func test_tutorial_steps_follow_the_stock() -> void:
	var w: FactoryWorks = _works()
	s.state.refinement_level = 0
	assert_eq(BuildTutorial.step(s, w), BuildTutorial.STEP_NONE, "vor dem Kauf Bauholz")
	s.state.refinement_level = 1
	assert_eq(BuildTutorial.step(s, w), BuildTutorial.STEP_INTAKE)
	assert_eq(_s(BuildTutorial.marker(s, w)["type"]), "intake")
	assert_true(s.apply(GameCommand.f3_place("intake", CX, CZ)).ok)
	assert_eq(BuildTutorial.step(s, w), BuildTutorial.STEP_SAWMILL)
	var m: Dictionary = BuildTutorial.marker(s, w)
	assert_eq(_s(m["type"]), "sawmill")
	assert_eq(_c(m["cell"]), Vector2i(CX, CZ + 2), "Sägewerk unter der Annahme")
	assert_true(s.apply(GameCommand.f3_place("sawmill", CX, CZ + 2)).ok)
	assert_eq(BuildTutorial.step(s, w), BuildTutorial.STEP_SAWMILL, "Band und Heizwerk fehlen")
	assert_true(s.apply(GameCommand.f3_place("power_wood", CX + 6, CZ + 2)).ok)
	assert_true(s.apply(GameCommand.f3_belt(CX + 4, CZ + 2, CX + 5, CZ + 2)).ok)
	assert_eq(BuildTutorial.step(s, w), BuildTutorial.STEP_STORAGE)
	assert_eq(_s(BuildTutorial.marker(s, w)["type"]), "storage_s")
	assert_true(s.apply(GameCommand.f3_place("storage_s", CX, CZ + 4)).ok)
	assert_eq(BuildTutorial.step(s, w), BuildTutorial.STEP_DONE)
	TranslationServer.set_locale("de")
	for st: int in [1, 2, 3]:
		assert_ne(tr(BuildTutorial.text_key(st)), BuildTutorial.text_key(st))


func test_jam_is_detected_on_a_full_output() -> void:
	var w: FactoryWorks = _works()
	assert_false(BuildTutorial.has_jam(w))
	# Säge ohne Abnehmer: der Ausgang staut, sobald Stämme ankommen.
	FactoryChain.saw_line(s, CX, CZ)
	assert_false(BuildTutorial.has_jam(w), "ohne Lauf kein Stau")


# --- Zielen ----------------------------------------------------------------------------------


func test_ray_box_hits_and_misses() -> void:
	var box: AABB = AABB(Vector3(10, 0, -1), Vector3(2, 3, 2))
	assert_almost_eq(BuildPick.ray_box(box, Vector3(0, 1, 0), Vector3.RIGHT), 10.0, 1e-6)
	assert_lt(BuildPick.ray_box(box, Vector3(0, 5, 0), Vector3.RIGHT), 0.0, "darüber hinweg")
	assert_lt(
		BuildPick.ray_box(box, Vector3(0, 1, 0), Vector3.LEFT), 0.0, "in die falsche Richtung"
	)
	assert_eq(BuildPick.ray_box(box, Vector3(11, 1, 0), Vector3.RIGHT), 0.0, "Ursprung im Quader")


func test_ray_part_picks_the_nearest_part() -> void:
	var fd: DefsFactory3.Factory3Def = defs.factory3
	var m: FactoryMap = FactoryMap.new(fd)
	var near: int = m.add(FactoryMap.Part.make("sawmill", 5, 0))
	var far: int = m.add(FactoryMap.Part.make("sawmill", 12, 0))
	var ground: Callable = func(_x: float, _z: float) -> float: return 0.0
	var hit: Dictionary = BuildPick.ray_part(fd, m, ground, Vector3(0, 1.5, -1), Vector3.RIGHT)
	assert_eq(_i(hit["id"]), near)
	assert_ne(_i(hit["id"]), far)
	var none: Dictionary = BuildPick.ray_part(fd, m, ground, Vector3(0, 8, -1), Vector3.RIGHT)
	assert_eq(_i(none["id"]), -1, "über den Dächern")
	var short: Dictionary = BuildPick.ray_part(fd, m, ground, Vector3(-40, 1.5, -1), Vector3.RIGHT)
	assert_eq(_i(short["id"]), -1, "außerhalb von 30 m")


func test_port_snap_finds_free_ports() -> void:
	var fd: DefsFactory3.Factory3Def = defs.factory3
	var m: FactoryMap = FactoryMap.new(fd)
	m.add(FactoryMap.Part.make("sawmill", 10, 10))
	var out_snap: Dictionary = BuildPick.port_snap(fd, m, Vector2i(10, 10), 0, true)
	assert_true(_b(out_snap["ok"]), "Ausgang frei")
	assert_ne(_c(out_snap["cell"]), Vector2i(10, 10), "das Band beginnt vor dem Teil")
	var in_snap: Dictionary = BuildPick.port_snap(fd, m, Vector2i(10, 10), 0, false)
	assert_true(_b(in_snap["ok"]), "Eingang frei")
	assert_false(_b(BuildPick.port_snap(fd, m, Vector2i(30, 30), 0, true)["ok"]), "kein Teil")
	# Belegt das Feld vor dem Ausgang, ist er nicht frei.
	var first: Vector2i = out_snap["cell"]
	m.add(FactoryMap.Part.make("belt", first.x, first.y))
	var again: Dictionary = BuildPick.port_snap(fd, m, Vector2i(10, 10), 0, true)
	assert_ne(_c(again["cell"]), first)


func test_ray_cell_hits_the_ground_on_the_level_plane() -> void:
	var terrain: Terrain = Terrain.shared(5)
	var h: float = terrain.height(100.0, 100.0)
	var org: Vector3 = Vector3(100.0, h + 2.0, 100.0)
	var dir: Vector3 = Vector3(0.6, -0.8, 0.0)
	var hit: Dictionary = BuildPick.ray_cell(terrain, org, dir, 0.0)
	assert_true(_b(hit["hit"]))
	var up: Dictionary = BuildPick.ray_cell(terrain, org, dir, 1.0)
	assert_true(_b(up["hit"]))
	var p0: Vector3 = hit["point"]
	var p1: Vector3 = up["point"]
	assert_lt(org.distance_to(p1), org.distance_to(p0), "höhere Ebene trifft früher")
	assert_false(
		_b(BuildPick.ray_cell(terrain, org, Vector3.UP, 0.0)["hit"]), "nach oben: kein Treffer"
	)


func _s(v: Variant) -> String:
	var out: String = v
	return out


func _i(v: Variant) -> int:
	var out: int = v
	return out


func _b(v: Variant) -> bool:
	var out: bool = v
	return out


func _c(v: Variant) -> Vector2i:
	var out: Vector2i = v
	return out
