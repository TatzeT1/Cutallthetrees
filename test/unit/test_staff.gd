extends GutTest
## Personal und Zuweisung (M6 Teil 3): Daten, Einsatz-Liste, Spielstand-JSON, Befehle über
## [GameSession.apply] (R2), Wirkung ([StaffEffects]) und Neutralität ohne Zuweisung.

const CX: int = 60
const CZ: int = -38

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session(capital: float = 1.0e9) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = capital
	st.refinement_level = 1
	return GameSession.new(defs, st, 5)


func _wire(cmd: Dictionary) -> Dictionary:
	var back: Variant = JSON.parse_string(JSON.stringify(cmd))
	assert_eq(typeof(back), TYPE_DICTIONARY)
	return back


func _zone(x0: int, z0: int, x1: int, z1: int) -> Dictionary:
	return {"cx0": x0, "cz0": z0, "cx1": x1, "cz1": z1}


# --- Daten --------------------------------------------------------------------------------------


func test_staff_data_is_valid_and_complete() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	assert_true(defs.staff.enabled)
	assert_eq(defs.staff.roles.size(), 5)
	for r: DefsStaff.RoleDef in defs.staff.roles:
		assert_not_null(defs.staff.task_of_source(r.id), "Aufgabe der Rolle " + r.id)
	for g: String in DefsStaff.GROUPS:
		assert_not_null(defs.staff.task_of_source(g), "Aufgabe der Gruppe " + g)
	assert_eq(defs.staff.max_side_cells, 64)


func test_kinds_resolve_to_their_group() -> void:
	assert_eq(StaffPool.source_of(defs, "p5"), DefsStaff.SRC_CREWS)
	assert_eq(StaffPool.source_of(defs, "p4"), "", "Biber sind keine Belegschaft")
	assert_eq(StaffPool.source_of(defs, "carrier"), DefsStaff.SRC_HAULERS)
	assert_eq(StaffPool.source_of(defs, "gardener"), DefsStaff.SRC_PLANTERS)
	assert_eq(StaffPool.source_of(defs, "convoy"), DefsStaff.SRC_HARVESTERS)
	assert_eq(StaffPool.source_of(defs, "security"), "security")
	assert_eq(StaffPool.source_of(defs, "quatsch"), "")
	assert_eq(StaffPool.task_of(defs, "p5").id, "clear")


func test_bad_staff_data_is_reported() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	var d: Dictionary = raw
	var roles: Array = (d["staff"] as Dictionary)["roles"]
	(roles[0] as Dictionary)["req_producer"] = "gibtsnicht"
	var tasks: Array = (d["staff"] as Dictionary)["tasks"]
	(tasks[5] as Dictionary)["cut"] = {"unbekannt": 0.5}
	var bad: Defs = Defs.from_dict(d)
	assert_false(bad.is_valid())
	assert_string_contains(str(bad.errors), "req_producer")
	assert_string_contains(str(bad.errors), "unbekannte Störungsart")


# --- Einsatz-Liste und Spielstand ---------------------------------------------------------------


func test_roster_json_roundtrip_and_tolerant_loading() -> void:
	var r: StaffRoster = StaffRoster.new()
	assert_true(r.is_empty())
	assert_eq(r.to_dict(), {}, "leer = leerer Block wie vor Teil 3")
	r.hired["security"] = 2
	var a: StaffRoster.Assignment = StaffRoster.Assignment.new()
	a.kind = "security"
	a.n = 2
	a.task = "guard"
	a.cx0 = -5
	a.cz0 = 3
	a.cx1 = 20
	a.cz1 = 9
	a.owner = "host"
	assert_eq(r.add(a), 1)
	var back: StaffRoster = StaffRoster.from_dict(JSON.parse_string(JSON.stringify(r.to_dict())))
	assert_eq(back.to_dict(), r.to_dict())
	assert_eq(back.get_assignment(1).world_rect(2.0), Rect2(-10, 6, 52, 14))
	assert_eq(StaffRoster.from_dict("quatsch").count(), 0)
	var bad: Dictionary = {
		"next_id": 9,
		"hired": {"x": -3, "y": "z"},
		"list":
		[
			[1, "a", 1, "t", "", 5, 5, 4, 4, ""],
			[2, "a", 0, "t", "", 0, 0, 1, 1, ""],
			[3, "a", 1, "t", "", 99999, 0, 1, 1, ""],
			[4, "a", 1, "t", "", 0, 0, 1, 1, ""],
			"kaputt",
		],
	}
	var tol: StaffRoster = StaffRoster.from_dict(bad)
	assert_eq(tol.count(), 1, "nur die gültige Zeile bleibt")
	assert_eq(tol.all()[0].id, 4)
	assert_eq(tol.hired.size(), 0)
	assert_eq(tol.next_id, 9)


