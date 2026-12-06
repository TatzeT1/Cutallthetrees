extends GutTest
## Stämme am Schacht der Basis (Fehlerbehebung „Schacht leer“): abgegebene Stämme sind am Schacht
## sichtbar und mit E nehmbar, auch wenn noch kein ganzes Los (12) zusammengekommen ist; die
## Einführung zählt „Schacht“ und „Sägebock“ nur mit echten Tatsachen.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()
	defs.base.enforce_rooms = true


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	st.refinement_level = 1
	st.felled = 22.0
	return GameSession.new(defs, st, 3)


func _chute(s: GameSession) -> int:
	return s.state.works.chute_ids()[0]


## Spieler in der Welt, trägt [param n] Stämme, gibt sie an der Haupt-Annahme ab, kehrt heim.
func _deliver_and_return(s: GameSession, n: int) -> void:
	var r: CommandResult = s.apply(GameCommand.travel("amazon"))
	assert_true(r.ok, r.reason)
	for _i: int in n:
		s.state.host().logs.append(HandLogs.code(0, false))
	r = s.apply(GameCommand.intake_hand_in(WorldIntakes.MAIN_ID))
	assert_true(r.ok, r.reason)
	assert_true(s.state.host().logs.is_empty())
	r = s.apply(GameCommand.travel(PlayerState.LOC_BASE))
	assert_true(r.ok, r.reason)


func _at_chute(s: GameSession) -> void:
	var c: Vector2 = s.state.works.part_center(_chute(s))
	s.state.host().x = c.x + 2.0
	s.state.host().z = c.y


func test_few_logs_wait_at_the_chute_not_in_a_hidden_lot() -> void:
	var s: GameSession = _session()
	_deliver_and_return(s, 3)
	s.advance(30.0)
	assert_eq(ChuteTake.stock(defs, s.state), 3, "drei Stämme liegen am Schacht")


func test_take_logs_from_the_chute_with_e() -> void:
	var s: GameSession = _session()
	_deliver_and_return(s, 3)
	_at_chute(s)
	var r: CommandResult = s.apply(GameCommand.factory_take(_chute(s), "log", 5))
	assert_true(r.ok, r.reason)
	assert_eq(s.state.host().logs.size(), 3)
	assert_eq(ChuteTake.stock(defs, s.state), 0)
	var again: CommandResult = s.apply(GameCommand.factory_take(_chute(s), "log", 5))
	assert_false(again.ok, "leer: nichts mehr")


func test_taken_logs_keep_their_value() -> void:
	var s: GameSession = _session()
	s.state.felled = 22.0
	var unit: float = s.concession().factor(s.state.felled)
	var want: float = HandLogs.value(s.concession(), HandLogs.code(0, false), unit, 1.0) * 3.0
	_deliver_and_return(s, 3)
	_at_chute(s)
	assert_true(s.apply(GameCommand.factory_take(_chute(s), "log", 3)).ok)
	var got: float = HandLogs.value_of(s.concession(), s.state.host().logs, unit, 1.0)
	assert_almost_eq(got, want, want * 0.02, "Wert bleibt (Rundung unter 2 %)")


func test_full_lots_in_the_chute_part_can_be_taken_too() -> void:
	var s: GameSession = _session()
	_deliver_and_return(s, 14)
	s.advance(60.0)
	assert_eq(ChuteTake.stock(defs, s.state), 14, "ein Los im Schacht, zwei Stämme in der Röhre")
	_at_chute(s)
	assert_true(s.apply(GameCommand.factory_take(_chute(s), "log", 4)).ok)
	# Die Trage fasst nur so viele Staemme, wie die Tragekapazitaet erlaubt (hier Stufe 0).
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	var cap: int = mini(4, HandLogCommands.capacity(defs, m, s.state, s.state.host()))
	assert_eq(s.state.host().logs.size(), cap)
	assert_eq(ChuteTake.stock(defs, s.state), 14 - cap)


func test_far_from_the_chute_nothing_is_taken() -> void:
	var s: GameSession = _session()
	_deliver_and_return(s, 2)
	s.state.host().x = 60.0
	s.state.host().z = -10.0
	var r: CommandResult = s.apply(GameCommand.factory_take(_chute(s), "log", 2))
	assert_false(r.ok)
	assert_eq(ChuteTake.stock(defs, s.state), 2)


func test_prompt_offers_take_near_and_status_when_empty() -> void:
	var s: GameSession = _session()
	_deliver_and_return(s, 2)
	_at_chute(s)
	var t: Interaction.Target = Interaction.Target.of(Interaction.Kind.WORKS_PART, 2.0)
	t.id = str(_chute(s))
	t.name_key = "PART_CHUTE_NAME"
	t.good = "log"
	var me: PlayerState = s.state.host()
	var pr: Interaction.Prompt = Interaction.resolve(defs, s.eco, s.concession(), s.state, me, t)
	assert_eq(pr.action, Interaction.Action.WORKS_TAKE)
	var cmd: Dictionary = Interaction.command(pr, t)
	var ctype: String = str(cmd.get("type", ""))
	assert_eq(ctype, GameCommand.FACTORY_TAKE)
	assert_true(s.apply(GameCommand.factory_take(_chute(s), "log", 5)).ok)
	pr = Interaction.resolve(defs, s.eco, s.concession(), s.state, me, t)
	assert_eq(pr.action, Interaction.Action.INFO)
	assert_eq(pr.status_key, "CHUTE_STATUS_EMPTY")


func test_tutorial_counts_chute_and_saw_only_with_real_facts() -> void:
	var s: GameSession = _session()
	_deliver_and_return(s, 3)
	var r: BaseTutorial.Result = BaseTutorial.evaluate(s)
	assert_true(r.done[BaseTutorial.Step.INTAKE])
	assert_true(r.done[BaseTutorial.Step.HOME])
	assert_eq(r.current, BaseTutorial.Step.CHUTE, "kein Stamm genommen: Schacht offen")
	assert_true(s.apply(GameCommand.station_place("saw_bench", 3, -9)).ok)
	r = BaseTutorial.evaluate(s)
	assert_false(r.done[BaseTutorial.Step.SAW], "Sägebock nur gekauft: noch nicht gesägt")
	_at_chute(s)
	assert_true(s.apply(GameCommand.factory_take(_chute(s), "log", 1)).ok)
	r = BaseTutorial.evaluate(s)
	assert_true(r.done[BaseTutorial.Step.CHUTE])
	assert_eq(r.current, BaseTutorial.Step.SAW)
