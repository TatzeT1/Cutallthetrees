extends GutTest
## Migration v6 -> v7, Punkte 5-7 (M5.8 B2, `docs/FORTSCHRITT.md` 10.2): Logistik schluesselfertig,
## lose Staemme -> Hand-Polter, Altbestand des Waldes -> Plantagen-Los. Echte Spieldaten.

var defs: Defs = Defs.load_file()


func _v6(p1: int = 0) -> GameState:
	var s: GameState = GameState.new_game(defs)
	if p1 > 0:
		s.bought["p1"] = p1
	s.progress.migrated_from = 6
	return s


func _capacity(s: GameState) -> float:
	var m: Economy.Modifiers = Economy.new(defs).modifiers(s)
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	var d_m: float = Economy.new(defs).concession(s).front_radius(s.felled) * h.road_factor
	return LogPiles.capacity(h, s.progress.piles.crews, m.haul.hauler_mult, d_m)


func test_p5_handover_gives_haulers_with_margin() -> void:
	var s: GameState = _v6(40)
	s.sanitize(defs)
	var eco: Economy = Economy.new(defs)
	var need: float = eco.trees_per_second(s) * defs.progress.haulers.logs_per_tree
	assert_gt(need, 0.0)
	assert_gte(_capacity(s), 1.2 * need, "Kapazitaet >= 1,2 x Produktion")
	assert_true(s.progress.handover_now, "Merker fuer den Ticker")
	assert_eq(s.progress.piles.backlog_st, 0.0)
	assert_eq(s.progress.piles.backlog_value, 0.0)
	assert_eq(s.progress.migrated_from, 0)
	var carriers: int = s.progress.piles.crews.get("carrier", 0) as int
	assert_gt(carriers, 0, "zuerst Traeger")


func test_p5_order_carriers_before_forwarders_before_trucks() -> void:
	var s: GameState = _v6(5000)
	s.sanitize(defs)
	var crews: Dictionary = s.progress.piles.crews
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	if (crews.get("forwarder", 0) as int) > 0:
		assert_eq(crews.get("carrier", 0) as int, h.kind("carrier").max_count, "Traeger bis max")
	if (crews.get("truck", 0) as int) > 0:
		assert_eq(crews.get("forwarder", 0) as int, h.kind("forwarder").max_count)


func test_p5_log_pickup_gives_at_least_four_carriers() -> void:
	var s: GameState = _v6(1)
	s.upgrades["log_pickup"] = true
	s.sanitize(defs)
	assert_gte(s.progress.piles.crews.get("carrier", 0) as int, MigrationB2.MIN_CARRIERS)


func test_p5_without_p1_nothing_is_granted() -> void:
	var s: GameState = _v6(0)
	s.sanitize(defs)
	assert_true(s.progress.piles.crews.is_empty())
	assert_false(s.progress.handover_now)


func test_p5_handover_is_a_function_of_state() -> void:
	var a: GameState = _v6(12)
	var b: GameState = _v6(12)
	MigrationB2.handover(defs, a)
	MigrationB2.handover(defs, b)
	assert_eq(a.progress.piles.crews, b.progress.piles.crews)


func test_p6_loose_logs_become_hand_piles_and_carry_stays() -> void:
	var s: GameState = _v6(0)
	for i: int in 5:
		var l: HandLogs.Log = HandLogs.Log.new()
		l.x_cm = 1000 + i * 50
		l.z_cm = -2000
		l.code = HandLogs.code(i % 3, i % 2 == 0)
		s.hand_logs.world.append(l)
	var far: HandLogs.Log = HandLogs.Log.new()
	far.x_cm = 900000
	far.z_cm = 900000
	far.code = HandLogs.code(1, false)
	s.hand_logs.world.append(far)
	var carry: PackedInt32Array = [HandLogs.code(2, true)]
	s.host().logs = carry
	s.sanitize(defs)
	assert_true(s.hand_logs.world.is_empty(), "keine losen Staemme mehr")
	var piles: LogPiles = s.progress.piles
	assert_eq(piles.hand_count(), 6, "kein Stamm geht verloren")
	assert_eq(piles.hand_piles.size(), 2, "Clusterung im Umkreis, ein ferner Polter")
	var first: Array = piles.hand_piles[0]
	assert_eq((first[4] as Array).size(), 5)
	assert_eq((first[4] as Array)[0] as int, HandLogs.code(0, true), "Code unveraendert")
	assert_eq(s.host().logs, carry, "Trage bleibt")