# --- Befehle ------------------------------------------------------------------------------------


func test_hire_checks_unlock_price_and_maximum() -> void:
	var s: GameSession = _session()
	var r: CommandResult = s.apply(GameCommand.staff_hire("dispatcher", 1))
	assert_false(r.ok)
	assert_eq(r.reason, StaffRoster.LOCKED, "erst ab dem Produzenten der Daten")
	s.state.bought["p6"] = 5
	var cap: float = s.state.capital
	r = s.apply(_wire(GameCommand.staff_hire("dispatcher", 2)))
	assert_true(r.ok, r.reason)
	var role: DefsStaff.RoleDef = defs.staff.role("dispatcher")
	assert_almost_eq(cap - s.state.capital, Economy.cost_of_n(role.cost, role.growth, 0, 2), 1e-6)
	assert_eq(s.state.progress.roster.hired_count("dispatcher"), 2)
	assert_eq(s.apply(GameCommand.staff_hire("dispatcher", 9)).reason, StaffRoster.MAXED)
	s.state.capital = 1.0
	assert_eq(s.apply(GameCommand.staff_hire("dispatcher", 1)).reason, StaffRoster.FUNDS)
	assert_eq(s.apply(GameCommand.staff_hire("p5", 1)).reason, StaffRoster.BAD_KIND)


func test_assign_validates_heads_task_and_zone() -> void:
	var s: GameSession = _session()
	s.state.bought["p5"] = 10
	var ok_cmd: Dictionary = GameCommand.staff_assign("p5", 4, "clear", _zone(10, 10, 40, 40))
	assert_eq(GameCommand.check(_wire(ok_cmd)), "")
	var r: CommandResult = s.apply(_wire(ok_cmd))
	assert_true(r.ok, r.reason)
	assert_eq(r.number("id"), 1.0)
	assert_eq(StaffPool.free_heads(defs, s.state, "p5"), 6)
	assert_eq(
		s.apply(GameCommand.staff_assign("p5", 7, "clear", _zone(0, 0, 1, 1))).reason,
		StaffRoster.NO_HEADS
	)
	assert_eq(
		s.apply(GameCommand.staff_assign("p5", 1, "guard", _zone(0, 0, 1, 1))).reason,
		StaffRoster.BAD_TASK
	)
	assert_eq(
		s.apply(GameCommand.staff_assign("p5", 1, "clear", _zone(0, 0, 64, 5))).reason,
		StaffRoster.BAD_ZONE,
		"65 Felder breit"
	)
	assert_true(s.apply(GameCommand.staff_assign("p5", 1, "clear", _zone(0, 0, 63, 63))).ok)
	assert_eq(
		s.apply(GameCommand.staff_assign("p5", 1, "clear", _zone(3000, 0, 3001, 1))).reason,
		StaffRoster.BAD_ZONE
	)
	assert_eq(
		s.apply(GameCommand.staff_assign("quatsch", 1, "clear", _zone(0, 0, 1, 1))).reason,
		StaffRoster.BAD_KIND
	)
	# Ecken werden geordnet.
	assert_true(s.apply(GameCommand.staff_assign("p5", 1, "clear", _zone(9, 9, 5, 2))).ok)
	var last: StaffRoster.Assignment = s.state.progress.roster.all().back()
	assert_eq([last.cx0, last.cz0, last.cx1, last.cz1], [5, 2, 9, 9])
	# Beenden.
	assert_true(s.apply(GameCommand.staff_unassign(1)).ok)
	assert_eq(StaffPool.free_heads(defs, s.state, "p5"), 8)
	assert_eq(s.apply(GameCommand.staff_unassign(1)).reason, StaffRoster.UNKNOWN)


