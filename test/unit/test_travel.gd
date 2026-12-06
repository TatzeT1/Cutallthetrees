extends GutTest
## Ort je Spieler und Befehl `travel` (Paket B2, `docs/PLAN_BASIS.md` 4.6), Simulation aller
## Orte: Basis und Welt laufen weiter, egal wo die Spieler stehen; zwei Spieler an zwei Orten
## sind deterministisch (gleiche Befehle = gleicher Digest, auch über Speichern und Laden).

const OpenDefs := preload("res://test/helpers/open_defs.gd")
const RUSTY_AXE: int = 7
const SECOND: String = "p-zwei"

var defs: Defs


func before_all() -> void:
	defs = OpenDefs.load_open()


func _session(p_seed: int = 77) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	st.tool_level = RUSTY_AXE
	st.bought = {"p1": 20, "p2": 4}
	return GameSession.new(defs, st, p_seed)


func _as(cmd: Dictionary, pid: String) -> Dictionary:
	cmd["player"] = pid
	return cmd


func _wire(cmd: Dictionary) -> Dictionary:
	var back: Variant = JSON.parse_string(JSON.stringify(cmd))
	var d: Dictionary = back
	return d


func _run(s: GameSession, seconds: float) -> void:
	var left: float = seconds
	while left > 0.0:
		s.advance(1.0)
		left -= 1.0


# --- Befehl ---------------------------------------------------------------------------------


func test_travel_sets_the_place_and_remembers_the_body() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	assert_eq(p.loc, PlayerState.LOC_BASE)
	assert_true(p.in_base())
	assert_eq(p.world_id(), "")
	assert_true(s.apply(GameCommand.teleport(3.0, 4.0, 0.5)).ok)
	var r: CommandResult = s.apply(GameCommand.travel("amazon"))
	assert_true(r.ok, r.reason)
	assert_eq(p.loc, "world:amazon")
	assert_eq(p.world_id(), "amazon")
	var from_loc: String = r.data["from"]
	var to_loc: String = r.data["to"]
	assert_eq(from_loc, "base")
	assert_eq(to_loc, "world:amazon")
	assert_eq(p.base_pos, PackedFloat64Array([3.0, 4.0, 0.5]), "Lage in der Basis gemerkt")
	var pad: Vector2 = s.defs.tube.arrival_at
	assert_eq([p.x, p.z], [pad.x, pad.y], "Ankunft am Landepad")
	assert_true(s.apply(GameCommand.teleport(100.0, -50.0, 1.0)).ok)
	assert_true(s.apply(GameCommand.travel("base")).ok)
	assert_eq([p.x, p.z, p.yaw], [3.0, 4.0, 0.5], "Basis-Lage wiederhergestellt")
	assert_eq(p.world_pos["amazon"], PackedFloat64Array([100.0, -50.0, 1.0]))
	assert_true(s.apply(GameCommand.travel("amazon")).ok)
	assert_eq([p.x, p.z], [pad.x, pad.y], "der Weg in die Welt endet immer am Landepad")


func test_travel_event_and_rejections() -> void:
	var s: GameSession = _session()
	var r: CommandResult = s.apply(GameCommand.travel("amazon"))
	var found: bool = false
	for e: Dictionary in r.events:
		if GameEvent.type_of(e) == GameEvent.TRAVELLED:
			found = true
			var to_loc: String = e["to"]
			var who: String = e["player"]
			assert_eq(to_loc, "world:amazon")
			assert_eq(who, s.state.host_player)
	assert_true(found, "Ereignis travelled")
	assert_eq(s.apply(GameCommand.travel("amazon")).reason, TravelCommand.SAME_PLACE)
	assert_eq(s.apply(GameCommand.travel("winter")).reason, TravelCommand.UNKNOWN_DEST, "gesperrt")
	assert_eq(s.apply(GameCommand.travel("gibtsnicht")).reason, TravelCommand.UNKNOWN_DEST)
	assert_eq(s.state.host().loc, "world:amazon", "abgelehnt: Ort unverändert")
	var bad: Dictionary = GameCommand.travel("x y!")
	assert_eq(GameCommand.check(bad), "bad_dest")
	assert_eq(s.apply(bad).reason, CommandResult.BAD_COMMAND)
	assert_eq(GameCommand.check(GameCommand.make(GameCommand.TRAVEL)), "bad_dest", "ohne Ziel")
	assert_eq(GameCommand.check(_wire(GameCommand.travel("base"))), "")


