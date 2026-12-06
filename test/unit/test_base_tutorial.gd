extends GutTest
## Einstiegs-Aufgabenliste in der Basis (Paket B15): Schritte aus Tatsachen des Spielstands.

const SAW_AT: Vector2i = Vector2i(5, -14)
const SAW_STATION: String = "saw_bench"
const HATCH_AT: Vector2i = Vector2i(9, -14)

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()
	defs.base.enforce_rooms = true


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e9
	st.refinement_level = 1
	return GameSession.new(defs, st, 7)


func test_new_game_starts_at_step_one() -> void:
	var r: BaseTutorial.Result = BaseTutorial.evaluate(_session())
	assert_eq(r.current, BaseTutorial.Step.TRAVEL)
	assert_eq(r.count_done(), 0)
	assert_false(r.is_done())


func test_world_visit_then_felling_then_home() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	me.loc = PlayerState.world_loc(DefsWorlds.DEFAULT_ID)
	assert_eq(BaseTutorial.evaluate(s).current, BaseTutorial.Step.FELL)
	me.felled = 1.0
	assert_eq(BaseTutorial.evaluate(s).current, BaseTutorial.Step.INTAKE)
	s.state.total_earned = 3.0
	assert_eq(BaseTutorial.evaluate(s).current, BaseTutorial.Step.HOME)
	me.loc = PlayerState.LOC_BASE
	assert_eq(BaseTutorial.evaluate(s).current, BaseTutorial.Step.CHUTE)
	me.logs = PackedInt32Array([HandLogs.code(1, false)])
	assert_eq(BaseTutorial.evaluate(s).current, BaseTutorial.Step.SAW)


func test_stations_and_refit_finish_the_list() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	me.felled = 1.0
	s.state.total_earned = 3.0
	assert_true(s.apply(GameCommand.station_place("saw_bench", SAW_AT.x, SAW_AT.y)).ok)
	# Gekauft allein zählt nicht (Schacht-Fix): ein Arbeitsgang muss gelaufen sein.
	((s.state.base.hand["st"] as Dictionary)[SAW_STATION] as Dictionary)["n"] = 1
	var r: BaseTutorial.Result = BaseTutorial.evaluate(s)
	assert_eq(r.current, BaseTutorial.Step.HATCH, "Sägebock zieht Schacht und Heimkehr nach")
	assert_true(r.done[BaseTutorial.Step.CHUTE])
	assert_true(s.apply(GameCommand.station_place("sell_hatch", HATCH_AT.x, HATCH_AT.y)).ok)
	assert_eq(BaseTutorial.evaluate(s).current, BaseTutorial.Step.REFIT)


func test_every_step_has_text_keys() -> void:
	TranslationServer.set_locale("de")
	for i: int in BaseTutorial.STEP_COUNT:
		assert_ne(tr(BaseTutorial.step_key(i)), BaseTutorial.step_key(i))
		assert_ne(tr(BaseTutorial.how_key(i)), BaseTutorial.how_key(i))