func test_assign_limit_and_form_check() -> void:
	var s: GameSession = _session()
	s.state.bought["p5"] = 100
	for i: int in defs.staff.max_assignments:
		assert_true(s.apply(GameCommand.staff_assign("p5", 1, "clear", _zone(0, 0, 1, 1))).ok)
	assert_eq(
		s.apply(GameCommand.staff_assign("p5", 1, "clear", _zone(0, 0, 1, 1))).reason,
		StaffRoster.FULL
	)
	assert_ne(GameCommand.check(GameCommand.make(GameCommand.STAFF_ASSIGN, {"n": 1})), "")
	assert_ne(GameCommand.check(GameCommand.staff_assign("p5", -1, "clear")), "")
	assert_ne(GameCommand.check(GameCommand.staff_assign("p5", 1, "clear", {"cx0": 0.5})), "")
	assert_ne(GameCommand.check(GameCommand.make(GameCommand.STAFF_UNASSIGN, {"id": -3})), "")


func test_assign_to_parts_needs_an_existing_part_of_the_right_kind() -> void:
	var s: GameSession = _session()
	s.state.progress.piles.crews["carrier"] = 10
	assert_eq(
		s.apply(GameCommand.staff_assign("carrier", 2, "deliver", {"target": 7})).reason,
		StaffRoster.BAD_TARGET,
		"es gibt noch kein Werk"
	)
	var ids: FactoryChain.Line = FactoryChain.saw_line(s, CX, CZ)
	assert_eq(ids.error, "")
	var r: CommandResult = s.apply(
		GameCommand.staff_assign("carrier", 2, "deliver", {"target": ids.intake})
	)
	assert_true(r.ok, r.reason)
	var wrong: CommandResult = s.apply(
		GameCommand.staff_assign("carrier", 2, "deliver", {"target": ids.saw})
	)
	assert_eq(wrong.reason, StaffRoster.BAD_TARGET, "eine Säge ist keine Annahme")


func test_command_log_replays_to_the_same_hash_and_save_roundtrip() -> void:
	var a: GameSession = _session()
	var b: GameSession = _session()
	var list: Array[Dictionary] = [
		GameCommand.staff_assign("p6", 2, "clear", _zone(0, 0, 30, 30)),
		GameCommand.staff_hire("wildlife", 1),
		GameCommand.staff_assign("wildlife", 1, "habitat", _zone(-20, -20, 0, 0)),
		GameCommand.staff_unassign(1),
	]
	a.state.bought["p6"] = 5
	b.state.bought["p6"] = 5
	a.state.bought["p7"] = 1
	b.state.bought["p7"] = 1
	var empty: String = _session().state.digest()
	for i: int in list.size():
		list[i]["seq"] = i + 1
		assert_true(a.apply(list[i].duplicate(true)).ok, str(list[i]))
		assert_true(b.apply(_wire(list[i])).ok)
	assert_eq(a.state.digest(), b.state.digest())
	assert_ne(a.state.digest(), empty)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(a.state.to_dict()))
	var back: GameState = GameState.from_dict(saved)
	assert_eq(back.digest(), a.state.digest(), "Rundlauf bitgleich")
	assert_eq(back.progress.roster.count(), 1)


func test_new_game_has_the_empty_staff_block_as_before() -> void:
	var st: GameState = GameState.new_game(defs)
	var d: Dictionary = st.to_dict()
	assert_true((d["staff"] as Dictionary).is_empty())
	assert_eq(GameState.from_dict(d).digest(), st.digest())


# --- Wirkung ------------------------------------------------------------------------------------


func test_without_assignments_everything_is_neutral() -> void:
	var s: GameSession = _session()
	s.state.bought["p5"] = 10
	s.state.progress.piles.crews["carrier"] = 4
	s.state.progress.plantation.staff["gardener"] = 6
	var m0: Economy.Modifiers = s.eco.modifiers(s.state)
	assert_eq(StaffEffects.haul_mult(defs, s.state), 1.0)
	assert_eq(StaffEffects.forest_mult(defs, s.state, "plant", 500.0), 1.0)
	assert_eq(StaffEffects.incident_pm(defs, s.state, "protest", Vector2.ZERO), 1000)
	assert_true(StaffEffects.dispatch_map(defs, s.state).is_empty())
	assert_eq(m0.producer_mult[defs.producer_index("p5")], 1.0)


