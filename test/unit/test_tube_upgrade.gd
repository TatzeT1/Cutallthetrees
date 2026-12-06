extends GutTest
## Röhren-Durchsatz I–V (`docs/PLAN_BASIS.md` 4.3): Daten, Befehl `tube_upgrade`, Wirkung auf den
## Durchsatz, Spielstand ohne Versionssprung, Anzeige-Daten, Kartentisch-Karte, Ringe am Rohr.

const OpenDefs := preload("res://test/helpers/open_defs.gd")
const T0: float = 1_795_000_000.0

var defs: Defs


func before_all() -> void:
	defs = OpenDefs.load_open()


func _session(capital: float = 1.0e9) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = capital
	st.refinement_level = 1
	st.last_saved_unix = T0
	return GameSession.new(defs, st, 5)


func test_defs_have_five_priced_tiers() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	assert_eq(defs.tube.rate_cost.size(), 5)
	assert_eq(defs.tube.levels(), 6)
	assert_eq(defs.tube.cost_of(0), -1.0)
	assert_eq(defs.tube.cost_of(1), defs.tube.rate_cost[0])
	assert_eq(defs.tube.cost_of(5), defs.tube.rate_cost[4])
	assert_eq(defs.tube.cost_of(6), -1.0)


func test_validator_rejects_too_many_or_falling_costs() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	var t: Dictionary = data["tube"]
	t["rate_cost"] = [1, 2, 3, 4, 5, 6]
	assert_false(Defs.from_dict(data).is_valid(), "zu viele Preise")
	t["rate_cost"] = [10, 5, 6, 7, 8]
	assert_false(Defs.from_dict(data).is_valid(), "fallende Preise")


func test_command_buys_steps_in_order_and_charges() -> void:
	var s: GameSession = _session()
	var cap: float = s.state.capital
	var r: CommandResult = s.apply(GameCommand.tube_upgrade())
	assert_true(r.ok, r.reason)
	assert_eq(s.state.base.tube.level, 1)
	assert_eq(s.state.capital, cap - defs.tube.rate_cost[0])
	assert_eq(r.data["level"] as int, 1)
	for i: int in 4:
		assert_true(s.apply(GameCommand.tube_upgrade()).ok)
	assert_eq(s.state.base.tube.level, 5)
	assert_eq(s.apply(GameCommand.tube_upgrade()).reason, TubeUpgrade.MAX_LEVEL)
	assert_eq(s.state.base.tube.level, 5)


func test_command_needs_money() -> void:
	var s: GameSession = _session(defs.tube.rate_cost[0] - 1.0)
	var cap: float = s.state.capital
	assert_eq(s.apply(GameCommand.tube_upgrade()).reason, TubeUpgrade.TOO_EXPENSIVE)
	assert_eq(s.state.capital, cap)
	assert_eq(s.state.base.tube.level, 0)


func test_command_passes_check_and_hash_changes() -> void:
	assert_eq(GameCommand.check(GameCommand.tube_upgrade()), "")
	var s: GameSession = _session()
	var before: String = s.state.digest()
	s.apply(GameCommand.tube_upgrade())
	assert_ne(s.state.digest(), before)


func test_tier_raises_throughput_and_buffer() -> void:
	var t: Tube = Tube.new()
	var per_min: Array[float] = []
	for lvl: int in defs.tube.levels():
		t.level = lvl
		per_min.append(defs.tube.rate_at(lvl))
	for i: int in range(1, per_min.size()):
		assert_gt(per_min[i], per_min[i - 1], "Stufe %d schneller" % i)
		assert_gt(defs.tube.buffer_at(i), defs.tube.buffer_at(i - 1))


func test_save_roundtrip_keeps_level_without_version_jump() -> void:
	var s: GameSession = _session()
	s.apply(GameCommand.tube_upgrade())
	s.apply(GameCommand.tube_upgrade())
	var d: Dictionary = s.state.base.tube.to_dict()
	assert_eq(d["rate_level"] as int, 2)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(d))
	assert_eq(Tube.from_dict(parsed).level, 2)


func test_info_reports_next_step() -> void:
	var s: GameSession = _session()
	var i: TubeUpgrade.Info = TubeUpgrade.info(defs, s.state)
	assert_eq(i.level, 0)
	assert_eq(i.max_level, 5)
	assert_false(i.maxed)
	assert_true(i.affordable)
	assert_eq(i.cost, defs.tube.rate_cost[0])
	assert_gt(i.next_stems_per_min, i.stems_per_min)
	s.state.base.tube.level = 5
	var m: TubeUpgrade.Info = TubeUpgrade.info(defs, s.state)
	assert_true(m.maxed)
	assert_eq(m.cost, -1.0)


func test_map_table_card_buys() -> void:
	var s: GameSession = _session()
	GameManager.session = s
	var done: Array[int] = [0]
	var card: Control = MapTableTube.build(s, func() -> void: done[0] += 1)
	add_child_autofree(card)
	var buy: Button = card.find_child("TubeBuy", true, false) as Button
	assert_not_null(buy)
	assert_false(buy.disabled)
	buy.pressed.emit()
	assert_eq(done[0], 1)
	assert_eq(s.state.base.tube.level, 1)
	s.state.base.tube.level = 5
	var full: Control = MapTableTube.build(s, Callable())
	add_child_autofree(full)
	assert_null(full.find_child("TubeBuy", true, false), "ausgebaut: kein Knopf")
	GameManager.session = null


func test_chute_view_shows_one_ring_per_tier() -> void:
	var v: BaseChuteView = BaseChuteView.new()
	add_child_autofree(v)
	v.set_level(3)
	assert_eq(v.get_child_count(), 0, "vor setup() wird nichts gebaut")
	v.setup(Vector3(2, 0, 2), 8.0)
	v.set_level(0)
	assert_eq(v.find_child("TubeGear", true, false).get_child_count(), 0)
	v.set_level(3)
	var gear: Node = v.find_child("TubeGear", true, false)
	assert_eq(gear.get_child_count(), 3 + 1, "3 Ringe plus 1 Pumpe")
	v.set_level(5)
	gear = v.find_child("TubeGear", true, false)
	assert_eq(gear.get_child_count(), 5 + 3 + 1, "5 Ringe, 3 Pumpen, 1 Leuchtring")
