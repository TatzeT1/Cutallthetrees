extends GutTest
## M5.8 B2 (`docs/FORTSCHRITT.md` 6.1, 6.4, 7.3, 7.4): Befehle `pile_take`, `pile_put`, `plant`,
## `strike_plant` ([LogCommands]), Pflanzplätze, Kahlflächen-Prüfung, Ernteertrag als Plantagen-
## Stamm und die Ticker-Merker der Migration.

## Rostige Axt (0,5 Bäume je Schlag): ein Baum fällt nach wenigen Schlägen.
const RUSTY_AXE: int = 7
## Pflanzplatz 0 im Chunk (0, 0): in der Start-Lichtung, ohne Urwaldbaum im Umkreis.
const CX: int = 0
const CZ: int = 0
const SLOT: int = 0

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1000.0
	st.tool_level = RUSTY_AXE
	var p: PlayerState = st.host()
	p.gear.append("shovel")
	p.inv["sapling"] = 5
	return GameSession.new(defs, st, 77)


func _forestry() -> DefsProgress.ForestryDef:
	return defs.progress.forestry


func _at_slot(s: GameSession, slot: int = SLOT) -> Vector2:
	var at: Vector2 = LogCommands.slot_pos(_forestry(), CX, CZ, slot)
	assert_true(s.apply(GameCommand.teleport(at.x, at.y, 0.0)).ok)
	return at


func _pile_of(s: GameSession, art: String) -> Array:
	for e: Array in s.state.progress.piles.hand_piles:
		if (e[3] as String) == art:
			return e
	return []


# --- Pflanzplätze ------------------------------------------------------------------------


func test_slot_pos_and_slot_at_roundtrip() -> void:
	var f: DefsProgress.ForestryDef = _forestry()
	for slot: int in [0, 14, 15, 112, 224]:
		var at: Vector2 = LogCommands.slot_pos(f, -2, 3, slot)
		assert_eq(LogCommands.slot_at(f, at.x, at.y), Vector3i(-2, 3, slot), "Platz %d" % slot)
	var a: Vector2 = LogCommands.slot_pos(f, 0, 0, 0)
	var b: Vector2 = LogCommands.slot_pos(f, 0, 0, 1)
	assert_almost_eq(b.x - a.x, f.grid_m, 1e-6, "Raster 4 m")
	assert_eq(LogCommands.slot_at(f, 0.05, 0.05).z, -1, "Rand des Chunks ohne Platz")
	assert_eq(LogCommands.slot_at(f, ForestCells.CHUNK_SIZE - 0.05, 10.0).z, -1)


func test_rot_key_is_exact_and_unique() -> void:
	assert_eq(LogCommands.rot_key(0, 0), LogCommands.ROT_OFFSET * LogCommands.ROT_SPAN + 1048576)
	assert_ne(LogCommands.rot_key(1, 2), LogCommands.rot_key(2, 1))
	assert_ne(LogCommands.rot_key(-5, 7), LogCommands.rot_key(5, 7))
	var k: int = LogCommands.rot_key(-3000, 4000)
	assert_eq(int(float(k)), k, "überlebt den Weg über JSON (Fließkomma)")


func test_plant_ticks_halved_by_bag() -> void:
	var f: DefsProgress.ForestryDef = _forestry()
	assert_eq(LogCommands.plant_ticks(f, false), 25, "2,5 s bei 10 Hz")
	assert_eq(LogCommands.plant_ticks(f, true), 13, "Pflanztasche: 1,25 s aufgerundet")


func test_nearest_pile_pos_size_and_reach() -> void:
	var s: GameSession = _session()
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	var piles: LogPiles = s.state.progress.piles
	var a: int = piles.add_hand_log(1, 0, 0, LogPiles.ART_HAND, 0, h)
	var b: int = piles.add_hand_log(1, 300, 0, LogPiles.ART_PLANTATION, 0, h)
	piles.add_hand_log(2, 300, 0, LogPiles.ART_PLANTATION, 0, h)
	assert_eq(LogCommands.nearest_pile(piles, Vector2(0.2, 0.0), 1.0), a)
	assert_eq(LogCommands.nearest_pile(piles, Vector2(2.9, 0.0), 1.0), b)
	assert_eq(
		LogCommands.nearest_pile(piles, Vector2(1.5, 0.0), 5.0), a, "gleich weit: kleinere ID"
	)
	assert_eq(LogCommands.nearest_pile(piles, Vector2(50.0, 0.0), 5.0), -1)
	assert_eq(LogCommands.pile_pos(piles, b), Vector2(3.0, 0.0))
	assert_false(LogCommands.pile_pos(piles, 99).is_finite())
	assert_eq(LogCommands.pile_size(piles, b), 2)
	assert_eq(LogCommands.pile_size(piles, 99), 0)
	assert_almost_eq(LogCommands.pile_reach(defs), defs.hand_logs.pickup_radius + 1.5, 1e-9)