func test_p7_later_rotations_dropped_and_lot_per_chunk() -> void:
	var s: GameState = _v6(0)
	var bits: String = "ff" + "00".repeat(HandFelled.BITSET_BYTES - 1)
	var keep_bits: String = "01" + "00".repeat(HandFelled.BITSET_BYTES - 1)
	s.hand = (
		HandFelled
		. from_dict(
			{
				"chunks": [[1, 2, 3, 0, keep_bits], [1, 2, 3, 1, bits], [4, -5, 1, 2, bits]],
				"swaths": [],
			}
		)
	)
	s.felled = 1234.0
	s.sanitize(defs)
	var rows: Array = s.hand.to_dict()["chunks"] as Array
	assert_eq(rows.size(), 1, "Rotation 0 bleibt, spaetere werden verworfen")
	assert_eq((rows[0] as Array)[3] as int, 0)
	assert_eq(s.felled, 1234.0, "F bleibt")
	var lots: Array = s.progress.plantation.lots
	assert_eq(lots.size(), 2, "je Chunk ein Los")
	var lot: Array = lots[0]
	assert_eq(lot[3] as String, MigrationB2.ART_LEGACY)
	assert_eq(Plantation.bits_count(lot[4] as String), 8)
	var age: float = float(s.sim_tick - (lot[2] as int)) * Plantation.TICK_S
	assert_lte(age, 1200.0, "Alter hoechstens 20 min")
	assert_true(s.progress.legacy_now)


func test_p7_nothing_to_convert_keeps_state() -> void:
	var s: GameState = _v6(0)
	s.sanitize(defs)
	assert_true(s.progress.plantation.lots.is_empty())
	assert_false(s.progress.legacy_now)


func test_migration_runs_once_and_digest_survives_roundtrip() -> void:
	var s: GameState = _v6(30)
	s.upgrades["log_pickup"] = true
	s.sanitize(defs)
	var crews_before: Dictionary = s.progress.piles.crews.duplicate()
	s.sanitize(defs)
	assert_eq(s.progress.piles.crews, crews_before, "zweites Sanieren aendert nichts")
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(
		SaveCodec.serialize(s, 1.0e9), defs, 1.0e9
	)
	assert_true(back.ok, back.error)
	assert_eq(back.state.digest(), s.digest())


func test_run_and_helpers_are_callable() -> void:
	var s: GameState = _v6(3)
	MigrationB2.run(defs, s)
	MigrationB2.hand_logs_to_piles(defs, s)
	MigrationB2.legacy_forest(defs, s)
	assert_eq(MigrationB2._bit_count("0f"), 4)


func test_sanitize_clamps_hires_to_the_defs() -> void:
	var s: GameState = GameState.new_game(defs)
	s.progress.piles.crews = {"carrier": 9999, "ghost": 3}
	s.progress.plantation.staff = {"gardener": 9999, "ghost": 3}
	s.sanitize(defs)
	var carrier: DefsProgress.HaulerKind = defs.progress.haulers.kind("carrier")
	assert_eq(s.progress.piles.crews, {"carrier": carrier.max_count})
	var gardener: DefsProgress.ForestryKind = defs.progress.forestry.kind("gardener")
	assert_eq(s.progress.plantation.staff, {"gardener": gardener.max_count})
	assert_eq(SkillHire.counts(s, SkillTree.PATH_LOGISTICS), s.progress.piles.crews)
	assert_eq(SkillHire.counts(s, SkillTree.PATH_FORESTRY), s.progress.plantation.staff)