func test_clear_boosts_the_crew_only_at_the_front_ring() -> void:
	var s: GameSession = _session()
	s.state.bought["p5"] = 10
	s.state.felled = 1.0e6
	var rho: float = s.eco.concession(s.state).front_radius(s.state.felled)
	assert_gt(rho, 20.0)
	var i: int = defs.producer_index("p5")
	var base: float = s.eco.modifiers(s.state).producer_mult[i]
	# Zone mitten im gerodeten Feld (weit innerhalb des Rings): keine Wirkung.
	assert_gt(rho, 60.0, "der Rodungsring liegt weit genug außen")
	var inner_cells: int = 10
	assert_true(
		(
			s
			. apply(
				GameCommand.staff_assign(
					"p5", 5, "clear", _zone(-inner_cells, -inner_cells, inner_cells, inner_cells)
				)
			)
			. ok
		)
	)
	assert_eq(s.eco.modifiers(s.state).producer_mult[i], base, "Mitte des Rodungsfelds: nichts")
	# Zone am Rand: die Hälfte der Crews bringt die Hälfte des Zuschlags.
	var edge: int = int(rho / 2.0)
	assert_true(
		s.apply(GameCommand.staff_assign("p5", 5, "clear", _zone(edge - 10, -10, edge + 10, 10))).ok
	)
	var bonus: float = defs.staff.task("clear").bonus
	assert_almost_eq(s.eco.modifiers(s.state).producer_mult[i], base * (1.0 + bonus * 0.5), 1e-12)
	# Alle Crews am Rand: höchstens der volle Zuschlag.
	s.apply(GameCommand.staff_unassign(1))
	assert_true(
		s.apply(GameCommand.staff_assign("p5", 5, "clear", _zone(edge - 10, -10, edge + 10, 10))).ok
	)
	assert_almost_eq(s.eco.modifiers(s.state).producer_mult[i], base * (1.0 + bonus), 1e-12)


func test_forest_focus_needs_cleared_ground() -> void:
	var s: GameSession = _session()
	s.state.felled = 1.0e6
	s.state.progress.plantation.staff["gardener"] = 10
	s.state.progress.plantation.staff["crawler"] = 1
	var rho: float = s.eco.concession(s.state).front_radius(s.state.felled)
	assert_true(s.apply(GameCommand.staff_assign("gardener", 5, "plant", _zone(0, 0, 10, 10))).ok)
	var share: float = 5.0 * 0.2 / (10.0 * 0.2 + 1.0 * 3.0)
	var bonus: float = defs.staff.task("plant").bonus
	assert_almost_eq(
		StaffEffects.forest_mult(defs, s.state, "plant", rho), 1.0 + bonus * share, 1e-12
	)
	assert_eq(StaffEffects.forest_mult(defs, s.state, "tend", rho), 1.0, "Erntetempo unberührt")
	assert_eq(StaffEffects.forest_mult(defs, s.state, "plant", 0.0), 1.0, "nichts gerodet")
	# Zone außerhalb der gerodeten Fläche wirkt nicht.
	s.apply(GameCommand.staff_unassign(1))
	var far: int = int(rho / 2.0) + 40
	assert_true(
		(
			s
			. apply(
				GameCommand.staff_assign("gardener", 5, "plant", _zone(far, far, far + 5, far + 5))
			)
			. ok
		)
	)
	assert_eq(StaffEffects.forest_mult(defs, s.state, "plant", rho), 1.0)


func test_forest_focus_changes_the_plantation_aggregate() -> void:
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	var plain: Plantation = Plantation.new()
	plain.staff["gardener"] = 10
	var focus: Plantation = Plantation.new()
	focus.staff["gardener"] = 10
	focus.plant_focus = 1.5
	plain.advance_aggregate(f, 300.0, 0)
	focus.advance_aggregate(f, 300.0, 0)
	assert_gt(focus.planted, plain.planted)


func test_deliver_scales_hauler_capacity() -> void:
	var s: GameSession = _session()
	s.state.progress.piles.crews["carrier"] = 6
	s.state.progress.piles.crews["forwarder"] = 2
	var ids: FactoryChain.Line = FactoryChain.saw_line(s, CX, CZ)
	assert_eq(ids.error, "")
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	var before: float = s.sim.haul.capacity(s.state, m)
	assert_true(
		s.apply(GameCommand.staff_assign("carrier", 6, "deliver", {"target": ids.intake})).ok
	)
	var bonus: float = defs.staff.task("deliver").bonus
	assert_almost_eq(StaffEffects.haul_mult(defs, s.state), 1.0 + bonus * 0.75, 1e-12)
	assert_almost_eq(s.sim.haul.capacity(s.state, m), before * (1.0 + bonus * 0.75), before * 1e-9)
	# Ziel weg (Annahme abgerissen): die Zuweisung bleibt, wirkt aber nicht mehr.
	assert_true(s.apply(GameCommand.f3_remove(ids.intake)).ok)
	assert_eq(StaffEffects.haul_mult(defs, s.state), 1.0)