func test_carry_spot_on_foot_and_in_truck() -> void:
	var s: GameSession = _session()
	var seat: Array = []
	assert_true(s.apply(GameCommand.teleport(12.0, 7.0, 0.0)).ok)
	assert_eq(LogCommands.carry_spot(defs, s.state, s.state.host(), seat), Vector2(12.0, 7.0))
	assert_true(seat.is_empty(), "zu Fuß kein Sitz")
	assert_true(s.apply(GameCommand.debug("give_vehicle", 0.0, "pickup")).ok)
	assert_true(s.apply(GameCommand.place("pickup", 14.0, 7.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.board("pickup")).ok)
	var at: Vector2 = LogCommands.carry_spot(defs, s.state, s.state.host(), seat)
	assert_eq(seat.size(), 1)
	assert_almost_eq(at.x, 14.0, 0.01)


# --- pile_take / pile_put ------------------------------------------------------------------


func test_pile_put_makes_a_new_pile_and_take_empties_it() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	p.logs = PackedInt32Array([HandLogs.code(1, false), HandLogs.code(2, false)])
	assert_true(s.apply(GameCommand.teleport(30.0, 5.0, 0.0)).ok)
	var put: CommandResult = s.apply(GameCommand.pile_put(1))
	assert_true(put.ok)
	assert_eq(put.data["what"] as String, "put")
	assert_eq(p.logs, PackedInt32Array([HandLogs.code(1, false)]), "der obere Stamm liegt ab")
	assert_eq(s.state.progress.piles.hand_count(), 1)
	assert_eq(HandLogs.cls_of((_pile_of(s, LogPiles.ART_HAND)[4] as Array)[0] as int), 2)
	assert_eq(int(s.apply(GameCommand.pile_put(0)).number("count")), 1, "n = 0: alles")
	assert_eq(s.apply(GameCommand.pile_put()).reason, HandLogs.NOTHING, "Trage leer")
	var got: CommandResult = s.apply(GameCommand.pile_take())
	assert_true(got.ok)
	assert_eq(int(got.number("count")), 2)
	assert_eq(int(got.number("carried")), 2)
	assert_eq(s.state.progress.piles.hand_piles.size(), 0)


func test_pile_put_from_the_truck_bed_lays_at_the_truck() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.debug("give_vehicle", 0.0, "pickup")).ok)
	assert_true(s.apply(GameCommand.place("pickup", 40.0, 40.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.board("pickup")).ok)
	s.state.host().truck_logs = PackedInt32Array([1, 1, 1])
	var pose: PackedFloat64Array = [40.0, 40.0, 0.0]
	assert_true(s.apply(GameCommand.body(40.0, 40.0, 0.0, pose)).ok)
	assert_true(s.apply(GameCommand.pile_put()).ok)
	assert_eq(s.state.host().truck_logs.size(), 0)
	var pile: Array = _pile_of(s, LogPiles.ART_HAND)
	assert_almost_eq(LogCommands.pile_pos_of(pile).x, 40.0, 0.5)
	assert_eq(int(s.apply(GameCommand.pile_take()).number("truck")), 3, "auf die Pritsche")


func test_migration_tickers_reset_the_flags() -> void:
	var st: GameState = GameState.new_game(defs)
	assert_eq(LogCommands.migration_tickers(st).size(), 0)
	st.progress.handover_now = true
	st.progress.legacy_now = true
	assert_eq(
		LogCommands.migration_tickers(st),
		PackedStringArray([LogCommands.TICKER_LOGISTICS, LogCommands.TICKER_LEGACY])
	)
	assert_false(st.progress.handover_now)
	assert_false(st.progress.legacy_now)
	assert_eq(LogCommands.migration_tickers(st).size(), 0, "nur einmal")
	st.progress.handover_now = true
	var s: GameSession = GameSession.start(defs, st, 0.0)
	assert_false(st.progress.handover_now, "Partie meldet und setzt zurück")
	assert_not_null(s)


# --- plant ---------------------------------------------------------------------------------


func test_plant_places_a_sapling_and_costs_sp_and_inventory() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	_at_slot(s)
	var sp0: int = p.sp
	var r: CommandResult = s.apply(GameCommand.plant(CX, CZ, SLOT))
	assert_true(r.ok, r.reason)
	assert_eq(int(r.number("saplings")), 4)
	assert_eq(p.inv["sapling"] as int, 4)
	assert_true(s.state.progress.plantation.is_occupied(CX, CZ, SLOT))
	assert_eq(s.state.progress.plantation.planted, 1)
	assert_eq((s.state.progress.plantation.lots[0] as Array)[3] as String, "hand")
	assert_true(GameEvent.type_of(r.events[0]) == GameEvent.CHARACTER)
	var cost: int = roundi(defs.progress.character.plant_sp * Character.MILLI)
	var max_sp: int = Character.sp_max_milli(defs, p, Character.mods(defs, s.state, p))
	assert_eq(sp0, -1, "Start mit voller Ausdauer")
	assert_eq(max_sp - p.sp, cost, "SP gezahlt")
	assert_eq(s.apply(GameCommand.plant(CX, CZ, SLOT)).reason, LogCommands.OCCUPIED)


func test_plant_rejections() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	_at_slot(s)
	p.gear.clear()
	assert_eq(s.apply(GameCommand.plant(CX, CZ, SLOT)).reason, LogCommands.NO_SHOVEL)
	p.gear.append("shovel")
	p.inv["sapling"] = 0
	assert_eq(s.apply(GameCommand.plant(CX, CZ, SLOT)).reason, LogCommands.NO_SAPLING)
	p.inv["sapling"] = 3
	assert_eq(s.apply(GameCommand.plant(CX, CZ, 100)).reason, CommandResult.OUT_OF_RANGE)
	assert_true(s.apply(GameCommand.plant(CX, CZ, SLOT)).ok)
	var again: int = 1
	_at_slot(s, again)
	assert_eq(s.apply(GameCommand.plant(CX, CZ, again)).reason, LogCommands.TOO_SOON)
	s.state.sim_tick += LogCommands.plant_ticks(_forestry(), false)
	assert_true(s.apply(GameCommand.plant(CX, CZ, again)).ok, "nach 2,5 s wieder")
	assert_eq(p.inv["sapling"] as int, 1)
	p.exhausted = true
	s.state.sim_tick += 100
	_at_slot(s, 2)
	assert_eq(s.apply(GameCommand.plant(CX, CZ, 2)).reason, CommandResult.NOT_POSSIBLE)
	s.state.felled = defs.target_trees
	assert_eq(s.apply(GameCommand.plant(CX, CZ, 2)).reason, CommandResult.FINISHED)


func test_plant_bag_shortens_the_wait() -> void:
	var s: GameSession = _session()
	var p: PlayerState = s.state.host()
	p.gear.append("planting_bag")
	_at_slot(s)
	assert_true(s.apply(GameCommand.plant(CX, CZ, SLOT)).ok)
	s.state.sim_tick += LogCommands.plant_ticks(_forestry(), true)
	_at_slot(s, 1)
	assert_true(s.apply(GameCommand.plant(CX, CZ, 1)).ok, "mit Pflanztasche nach 1,25 s")


func test_no_planting_between_standing_trees() -> void:
	var s: GameSession = _session()
	var f: DefsProgress.ForestryDef = _forestry()
	var fs: ForestState = s.forest()
	var standing: Callable = fs.standing_check(s.state)
	var found: bool = false
	for slot: int in range(0, 225):
		var at: Vector2 = LogCommands.slot_pos(f, 3, 3, slot)
		var near: ForestCells.TreeInfo = fs.cells().nearest_tree(at.x, at.y, 1.9, standing)
		if near == null:
			continue
		found = true
		assert_eq(LogCommands.clear_reason(s, at, false), LogCommands.NOT_CLEAR, "Urwald im Weg")
		assert_true(s.apply(GameCommand.teleport(at.x, at.y, 0.0)).ok)
		assert_eq(s.apply(GameCommand.plant(3, 3, slot)).reason, LogCommands.NOT_CLEAR)
		assert_false(s.state.progress.plantation.is_occupied(3, 3, slot))
		assert_eq(s.state.host().inv["sapling"] as int, 5, "Setzling bleibt im Inventar")
		break
	assert_true(found, "Slot neben einem stehenden Baum gefunden")
	assert_eq(LogCommands.clear_reason(s, LogCommands.slot_pos(f, CX, CZ, SLOT), false), "")


func test_fresh_stump_blocks_until_morsch_unless_ground_down() -> void:
	var s: GameSession = _session()
	var fs: ForestState = s.forest()
	var t: ForestCells.TreeInfo = fs.cells().nearest_tree(
		40.0, 0.0, 30.0, fs.standing_check(s.state)
	)
	assert_true(s.apply(GameCommand.teleport(t.wx + 1.5, t.wz, 0.0)).ok)
	for i: int in 400:
		var r: CommandResult = s.apply(GameCommand.strike(t.gx, t.gz))
		if not (r.data["cells"] as Array).is_empty():
			break
	assert_false(fs.is_standing(s.state, t), "Baum gefallen")
	var at: Vector2 = Vector2(t.wx, t.wz)
	var others: Array[ForestCells.TreeInfo] = fs.cells().trees_in_radius(
		at.x, at.y, LogCommands.CLEAR_RADIUS_M, fs.standing_check(s.state)
	)
	if not others.is_empty():
		pending("Nachbarbaum im Umkreis des Stumpfs: Alterungsprüfung nicht eindeutig")
		return
	assert_eq(LogCommands.clear_reason(s, at, false), LogCommands.NOT_CLEAR, "frischer Stumpf")
	assert_eq(LogCommands.clear_reason(s, at, true), "", "Stubbenfräse: sofort")
	s.state.sim_tick += ceili(_forestry().rot_s[0] / Simulation.TICK_DT) + 1
	assert_eq(LogCommands.clear_reason(s, at, false), "", "morsch: mit Schaufel bepflanzbar")


# --- strike_plant ----------------------------------------------------------------------------


func test_strike_plant_harvests_a_ripe_tree_into_a_plantation_pile() -> void:
	var s: GameSession = _session()
	var f: DefsProgress.ForestryDef = _forestry()
	_at_slot(s)
	assert_true(s.apply(GameCommand.plant(CX, CZ, SLOT)).ok)
	assert_eq(s.apply(GameCommand.strike_plant(CX, CZ, SLOT)).reason, CommandResult.NOT_POSSIBLE)
	assert_true(s.state.progress.plantation.is_occupied(CX, CZ, SLOT), "Sämling bleibt stehen")
	s.state.sim_tick += ceili(f.growth_s[1] / Plantation.TICK_S) + 1
	var far: CommandResult = s.apply(GameCommand.strike_plant(CX, CZ, 224))
	assert_eq(far.reason, CommandResult.NO_TREE, "leerer Platz")
	assert_true(s.apply(GameCommand.teleport(60.0, 60.0, 0.0)).ok)
	assert_eq(s.apply(GameCommand.strike_plant(CX, CZ, SLOT)).reason, CommandResult.OUT_OF_RANGE)
	_at_slot(s)
	var strikes: int = s.state.host().strikes
	var r: CommandResult = s.apply(GameCommand.strike_plant(CX, CZ, SLOT))
	assert_true(r.ok, r.reason)
	assert_eq(s.state.host().strikes, strikes + 1)
	assert_false(s.state.progress.plantation.is_occupied(CX, CZ, SLOT))
	assert_eq(s.state.progress.plantation.harvested, 1)
	var pile: Array = _pile_of(s, LogPiles.ART_PLANTATION)
	assert_eq((pile[4] as Array).size(), 1, "ein Stamm im Plantagen-Polter")
	var k: Concession = s.concession()
	var code: int = (pile[4] as Array)[0] as int
	var unit: float = 10.0
	var worth: float = HandLogs.value(k, code, unit, 1.0)
	var expect: float = f.tree_weight * f.price_factor * f.harvest_value[0] * unit
	assert_almost_eq(worth, expect, expect * 0.002, "hiebsreif: halber Wert eines vollen Baums")
	assert_true(GameEvent.type_of(r.events[0]) == GameEvent.HAND_LOGS)
	assert_eq(s.apply(GameCommand.strike_plant(CX, CZ, SLOT)).reason, CommandResult.NO_TREE)


func test_full_tree_and_certified_plantation_pay_more() -> void:
	var s: GameSession = _session()
	var f: DefsProgress.ForestryDef = _forestry()
	s.state.upgrades["cert_plantation_1"] = true
	_at_slot(s)
	assert_true(s.apply(GameCommand.plant(CX, CZ, SLOT)).ok)
	s.state.sim_tick += ceili(f.growth_s[2] / Plantation.TICK_S) + 1
	assert_true(s.apply(GameCommand.strike_plant(CX, CZ, SLOT)).ok)
	var code: int = (_pile_of(s, LogPiles.ART_PLANTATION)[4] as Array)[0] as int
	var unit: float = 10.0
	var cert: float = s.eco.modifiers(s.state).haul.plantation_price_mult
	assert_gt(cert, 1.0, "Zertifizierung wirkt")
	var expect: float = f.tree_weight * f.price_factor * cert * unit
	var worth: float = HandLogs.value(s.concession(), code, unit, 1.0)
	assert_almost_eq(worth, expect, expect * 0.002, "voller Baum mal Zertifizierung")
