extends GutTest
## PlantationHud: Zeile „Plantage: Bestand, reif in … min, Boden …“ samt Warnung (FORTSCHRITT 7.5).

var defs: Defs
var state: GameState
var f: DefsProgress.ForestryDef
var conc: Concession


func before_each() -> void:
	defs = Defs.load_file()
	state = GameState.new_game(defs)
	f = defs.progress.forestry
	conc = Concession.from_defs(defs)


func test_hidden_without_stock_or_staff() -> void:
	var l: PlantationHud.Line = PlantationHud.line(state, f, conc)
	assert_false(l.visible)
	var off: DefsProgress.ForestryDef = DefsProgress.ForestryDef.new()
	assert_false(PlantationHud.line(state, off, conc).visible, "ohne Forst-Daten")


func test_empty_with_staff_only() -> void:
	state.progress.plantation.staff = {"gardener": 3}
	var l: PlantationHud.Line = PlantationHud.line(state, f, conc)
	assert_true(l.visible)
	assert_eq(l.key, "HUD_PLANT_EMPTY")
	assert_eq(l.stock, 0)


func test_young_stock_shows_time_to_ripe_and_soil() -> void:
	var p: Plantation = state.progress.plantation
	for s: int in 100:
		p.plant(f, 0, 0, s, "hand", 0)
	state.sim_tick = 1200  # 2 min
	var l: PlantationHud.Line = PlantationHud.line(state, f, conc)
	assert_true(l.visible)
	assert_eq(l.key, "HUD_PLANT_LINE")
	assert_eq(l.stock, 100)
	assert_eq(l.ripe, 0)
	assert_almost_eq(l.ripe_in_s, f.growth_s[1] - 120.0, 1e-6)
	assert_eq(l.quality, 1.0)
	assert_false(l.warn)


func test_ripe_stock_switches_the_key() -> void:
	var p: Plantation = state.progress.plantation
	for s: int in 10:
		p.plant(f, 0, 0, s, "hand", 0)
	state.sim_tick = 100000
	var l: PlantationHud.Line = PlantationHud.line(state, f, conc)
	assert_eq(l.key, "HUD_PLANT_RIPE")
	assert_eq(l.ripe, 10)
	assert_eq(l.ripe_in_s, -1.0)


func test_warning_when_harvest_exceeds_planting() -> void:
	var p: Plantation = state.progress.plantation
	p.staff = {"gardener": 1, "harvest": 5}
	assert_true(PlantationHud.line(state, f, conc).warn)
	p.auto = true
	assert_false(PlantationHud.line(state, f, conc).warn, "Vollautomatik pflanzt nach")
	p.auto = false
	p.staff = {"gardener": 50, "harvest": 1}
	assert_false(PlantationHud.line(state, f, conc).warn)


func test_goal_share_and_soil_quality() -> void:
	var p: Plantation = state.progress.plantation
	for s: int in 50:
		p.plant(f, 0, 0, s, "hand", 0)
	p.lots[0][5] = 800
	state.felled = 1.0e9
	state.progress.plant_world = conc.raw_world(1.0e9) * 0.25
	state.sim_tick = 100
	var l: PlantationHud.Line = PlantationHud.line(state, f, conc)
	assert_almost_eq(l.quality, 0.8, 1e-9)
	assert_almost_eq(l.goal_share, 0.25, 1e-9)