func test_incident_factors_cover_zone_or_company_and_multiply_by_task() -> void:
	var s: GameSession = _session()
	s.state.progress.roster.hired["security"] = 1
	s.state.progress.roster.hired["pr"] = 1
	s.state.progress.roster.hired["wildlife"] = 1
	assert_true(s.apply(GameCommand.staff_assign("security", 1, "guard", _zone(0, 0, 49, 49))).ok)
	var inside: Vector2 = Vector2(40.0, 40.0)
	var outside: Vector2 = Vector2(400.0, 0.0)
	assert_eq(StaffEffects.incident_pm(defs, s.state, "protest", inside), 200, "Werkschutz −80 %")
	assert_eq(StaffEffects.incident_pm(defs, s.state, "protest", outside), 1000)
	assert_eq(StaffEffects.incident_pm(defs, s.state, "monkeys", inside), 1000)
	assert_true(s.apply(GameCommand.staff_assign("pr", 1, "narrative")).ok)
	assert_eq(
		StaffEffects.incident_pm(defs, s.state, "protest", inside), 140, "PR zusätzlich −30 %"
	)
	assert_eq(StaffEffects.incident_pm(defs, s.state, "protest", outside), 700, "PR überall")
	assert_eq(StaffEffects.incident_pm(defs, s.state, "press", outside), 200)
	assert_true(s.apply(GameCommand.staff_assign("wildlife", 1, "habitat", _zone(0, 0, 9, 9))).ok)
	assert_eq(StaffEffects.incident_pm(defs, s.state, "monkeys", Vector2(5.0, 5.0)), 200)
	assert_eq(StaffEffects.incident_pm(defs, s.state, "animals", Vector2(5.0, 5.0)), 200)
	assert_eq(StaffEffects.incident_pm(defs, s.state, "tree_fall", inside), 1000)


func test_expected_loss_with_full_cover_stays_under_three_percent() -> void:
	# Vorprüfung zu G16 (Störungen selbst: M6 Teil 2): Gesamtverlust 5–15 % ohne Personal,
	# mit passendem Personal höchstens 3 %.
	var cover: Array[String] = ["guard", "narrative", "habitat", "maintain"]
	var share: float = 0.0
	for inc: String in defs.staff.loss_share:
		share += defs.staff.loss_share[inc]
	assert_almost_eq(share, 1.0, 1e-9, "Verlustanteile ergeben 1")
	for base: int in [50, 100, 150]:
		assert_eq(StaffEffects.expected_loss_pm(defs, base, []), base, "ohne Personal voll")
		assert_lte(StaffEffects.expected_loss_pm(defs, base, cover), 30, "%d ‰ Grundverlust" % base)
	assert_gt(
		StaffEffects.expected_loss_pm(defs, 150, ["guard"]), 30, "ein Dienst allein genügt nicht"
	)


func _round_trips(pm: int, seconds: int) -> int:
	var path: FactoryLogistics.Path = FactoryLogistics.Path.new()
	path.road_cm = 40000
	var route: FactoryLogistics.Route = FactoryLogistics.Route.make(4, "trader", 1, path)
	var van: FactoryLogistics.Vehicle = FactoryLogistics.Vehicle.make(route)
	van.speed_pm = pm
	var dock: FactoryLogistics.Dock = FactoryLogistics.Dock.new()
	for _i: int in 5000:
		dock.deposit(4, 0, 1)
	for _t: int in seconds * defs.factory3.tick_hz:
		van.step(dock, defs.factory3.tick_hz)
	return van.trips


func test_dispatcher_speeds_up_the_station_vans_with_integers() -> void:
	var plain: int = _round_trips(0, 1200)
	var fast: int = _round_trips(150, 1200)
	assert_gt(plain, 5, "%d Fahrten" % plain)
	assert_gt(fast, plain, "Disponent: mehr Fahrten in gleicher Zeit")
	assert_eq(_round_trips(150, 1200), fast, "deterministisch")


func test_dispatch_map_needs_a_station_and_a_head() -> void:
	var s: GameSession = _session()
	s.state.progress.roster.hired["dispatcher"] = 1
	assert_eq(
		s.apply(GameCommand.staff_assign("dispatcher", 1, "dispatch", {"target": 3})).reason,
		StaffRoster.BAD_TARGET
	)
	assert_true(StaffEffects.dispatch_map(defs, s.state).is_empty())