func test_carried_logs_do_not_travel() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	p.logs = PackedInt32Array([1])
	assert_eq(s.apply(GameCommand.travel("amazon")).reason, TravelCommand.CARRYING)
	assert_true(p.in_base())
	p.logs = PackedInt32Array()
	p.goods = {"planks": [2, 10.0]}
	assert_eq(s.apply(GameCommand.travel("amazon")).reason, TravelCommand.CARRYING)
	p.goods = {}
	assert_true(s.apply(GameCommand.travel("amazon")).ok)


func test_a_seated_vehicle_parks_where_it_stands() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	s.state.fleet_owned = PackedStringArray(["pickup"])
	Fleet.ensure_instances(defs, s.state)
	var inst: VehicleInstance = Fleet.instance_of(s.state, p.id, "pickup")
	inst.set_pose(10.0, 20.0, 0.0)
	inst.occupant = p.id
	p.vehicle = inst.id
	assert_true(s.apply(GameCommand.travel("amazon")).ok)
	assert_eq(p.vehicle, "")
	assert_eq(inst.occupant, "")
	assert_almost_eq(inst.x, 10.0, 1e-3, "Fahrzeug bleibt stehen")


func test_place_survives_save_and_load() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.teleport(7.0, 8.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.travel("amazon")).ok)
	assert_true(s.apply(GameCommand.teleport(1.0, 2.0, 0.0)).ok)
	var back: GameState = SaveCodec.deserialize(SaveCodec.serialize(s.state, 1.0e9), defs).state
	assert_eq(back.host().loc, "world:amazon")
	assert_eq(back.host().base_pos, PackedFloat64Array([7.0, 8.0, 0.0]))
	assert_eq(back.digest(), s.state.digest())


# --- Zwei Spieler an zwei Orten -------------------------------------------------------------


func _two_player_script() -> Array[Dictionary]:
	var list: Array[Dictionary] = [
		_as(GameCommand.join("Zwei"), SECOND),
		_as(GameCommand.travel("amazon"), SECOND),
		_as(GameCommand.teleport(40.0, 10.0, 0.0), SECOND),
		GameCommand.teleport(2.0, 2.0, 0.0),
		GameCommand.shop_buy("strap"),
		_as(GameCommand.click(), SECOND),
		_as(GameCommand.travel("base"), SECOND),
		GameCommand.travel("amazon"),
		_as(GameCommand.map_mark("cut", 12.0, -5.0), SECOND),
	]
	return list


func _play(s: GameSession, list: Array[Dictionary], wire: bool) -> void:
	for i: int in list.size():
		var cmd: Dictionary = list[i].duplicate(true)
		cmd["seq"] = i + 1
		s.apply(_wire(cmd) if wire else cmd)
		s.advance(2.0)


func test_two_players_at_two_places_are_deterministic() -> void:
	var a: GameSession = _session()
	var b: GameSession = _session()
	_play(a, _two_player_script(), false)
	_play(b, _two_player_script(), true)
	assert_eq(a.state.digest(), b.state.digest(), "gleiche Befehle, gleicher Digest")
	assert_eq(a.state.player(SECOND).loc, PlayerState.LOC_BASE)
	assert_eq(a.state.host().loc, "world:amazon")
	assert_ne(a.state.player(SECOND).loc, a.state.host().loc, "wirklich zwei Orte")


func test_two_places_round_trip_through_a_save_midway() -> void:
	var list: Array[Dictionary] = _two_player_script()
	var a: GameSession = _session()
	_play(a, list.slice(0, 5), false)
	var saved: GameState = SaveCodec.deserialize(SaveCodec.serialize(a.state, 1.0e9), defs).state
	assert_eq(saved.digest(), a.state.digest(), "Rundlauf mitten im Lauf")
	var b: GameSession = GameSession.new(defs, saved, 77)
	for i: int in range(5, list.size()):
		var cmd: Dictionary = list[i].duplicate(true)
		cmd["seq"] = i + 1
		a.apply(cmd)
		a.advance(2.0)
		b.apply(_wire(cmd))
		b.advance(2.0)
	assert_eq(b.state.digest(), a.state.digest(), "Weiterspielen nach dem Laden: gleicher Digest")


# --- Der Kern simuliert alle Orte -----------------------------------------------------------


