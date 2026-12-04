extends GutTest
## Playtest-Runde 2, Paket A, Teil 3: Interaktion per Blick und Taste ([Interaction]), Aufheben
## per E (`pile_take` mit Polter und Anzahl), Verkaufs-Vorschau, Zeitplan der sichtbaren Übergabe
## ([SaleHandover]).

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1000.0
	return GameSession.new(defs, st, 5)


## Legt [param n] Stämme der Klasse [param cls] in einen Polter der Art [param art] bei (x, z);
## gibt die Polter-ID zurück (Polter verschiedener Art verschmelzen nicht).
func _place(
	s: GameSession, x: float, z: float, n: int = 1, cls: int = 1, art: String = LogPiles.ART_HAND
) -> int:
	var id: int = -1
	for i: int in n:
		id = s.state.progress.piles.add_hand_log(
			HandLogs.code(cls, false),
			HandLogs.to_cm(x + 0.05 * i),
			HandLogs.to_cm(z),
			art,
			s.state.sim_tick,
			defs.progress.haulers
		)
	return id


func _resolve(s: GameSession, t: Interaction.Target, near: String = "") -> Interaction.Prompt:
	return Interaction.resolve(defs, s.eco, s.concession(), s.state, s.state.host(), t, near)


# --- Strahl-Geometrie ----------------------------------------------------------------------


func test_ray_sphere() -> void:
	var c: Vector3 = Vector3(0.0, 0.0, -5.0)
	assert_almost_eq(Interaction.ray_sphere(Vector3.ZERO, Vector3.FORWARD, c, 1.0), 4.0, 1e-5)
	assert_eq(Interaction.ray_sphere(Vector3.ZERO, Vector3.BACK, c, 1.0), -1.0, "dahinter")
	assert_eq(Interaction.ray_sphere(Vector3.ZERO, Vector3.RIGHT, c, 1.0), -1.0, "daneben")
	assert_eq(Interaction.ray_sphere(c, Vector3.FORWARD, c, 1.0), 0.0, "innen")


func test_ray_box_rotated() -> void:
	# Quader 4 × 2 m (halb 2 × 1), 3 m hoch, Unterkante y = 0, Mitte (0, 0, −10).
	var center: Vector3 = Vector3(0.0, 0.0, -10.0)
	var half: Vector3 = Vector3(2.0, 1.5, 1.0)
	var eye: Vector3 = Vector3(0.0, 1.7, 0.0)
	assert_almost_eq(Interaction.ray_box(eye, Vector3.FORWARD, center, half, 0.0), 9.0, 1e-4)
	# 90° gedreht: die lange Seite liegt entlang z, die Vorderkante bei z = −8.
	assert_almost_eq(Interaction.ray_box(eye, Vector3.FORWARD, center, half, PI * 0.5), 8.0, 1e-4)
	var side: Vector3 = Vector3(1.5, 1.7, 0.0)
	assert_eq(Interaction.ray_box(side, Vector3.FORWARD, center, half, PI * 0.5), -1.0)
	assert_eq(Interaction.ray_box(Vector3(0.0, 4.0, 0.0), Vector3.FORWARD, center, half, 0.0), -1.0)
	assert_eq(Interaction.ray_box(Vector3(0.0, 1.0, -10.0), Vector3.UP, center, half, 0.0), 0.0)


func test_nearest_takes_closest_hit() -> void:
	var cands: Array[Interaction.Target] = [
		Interaction.Target.of(Interaction.Kind.TREE, 2.8),
		Interaction.Target.of(Interaction.Kind.LOG, 1.9),
		Interaction.Target.of(Interaction.Kind.BUILDING, 7.0),
	]
	assert_eq(Interaction.nearest(cands).kind, Interaction.Kind.LOG, "Stamm vor dem Baum")
	assert_true(Interaction.nearest([] as Array[Interaction.Target]).is_none())