func test_world_and_base_keep_running_wherever_players_stand() -> void:
	var in_base: GameSession = _session()
	var in_world: GameSession = _session()
	assert_true(in_world.apply(GameCommand.travel("amazon")).ok)
	_run(in_base, 60.0)
	_run(in_world, 60.0)
	assert_gt(in_base.state.felled, 0.0, "die Crews fällen, obwohl alle in der Basis stehen")
	assert_eq(in_base.state.felled, in_world.state.felled, "unabhängig vom Ort")
	assert_eq(in_base.state.capital, in_world.state.capital)
	assert_eq(in_base.state.sim_tick, in_world.state.sim_tick)
	assert_eq(in_base.state.sim_tick, 600, "10-Hz-Takt, 60 s")


func test_base_works_tick_while_everybody_is_in_the_world() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.travel("amazon")).ok)
	var works: FactoryWorks = FactoryWorks.new(defs.factory3)
	s.state.works = works
	assert_same(s.state.base.works, works, "das Werk gehört der Basis")
	var t0: int = works.sim.tick_no
	_run(s, 10.0)
	assert_gt(s.state.sim_tick, 0)
	assert_eq(s.state.host().loc, "world:amazon")
	assert_eq(works.is_empty(), true, "leeres Werk: nichts zu simulieren, kein Absturz")
	assert_eq(works.sim.tick_no, t0, "ohne Bauteile steht die Item-Simulation still")


# --- Mehrere Welt-Läufe ---------------------------------------------------------------------


func _two_world_defs() -> Defs:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	var w: Dictionary = (raw["worlds"] as Array)[1]
	w["active"] = true
	w["scene"] = "res://scenes/main.tscn"
	w["terrain"] = "res://assets/terrain/map1/"
	var d: Defs = Defs.from_dict(raw)
	assert_true(d.is_valid(), str(d.errors))
	return d


func test_the_simulation_ticks_every_world_run() -> void:
	var two: Defs = _two_world_defs()
	var st: GameState = GameState.new_game(two)
	st.unlock_world(two, "winter")
	st.world_run("winter").bought = {"p1": 30}
	st.world_run("amazon").bought = {"p1": 10}
	var sim: Simulation = Simulation.new(two, 5)
	sim.tick(st, 60.0)
	assert_eq(st.active_world, "amazon", "die aktive Welt ist danach wieder die alte")
	var a: float = st.world_run("amazon").felled
	var w: float = st.world_run("winter").felled
	assert_gt(a, 0.0)
	assert_gt(w, a, "mehr Crews, mehr gefällt: der Nordwald lief im Hintergrund mit")
	assert_gt(st.world_run("winter").piles.backlog_st, 0.0, "Rückstand je Welt-Lauf")
	assert_eq(st.world_run("amazon").piles.backlog_st > 0.0, true)
	assert_ne(st.world_run("winter").piles, st.world_run("amazon").piles, "eigene Polter je Lauf")
	assert_same(st.progress.run, st.world_run("amazon"), "Durchreichen wieder auf dem Amazonas")


func test_background_world_ticking_is_deterministic_and_step_independent() -> void:
	var two: Defs = _two_world_defs()
	var make: Callable = func() -> GameState:
		var st: GameState = GameState.new_game(two)
		st.unlock_world(two, "winter")
		st.world_run("winter").bought = {"p1": 25, "p2": 2}
		st.world_run("amazon").bought = {"p1": 5}
		return st
	var a: GameState = make.call()
	var b: GameState = make.call()
	var sim_a: Simulation = Simulation.new(two, 5)
	var sim_b: Simulation = Simulation.new(two, 5)
	sim_a.tick(a, 30.0)
	for _i: int in 300:
		sim_b.tick(b, 0.1)
	assert_almost_eq(a.world_run("winter").felled, b.world_run("winter").felled, 1e-6 * 30.0 + 1e-6)
	assert_almost_eq(a.world_run("amazon").felled, b.world_run("amazon").felled, 1e-6 * 30.0 + 1e-6)
	var c: GameState = make.call()
	Simulation.new(two, 5).tick(c, 30.0)
	assert_eq(c.digest(), a.digest(), "gleicher Lauf, gleicher Digest")


func test_a_single_world_does_not_use_the_background_path() -> void:
	var st: GameState = GameState.new_game(defs)
	st.bought = {"p1": 10}
	var sim: Simulation = Simulation.new(defs, 5)
	sim.tick_background(st, 10.0)
	assert_eq(st.felled, 0.0, "ohne weitere Welt tut tick_background nichts")
	assert_eq(sim.target_of(st), defs.target_trees)