func test_building_keys_and_machine_status() -> void:
	assert_eq(Interaction.building_key("HouseA2"), "BLD_HOUSE")
	assert_eq(Interaction.building_key("Admin"), "BLD_ADMIN")
	assert_eq(Interaction.building_key("Helipad0"), "", "unbekannt: kein Name")
	assert_eq(Interaction.machine_status_key(FactoryFlow.STATUS_RUNNING), "MACHINE_STATUS_RUNNING")
	assert_eq(Interaction.machine_status_key(-1), "")
	var csv: String = FileAccess.get_file_as_string("res://data/i18n/strings.csv")
	for k: String in Interaction.BUILDING_KEYS.values():
		assert_true(csv.contains("\n" + k + ","), "%s übersetzt" % k)


# --- Hinweise ------------------------------------------------------------------------------


func test_tree_and_inspector_prompts() -> void:
	var s: GameSession = _session()
	var p: Interaction.Prompt = _resolve(s, Interaction.Target.of(Interaction.Kind.TREE, 2.0))
	assert_eq(p.action, Interaction.Action.FELL)
	assert_eq(p.cap, Interaction.CAP_LMB)
	assert_eq(p.key, "INTERACT_FELL")
	assert_false(p.uses_e())
	var q: Interaction.Prompt = _resolve(s, Interaction.Target.of(Interaction.Kind.INSPECTOR, 2.0))
	assert_eq(q.action, Interaction.Action.BRIBE)
	assert_true(_resolve(s, Interaction.Target.new()).is_empty(), "nichts angeschaut")


func test_log_prompt_pickup_hold_more_and_full() -> void:
	var s: GameSession = _session()
	var pile: int = _place(s, 60.0, 0.0, 4)
	assert_true(s.apply(GameCommand.teleport(60.5, 0.0, 0.0)).ok)
	var t: Interaction.Target = Interaction.Target.of(Interaction.Kind.LOG, 2.0, Vector2(60.1, 0.0))
	t.id = str(pile)
	var p: Interaction.Prompt = _resolve(s, t)
	assert_eq(p.action, Interaction.Action.PICKUP)
	assert_eq(p.cap, Interaction.CAP_E)
	assert_eq(p.more, 2, "Trage 3: einer plus zwei per Halten")
	var cmd: Dictionary = Interaction.command(p, t)
	assert_eq(GameCommand.check(cmd), "")
	assert_true(s.apply(cmd).ok)
	assert_eq(s.state.host().logs.size(), 1, "E nimmt genau einen Stamm")
	assert_eq(s.state.progress.piles.hand_count(), 3)
	# Halten: weitere, einer je Schritt, bis die Trage voll ist.
	for i: int in 2:
		var hold: Dictionary = Interaction.hold_command(defs, s.eco, s.state, s.state.host())
		assert_false(hold.is_empty(), "Halten Schritt %d" % i)
		assert_true(s.apply(hold).ok)
	assert_eq(s.state.host().logs.size(), 3)
	assert_true(Interaction.hold_command(defs, s.eco, s.state, s.state.host()).is_empty(), "voll")
	var full: Interaction.Prompt = _resolve(s, t)
	assert_eq(full.action, Interaction.Action.CARRY_FULL)
	assert_eq(full.cap, "", "keine Taste, nur Hinweis")
	assert_eq([full.count, full.capacity], [3, 3])


func test_pickup_takes_from_the_aimed_pile() -> void:
	var s: GameSession = _session()
	_place(s, 60.0, 0.0, 1, 0)
	var aimed: int = _place(s, 61.6, 0.0, 1, 2, LogPiles.ART_PLANTATION)
	var far: int = _place(s, 95.0, 0.0, 1, 3, LogPiles.ART_PLANTATION)
	assert_true(s.apply(GameCommand.teleport(60.8, 0.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.pile_take(aimed, 1)).ok)
	assert_eq(HandLogs.cls_of(s.state.host().logs[0]), 2, "der angeschaute, nicht der nächste")
	assert_eq(s.state.progress.piles.hand_count(), 2)
	var res: CommandResult = s.apply(GameCommand.pile_take(far, 1))
	assert_eq(res.reason, HandLogs.TOO_FAR, "angeschaut, aber außer Reichweite des Spielers")
	assert_eq(s.apply(GameCommand.pile_take(999, 1)).reason, HandLogs.NOTHING, "unbekannter Polter")


## Der Polter liegt knapp außerhalb der Reichweite: nichts wird genommen; knapp innerhalb geht es.
func test_pile_pickup_checks_reach_of_the_pile_itself() -> void:
	var s: GameSession = _session()
	var reach: float = LogCommands.pile_reach(defs) + HandLogs.SLACK_M
	var out: int = _place(s, 60.0 + reach + 0.3, 0.0, 1, 2)
	assert_true(s.apply(GameCommand.teleport(60.0, 0.0, 0.0)).ok)
	assert_eq(s.apply(GameCommand.pile_take(out, 1)).reason, HandLogs.TOO_FAR)
	assert_eq(
		s.apply(GameCommand.pile_take(-1, 1)).reason, HandLogs.NOTHING, "keiner in Reichweite"
	)
	assert_eq(s.state.progress.piles.hand_count(), 1, "bleibt liegen")
	assert_eq(s.state.host().logs.size(), 0)
	var near: int = _place(s, 60.0 + reach - 0.2, 0.0, 1, 1, LogPiles.ART_PLANTATION)
	assert_true(s.apply(GameCommand.pile_take(near, 1)).ok)
	assert_eq(HandLogs.cls_of(s.state.host().logs[0]), 1, "der Polter in Reichweite")
	assert_eq(s.state.progress.piles.hand_count(), 1, "der ferne bleibt liegen")


func test_pile_commands_check() -> void:
	assert_eq(GameCommand.check(GameCommand.pile_take()), "", "ohne Argumente: nächster Polter")
	assert_eq(GameCommand.check(GameCommand.pile_take(7, 2)), "")
	var neg: Dictionary = GameCommand.pile_take(1, 1)
	neg["args"]["n"] = -3
	assert_eq(GameCommand.check(neg), "bad_count")
	var json: Variant = JSON.parse_string(JSON.stringify(GameCommand.pile_take(4, 1)))
	assert_eq(GameCommand.check(json), "", "übersteht JSON")
	assert_eq(GameCommand.check(GameCommand.pile_put()), "")
	assert_eq(GameCommand.check(GameCommand.pile_put(2)), "")
	assert_eq(GameCommand.check(GameCommand.plant(-3, 4, 224)), "")
	assert_eq(GameCommand.check(GameCommand.plant(0, 0, 225)), "bad_cell", "Platz 0..224")
	assert_eq(GameCommand.check(GameCommand.strike_plant(0, 0, -1)), "bad_cell")
	assert_eq(GameCommand.check(GameCommand.strike_plant(1, 2, 3)), "")
	var half: Dictionary = GameCommand.plant(1, 2, 3)
	(half["args"] as Dictionary).erase("cz")
	assert_eq(GameCommand.check(half), "bad_cell")


func test_trader_prompt_sells_with_preview_and_no_auto() -> void:
	var s: GameSession = _session()
	_place(s, 60.0, 0.0, 3, 2)
	assert_true(s.apply(GameCommand.teleport(60.2, 0.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.pile_take()).ok)
	var tt: Interaction.Target = Interaction.Target.of(Interaction.Kind.TRADER, 3.0)
	assert_eq(_resolve(s, tt).action, Interaction.Action.TRADER_EMPTY, "zu weit: kein Verkauf")
	var stand: Vector2 = defs.hand_logs.trader
	assert_true(s.apply(GameCommand.body(stand.x + 2.5, stand.y, 0.0)).ok)
	var p: Interaction.Prompt = _resolve(s, tt)
	assert_eq(p.action, Interaction.Action.SELL)
	assert_eq(p.count, 3)
	assert_gt(p.money, 0.0)
	var c0: float = s.state.capital
	var res: CommandResult = s.apply(Interaction.command(p, tt))
	assert_true(res.ok)
	assert_almost_eq(s.state.capital - c0, p.money, 1e-6, "Vorschau = Erlös")
	assert_eq(int(res.number("from_carry")), 3, "Übergabe: drei Stämme von der Trage")
	assert_eq(int(res.number("from_truck")), 0)
	assert_eq(_resolve(s, tt).action, Interaction.Action.TRADER_EMPTY, "Trage leer")


func test_sale_preview_includes_parked_truck_bed() -> void:
	var s: GameSession = _session()
	var stand: Vector2 = defs.hand_logs.trader
	assert_true(s.apply(GameCommand.debug("give_vehicle", 0.0, "pickup")).ok)
	assert_true(s.apply(GameCommand.place("pickup", stand.x + 5.0, stand.y, 0.0)).ok)
	s.state.host().truck_logs = PackedInt32Array([HandLogs.code(1, false), HandLogs.code(1, false)])
	s.state.host().logs = PackedInt32Array([HandLogs.code(0, false)])
	assert_true(s.apply(GameCommand.body(stand.x + 2.0, stand.y, 0.0)).ok)
	var pay: HandLogs.Payout = HandLogCommands.sale_preview(
		defs, s.eco, s.concession(), s.state, s.state.host()
	)
	assert_eq(pay.count, 3)
	assert_eq(s.state.host().truck_logs.size(), 2, "Vorschau ändert nichts")
	var res: CommandResult = s.apply(GameCommand.hand_drop(HandLogs.WHERE_TRADER))
	assert_eq([int(res.number("from_carry")), int(res.number("from_truck"))], [1, 2])
	assert_almost_eq(res.number("earned"), pay.money, 1e-6)


func test_vehicle_prompt_board_or_load() -> void:
	var s: GameSession = _session()
	var tv: Interaction.Target = Interaction.Target.of(Interaction.Kind.VEHICLE, 3.0)
	tv.id = "pickup"
	assert_true(_resolve(s, tv).is_empty(), "fremdes bzw. nicht besessenes Fahrzeug")
	assert_true(s.apply(GameCommand.debug("give_vehicle", 0.0, "pickup")).ok)
	assert_true(s.apply(GameCommand.place("pickup", 73.0, 0.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.teleport(70.5, 0.0, 0.0)).ok)
	var p: Interaction.Prompt = _resolve(s, tv)
	assert_eq(p.action, Interaction.Action.BOARD)
	assert_eq(p.name_key, defs.get_vehicle("pickup").name_key)
	assert_true(Interaction.command(p, tv).is_empty(), "Einsteigen baut die Welt, kein Befehl hier")
	s.state.host().logs = PackedInt32Array([HandLogs.code(1, false), HandLogs.code(1, false)])
	var load_p: Interaction.Prompt = _resolve(s, tv)
	assert_eq(load_p.action, Interaction.Action.LOAD_TRUCK, "mit Stämmen: erst umladen")
	assert_eq(load_p.count, 2)
	assert_true(s.apply(Interaction.command(load_p, tv)).ok)
	assert_eq(s.state.host().truck_logs.size(), 2)
	assert_eq(_resolve(s, tv).action, Interaction.Action.BOARD, "danach einsteigen")
	# Ohne Blickziel: das Fahrzeug in Reichweite als Ersatz.
	var near: Interaction.Prompt = _resolve(s, Interaction.Target.new(), "pickup")
	assert_eq(near.action, Interaction.Action.BOARD)


func test_info_prompts_and_no_prompt_in_vehicle() -> void:
	var s: GameSession = _session()
	var tm: Interaction.Target = Interaction.Target.of(Interaction.Kind.MACHINE, 5.0)
	tm.name_key = "PART_SAWMILL_NAME"
	tm.status_key = "MACHINE_STATUS_RUNNING"
	var p: Interaction.Prompt = _resolve(s, tm)
	assert_eq(p.action, Interaction.Action.INFO)
	assert_eq(p.key, "INTERACT_STATUS")
	assert_eq(p.cap, "")
	var tb: Interaction.Target = Interaction.Target.of(Interaction.Kind.BUILDING, 5.0)
	tb.name_key = "BLD_CANTEEN"
	assert_eq(_resolve(s, tb).key, "INTERACT_NAME")
	assert_true(s.apply(GameCommand.debug("give_vehicle", 0.0, "bulldozer")).ok)
	assert_true(s.apply(GameCommand.board("bulldozer")).ok)
	var tree: Interaction.Target = Interaction.Target.of(Interaction.Kind.TREE, 2.0)
	assert_true(_resolve(s, tree).is_empty(), "im Fahrzeug gelten die Fahrzeug-Hinweise")


func test_prompt_same_as() -> void:
	var a: Interaction.Prompt = Interaction.Prompt.new()
	var b: Interaction.Prompt = Interaction.Prompt.new()
	assert_true(a.same_as(b))
	b.count = 2
	assert_false(a.same_as(b))
	assert_false(a.same_as(null))


# --- Übergabe ------------------------------------------------------------------------------


func test_handover_timeline() -> void:
	var h: SaleHandover = SaleHandover.of(3, 0, 42.0)
	assert_eq(h.count(), 3)
	assert_eq(h.departed(0.0), 1, "der erste hebt sofort ab")
	assert_eq(h.carry_left(0.0), 2)
	assert_eq(h.landed(0.0), 0)
	assert_eq(h.phase(0.1), SaleHandover.Phase.FLYING)
	var second: float = h.depart_at(1) + 0.01
	assert_eq(h.carry_left(second), 1, "der dritte liegt noch auf der Trage")
	assert_almost_eq(h.flight(1, second), 0.01 / SaleHandover.FLIGHT_S, 1e-5)
	assert_eq(h.landed(second), 0, "die Stämme fliegen als Kette")
	assert_eq(h.landed(h.land_at(0) + 0.01), 1)
	assert_eq(h.flight(2, 0.0), -1.0)
	assert_eq(h.landed(h.last_landing()), 3)
	assert_eq(h.carry_left(h.last_landing()), 0)
	assert_eq(h.phase(h.last_landing() + 0.01), SaleHandover.Phase.WEIGHING)
	assert_eq(h.phase(h.pay_at() + 0.01), SaleHandover.Phase.PAYING)
	assert_eq(h.phase(h.duration()), SaleHandover.Phase.DONE)
	assert_lt(h.coin_flight(0, h.pay_at() - 0.01), 0.0)
	assert_gte(h.coin_flight(h.coins() - 1, h.duration()), 1.0 - 1e-5, "alle Münzen angekommen")


func test_handover_long_train_is_capped_and_ordered() -> void:
	var h: SaleHandover = SaleHandover.of(15, 20, 1.0)
	assert_eq(h.count(), 35)
	assert_lte(h.depart_at(34), SaleHandover.MAX_TRAIN_S + 1e-5, "Übergabe bleibt kurz")
	assert_true(h.is_carry(14))
	assert_false(h.is_carry(15), "danach die Pritsche")
	var last: int = -1
	for i: int in 60:
		var n: int = h.departed(0.05 * i)
		assert_gte(n, last, "monoton")
		last = n
	assert_eq(h.coins(), SaleHandover.MAX_COINS)
	assert_eq(SaleHandover.of(0, 0, 0.0).landed(5.0), 0)


func test_handover_arc() -> void:
	var a: Vector3 = Vector3(0.0, 1.0, 0.0)
	var b: Vector3 = Vector3(4.0, 0.5, 0.0)
	assert_eq(SaleHandover.arc(a, b, 0.0), a)
	assert_true(SaleHandover.arc(a, b, 1.0).is_equal_approx(b))
	var top: Vector3 = SaleHandover.arc(a, b, 0.5)
	assert_almost_eq(top.x, 2.0, 1e-5)
	assert_gt(top.y, 1.0 + SaleHandover.ARC_BASE, "Bogen über der höheren Endhöhe")


# --- Einlegen per E (Fabrik-Umbau Paket B) -------------------------------------------------


## Spielstand mit Annahme, Säge und Lager; der Spieler steht vor der Annahme.
func _works_session() -> Array:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e5
	st.refinement_level = 1
	var s: GameSession = GameSession.new(defs, st, 5)
	var line: FactoryChain.Line = FactoryChain.basic_line(s, 60, -38)
	assert_eq(line.error, "")
	return [s, line]


func _works_target(id: int) -> Interaction.Target:
	var t: Interaction.Target = Interaction.Target.of(Interaction.Kind.WORKS_PART, 3.0)
	t.id = str(id)
	t.name_key = "PART_INTAKE_NAME"
	return t


func _stand_at(s: GameSession, id: int, dist: float) -> PlayerState:
	var part: FactoryMap.Part = s.state.works.map.part(id)
	var c: Vector2i = FactoryMap.center_m(defs.factory3.part(part.type), part)
	var at: Vector2 = FactoryWorks.to_world(Vector2(c))
	var me: PlayerState = s.state.host()
	me.x = at.x - dist
	me.z = at.y
	return me


func test_insert_prompt_needs_logs_and_reach() -> void:
	var made: Array = _works_session()
	var s: GameSession = made[0]
	var line: FactoryChain.Line = made[1]
	var me: PlayerState = _stand_at(s, line.intake, 3.0)
	var t: Interaction.Target = _works_target(line.intake)
	var p: Interaction.Prompt = _resolve(s, t)
	assert_eq(p.action, Interaction.Action.INFO, "ohne Stämme nur der Name")
	me.logs = PackedInt32Array([HandLogs.code(0, false), HandLogs.code(1, false)])
	p = _resolve(s, t)
	assert_eq(p.action, Interaction.Action.WORKS_INSERT)
	assert_eq(p.cap, "E")
	assert_eq(p.key, "INTERACT_INSERT")
	assert_eq(p.count, 2)
	assert_eq(p.more, 1, "Halten legt den Rest nacheinander ein")
	var cmd: Dictionary = Interaction.command(p, t)
	assert_eq(str(cmd["type"]), GameCommand.FACTORY_INSERT)
	assert_eq(GameCommand.arg_int(cmd, "id"), line.intake)
	me.x -= 40.0
	assert_eq(_resolve(s, t).action, Interaction.Action.INFO, "außer Reichweite nur der Name")


func test_insert_applies_to_machine_and_goods_to_store() -> void:
	var made: Array = _works_session()
	var s: GameSession = made[0]
	var line: FactoryChain.Line = made[1]
	var me: PlayerState = _stand_at(s, line.saw, 3.0)
	me.logs = PackedInt32Array([HandLogs.code(0, false)])
	var ts: Interaction.Target = _works_target(line.saw)
	var p: Interaction.Prompt = _resolve(s, ts)
	assert_eq(p.action, Interaction.Action.WORKS_INSERT, "auch an der Maschine")
	assert_true(s.apply(Interaction.command(p, ts)).ok)
	assert_eq(me.logs.size(), 0)
	# Lager: Waren der Trage hinein, Stämme dort nicht.
	_stand_at(s, line.store, 3.0)
	var tl: Interaction.Target = _works_target(line.store)
	tl.good = ""
	me.logs = PackedInt32Array([HandLogs.code(0, false)])
	assert_ne(
		_resolve(s, tl).action, Interaction.Action.WORKS_INSERT, "Stämme gehören nicht ins Lager"
	)
	me.logs = PackedInt32Array()
	me.goods = {"planks": [2, 1.0]}
	p = _resolve(s, tl)
	assert_eq(p.alt_action, Interaction.Action.WORKS_INSERT, "F legt ein")
	assert_eq(p.alt_key, "INTERACT_INSERT_ALT")
	assert_eq(p.alt_count, 2)
	assert_ne(p.action, Interaction.Action.WORKS_INSERT, "E legt nicht ein")
	assert_true(s.apply(Interaction.alt_command(p, tl)).ok)
	assert_eq(s.state.works.sim.store_count(line.store), 2)


## Regression F7.1: Mit Brettern auf der Trage nimmt E am Lager weiter Ware heraus (statt sie
## zurückzulegen); F legt ein.
func test_store_e_takes_even_with_goods_on_the_carrier() -> void:
	var made: Array = _works_session()
	var s: GameSession = made[0]
	var line: FactoryChain.Line = made[1]
	var me: PlayerState = _stand_at(s, line.store, 3.0)
	var sim: FactorySim = s.state.works.sim
	assert_eq(sim.store_add(line.store, "planks", 12, 0), 12)
	var tl: Interaction.Target = _works_target(line.store)
	tl.good = "planks"
	var p: Interaction.Prompt = _resolve(s, tl)
	assert_eq(p.action, Interaction.Action.WORKS_TAKE)
	assert_eq(p.cap, "E")
	assert_eq(p.alt_action, Interaction.Action.NONE, "nichts zum Einlegen")
	assert_true(s.apply(Interaction.command(p, tl)).ok)
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	var cap: int = HandLogCommands.capacity(defs, m, s.state, me)
	assert_eq(
		FactoryCarry.count(me), mini(Interaction.WORKS_TAKE_QTY, cap), "E nimmt bis zur Trage"
	)
	# Mit Brettern in der Hand (noch Platz) nimmt E weiter, F legt ein.
	me.goods = {"planks": [1, 1.0]}
	p = _resolve(s, tl)
	assert_eq(p.action, Interaction.Action.WORKS_TAKE, "mit Brettern in der Hand weiter Entnehmen")
	assert_eq(p.alt_action, Interaction.Action.WORKS_INSERT, "dazu F: Einlegen")
	assert_true(s.apply(Interaction.command(p, tl)).ok)
	assert_eq(FactoryCarry.count(me), cap)


func test_store_with_full_carrier_shows_full() -> void:
	var made: Array = _works_session()
	var s: GameSession = made[0]
	var line: FactoryChain.Line = made[1]
	var me: PlayerState = _stand_at(s, line.store, 3.0)
	s.state.works.sim.store_add(line.store, "planks", 5, 0)
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	var cap: int = HandLogCommands.capacity(defs, m, s.state, me)
	me.goods = {"planks": [cap, 1.0]}
	var tl: Interaction.Target = _works_target(line.store)
	tl.good = "planks"
	var p: Interaction.Prompt = _resolve(s, tl)
	assert_eq(p.action, Interaction.Action.CARRY_FULL)
	assert_eq(p.alt_action, Interaction.Action.WORKS_INSERT)


## Regression F7.2: Der Holzankauf verkauft auch Bretter allein (E, Vorschau = Erlös).
func test_trader_sells_planks_alone() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	var stand: Vector2 = defs.hand_logs.trader
	assert_true(s.apply(GameCommand.body(stand.x + 2.5, stand.y, 0.0)).ok)
	me.goods = {"planks": [5, 2.5]}
	var tt: Interaction.Target = Interaction.Target.of(Interaction.Kind.TRADER, 3.0)
	var p: Interaction.Prompt = _resolve(s, tt)
	assert_eq(p.action, Interaction.Action.SELL)
	assert_eq(p.key, "INTERACT_SELL_GOODS")
	assert_eq(p.count, 5)
	assert_eq(p.goods, 5)
	assert_gt(p.money, 0.0)
	var c0: float = s.state.capital
	var cmd: Dictionary = Interaction.command(p, tt)
	assert_eq(str(cmd["type"]), GameCommand.SHOP_SELL)
	assert_true(s.apply(cmd).ok)
	assert_almost_eq(s.state.capital - c0, p.money, 1e-6, "Vorschau = Erlös")
	assert_true(me.goods.is_empty())
	assert_eq(_resolve(s, tt).action, Interaction.Action.TRADER_EMPTY)


func test_intake_prompt_shows_fill_without_logs() -> void:
	var made: Array = _works_session()
	var s: GameSession = made[0]
	var line: FactoryChain.Line = made[1]
	_stand_at(s, line.intake, 3.0)
	var p: Interaction.Prompt = _resolve(s, _works_target(line.intake))
	assert_eq(p.action, Interaction.Action.INFO)
	assert_eq(p.key, "INTERACT_INTAKE_STATUS")
	assert_eq(p.capacity, defs.factory3.part("intake").buffer)
