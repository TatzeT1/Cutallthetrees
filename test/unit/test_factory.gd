extends GutTest
## Werk und Ökonomie (M5.7 Teil 1, `docs/HOLZWIRTSCHAFT.md` 2.2, 4.6, 9): Preisformel mit
## Fremdvergabe, Schichtmeldung, Kauf und Erstattung, Befehle über GameSession, Musterwerke,
## Interim-Ausbau, Spielstand v6 mit Migration, Tick-Teilung und Offline (Assert F10).

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const T0: float = 1_795_000_000.0
const EPS: float = 1e-9

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()
	defs.factory3.active = false  # alter Werkspfad F2 (Paket D: F3 ist Standard)


## Spielstand mit Veredelung [param level], genug Geld und etwas Produktion.
func _state(level: int, capital: float = 1.0e15) -> GameState:
	var s: GameState = GameState.new_game(defs)
	s.refinement_level = level
	s.capital = capital
	s.bought["p1"] = 50
	s.bought["p2"] = 20
	s.felled = 1.0e6
	Factory.refresh(defs, s)
	return s


func _session(level: int, capital: float = 1.0e15) -> GameSession:
	var s: GameState = _state(level, capital)
	var gs: GameSession = GameSession.new(defs, s, 5)
	return gs


func test_price_all_u_one_is_bit_identical_to_old_price() -> void:
	var s: GameState = _state(9)
	var m: Economy.Modifiers = Economy.new(defs).modifiers(s)
	for level: int in defs.refinements.size():
		s.refinement_level = level
		s.factory.u.fill(1.0)
		var old: float = defs.refinements[level].price_per_tree * m.price_mult
		assert_eq(Factory.price(defs, s, m.price_mult), old, "Stufe %d bitgleich" % level)
		assert_eq(Economy.new(defs).price_per_tree(s, m), old)
		assert_eq(Factory.depth(defs, s), 1.0)


func test_price_without_factory_uses_outsourcing() -> void:
	var s: GameState = _state(2)
	s.factory.u.fill(0.0)
	s.factory.u[0] = 1.0
	var p: Array[float] = []
	for i: int in 3:
		p.append(defs.refinements[i].price_per_tree)
	var o: PackedFloat64Array = defs.factory.outsourcing
	var want: float = p[0] + (p[1] - p[0]) * o[1] + (p[2] - p[1]) * o[2]
	assert_almost_eq(Factory.price(defs, s, 1.0), want, 1e-12)
	assert_almost_eq(Factory.price_without_factory(defs, 2), want, 1e-12)
	s.factory.u[1] = 1.0
	s.factory.u[2] = 0.5
	var half: float = p[0] + (p[1] - p[0]) + (p[2] - p[1]) * (o[2] + (1.0 - o[2]) * 0.5)
	assert_almost_eq(Factory.price(defs, s, 2.0), 2.0 * half, 1e-9, "mit price_mult")
	assert_almost_eq(Factory.depth(defs, s), half / p[2], 1e-12)


func test_latch_sets_utilisation_from_capacity_and_world_rate() -> void:
	var s: GameState = _state(3)
	s.factory.cap = PackedFloat64Array([0, 80, 40, 20, 0, 0, 0, 0, 0, 0])
	Factory.latch(defs, s, 40.0)
	assert_eq(s.factory.u[0], 1.0)
	assert_eq(s.factory.u[1], 1.0, "gekappt bei 1")
	assert_eq(s.factory.u[2], 1.0)
	assert_eq(s.factory.u[3], 0.5)
	assert_eq(s.factory.u[9], s.factory.u[8], "u_9 = u_8")
	assert_eq(s.factory.latch_left_s, defs.factory.latch_s)
	Factory.latch(defs, s, 0.0)
	assert_eq(s.factory.u[3], 1.0, "ohne Weltrate: volle Auslastung (keine Division durch 0)")


func test_world_stems_use_concession_without_events() -> void:
	var s: GameState = _state(3)
	s.factory.cap = PackedFloat64Array([0, 1e9, 1e9, 30.0, 0, 0, 0, 0, 0, 0])
	var eco: Economy = Economy.new(defs)
	var conc: Concession = Concession.from_defs(defs)
	var lpt: float = defs.progress.haulers.logs_per_tree
	var ws: float = Factory.world_stems(conc, eco.trees_per_second(s), s.felled, lpt)
	assert_gt(ws, 0.0)
	eco.factory_latch(s)
	var u3: float = s.factory.u[3]
	assert_almost_eq(u3, minf(1.0, 30.0 / ws), 1e-12, "u = cap / wS")
	s.inspector_bonus_s = 10.0
	eco.factory_latch(s)
	assert_eq(s.factory.u[3], u3, "Bestechungs-Bonus zählt nicht")
	var fixture: Defs = Fixture.minimal_defs()
	var e2: Economy = Economy.new(fixture)
	var g: GameState = GameState.new_game(fixture)
	e2.factory_latch(g)
	assert_eq(g.factory.latch_left_s, 0.0, "ohne Werk keine Schichtmeldung")


func test_place_pays_and_remove_refunds_symmetrically() -> void:
	var s: GameState = _state(2, 1.0e9)
	var before: float = s.capital
	var e1: FactoryLayout.Entity = FactoryLayout.Entity.make("sawmill", 0, 0)
	assert_eq(Factory.place(defs, s, e1), "")
	var c1: float = before - s.capital
	assert_almost_eq(c1, defs.factory.part("sawmill").base_cost, 1e-6)
	assert_eq(Factory.place(defs, s, FactoryLayout.Entity.make("sawmill", 4, 0)), "")
	assert_almost_eq(Factory.next_cost(defs, s, "sawmill"), c1 * 1.21, 1e-6, "×1,1 je Stück")
	assert_eq(Factory.remove_at(defs, s, 4, 1, 0), "")
	assert_eq(Factory.remove_at(defs, s, 0, 0, 0), "")
	assert_almost_eq(s.capital, before, 1e-6, "Kauf und Abriss exakt symmetrisch")
	assert_almost_eq(s.factory.spent, 0.0, 1e-6)
	assert_eq(Factory.remove_at(defs, s, 0, 0, 0), Factory.NOT_FOUND)
	assert_eq(Factory.refund_value(defs, s, "sawmill"), 0.0)


func test_place_rejections() -> void:
	var s: GameState = _state(1, 100.0)
	var why: String = Factory.place(defs, s, FactoryLayout.Entity.make("carpentry", 0, 0))
	assert_eq(why, FactoryLayout.LOCKED, "Tischlerei erst mit Tropenholz")
	why = Factory.place(defs, s, FactoryLayout.Entity.make("sawmill", 39, 0))
	assert_eq(why, FactoryLayout.OUT_OF_AREA)
	why = Factory.place(defs, s, FactoryLayout.Entity.make("sawmill", 0, 0, 0, "", 1))
	assert_eq(why, FactoryLayout.BAD_LEVEL, "Etagen erst in Teil 6")
	why = Factory.place(defs, s, FactoryLayout.Entity.make("laser", 0, 0))
	assert_eq(why, FactoryLayout.UNKNOWN_PART)
	s.capital = 0.0
	why = Factory.place(defs, s, FactoryLayout.Entity.make("sawmill", 0, 0))
	assert_eq(why, Factory.TOO_EXPENSIVE)
	assert_eq(Factory.place(defs, s, FactoryLayout.Entity.make("intake", 0, 0)), "", "gratis")
	why = Factory.place(defs, s, FactoryLayout.Entity.make("belt", 1, 1))
	assert_eq(why, FactoryLayout.OCCUPIED)
	why = Factory.place(defs, s, FactoryLayout.Entity.make("belt", 5, 5, 0, "x"))
	assert_eq(why, FactoryLayout.BAD_RECIPE)
	var s0: GameState = _state(0)
	assert_eq(
		Factory.place(defs, s0, FactoryLayout.Entity.make("intake", 0, 0)),
		FactoryLayout.LOCKED,
		"vor Bauholz kein Gelände"
	)


func test_configure_recipe_and_shift() -> void:
	var s: GameState = _state(2)
	assert_eq(Factory.place(defs, s, FactoryLayout.Entity.make("carpentry", 0, 0)), "")
	assert_eq(Factory.configure(defs, s, 1, 1, 0, "chair", 150), "")
	var e: FactoryLayout.Entity = s.factory.entity_at(defs.factory, 0, 0)
	assert_eq(e.recipe, "chair")
	assert_eq(e.shift, 150)
	assert_eq(Factory.configure(defs, s, 0, 0, 0, "saw", 0), FactoryLayout.BAD_RECIPE)
	assert_eq(
		Factory.configure(defs, s, 0, 0, 0, "", 250), FactoryLayout.BAD_SHIFT, "250 % erst P7"
	)
	assert_eq(Factory.configure(defs, s, 9, 9, 0, "", 0), Factory.NOT_FOUND)


func test_belt_entities_build_l_path() -> void:
	var cells: Array[FactoryLayout.Entity] = Factory.belt_entities(0, 0, 3, 2, 0, 0)
	assert_eq(cells.size(), 6)
	assert_eq(cells[0].rot, 3, "erst nach +x")
	assert_eq(cells[3].recipe, "l", "Kurve nach oben: Gut kommt von links")
	assert_eq(cells[5].rot, 0)
	assert_eq(Factory.belt_entities(0, 0, 70, 0, 0, 0).size(), 0, "zu lang")
	var path: Array[Vector2i] = FactoryLayout.l_path(0, 0, 2, 2, 1)
	assert_eq(path[1], Vector2i(0, 1), "erst y")
	assert_eq(FactoryLayout.rot_for(Vector2i(-1, 0)), 1)
	assert_eq(FactoryLayout.rot_for(Vector2i(1, 1)), -1)
	assert_eq(FactoryLayout.rotate(Vector2i(1, 2), 1), Vector2i(-2, 1))


func test_commands_through_session() -> void:
	var gs: GameSession = _session(1, 1.0e6)
	var r: CommandResult = gs.apply(GameCommand.factory_place("intake", 0, 0))
	assert_true(r.ok, r.reason)
	assert_eq(GameEvent.type_of(r.events[0]), GameEvent.FACTORY)
	assert_true(gs.apply(GameCommand.factory_belt(0, 2, 0, 2, 0, 0)).ok)
	assert_true(gs.apply(GameCommand.factory_place("sawmill", 0, 3)).ok)
	assert_true(gs.apply(GameCommand.factory_belt(0, 5, 0, 5)).ok)
	assert_true(gs.apply(GameCommand.factory_place("dock", 0, 6)).ok)
	assert_true(gs.apply(GameCommand.factory_place("power_wood", 2, 3, 3)).ok)
	assert_almost_eq(gs.state.factory.cap[1], 40.0, 1e-9, "Fluss nach jeder Änderung")
	assert_gt(gs.state.factory.u[1], 0.0, "Schichtmeldung nach der Änderung")
	var bad: CommandResult = gs.apply(GameCommand.factory_place("sawmill", 0, 3))
	assert_false(bad.ok)
	assert_eq(bad.reason, FactoryLayout.OCCUPIED)
	assert_true(gs.apply(GameCommand.factory_config(0, 3, "", 100)).ok)
	var rm: CommandResult = gs.apply(GameCommand.factory_remove_rect(0, 5, 1, 6))
	assert_true(rm.ok)
	assert_eq(rm.number("removed"), 2.0)
	assert_eq(gs.state.factory.cap[1], 0.0, "ohne Rampe blockiert die Säge")
	assert_false(gs.apply(GameCommand.factory_remove(30, 30)).ok)
	assert_eq(GameCommand.check(GameCommand.factory_place("intake", 1 << 20, 0)), "bad_cell")
	var bp: CommandResult = gs.apply(GameCommand.factory_blueprint("model:nirgends:full"))
	assert_eq(bp.reason, Factory.NOT_FOUND)


func test_blueprint_command_is_additive_and_paid() -> void:
	var gs: GameSession = _session(1, 1.0e9)
	var id: String = Factory.blueprint_id(defs, 1, Factory.SIZE_BASE)
	var cost: float = Factory.blueprint_cost(defs, gs.state, id)
	assert_gt(cost, 0.0)
	var before: float = gs.state.capital
	assert_true(gs.apply(GameCommand.factory_blueprint(id)).ok)
	assert_almost_eq(before - gs.state.capital, cost, 1e-6)
	assert_eq(Factory.blueprint_cost(defs, gs.state, id), 0.0, "steht schon")
	var again: CommandResult = gs.apply(GameCommand.factory_blueprint(id))
	assert_eq(again.reason, Factory.NOTHING_TO_DO)
	var full: String = Factory.blueprint_id(defs, 1, Factory.SIZE_FULL)
	assert_true(gs.apply(GameCommand.factory_blueprint(full)).ok, "Vollausbau ergänzt nur")
	assert_true(gs.state.factory.cap[1] >= 150.0)
	assert_eq(gs.state.factory.phi, 1.0)


func test_blueprint_rejects_when_blocked() -> void:
	var gs: GameSession = _session(1, 1.0e9)
	var cells: Array[FactoryLayout.Entity] = Factory.blueprint_cells(defs, "model:lumber:base")
	var first: FactoryLayout.Entity = cells[0]
	assert_true(gs.apply(GameCommand.factory_place("belt", first.x, first.y)).ok)
	var r: CommandResult = gs.apply(GameCommand.factory_blueprint("model:lumber:base"))
	assert_eq(r.reason, FactoryLayout.OCCUPIED, "ersetzt nie etwas")
	assert_eq(Factory.blueprint_cells(defs, "model:lumber:huge").size(), 0)
	assert_eq(Factory.blueprint_cells(defs, "kaputt").size(), 0)


func test_interim_autobuild_after_refinement_purchase() -> void:
	var s: GameState = _state(0, 1.0e6)
	s.bought["p2"] = 1
	var gs: GameSession = GameSession.new(defs, s, 5)
	var r: CommandResult = gs.apply(GameCommand.buy_node("lumber"))
	assert_true(r.ok, "Bauholz gekauft")
	assert_eq(gs.state.refinement_level, 1)
	assert_gt(gs.state.factory.entities.size(), 0, "Musterwerk (Grundausbau) gesetzt")
	assert_gt(gs.state.factory.u[1], 0.0)
	assert_lt(gs.state.factory.cap[1], 150.0, "erst der Grundausbau")
	gs.state.capital = 1.0e9
	gs.advance(11.0)
	assert_true(gs.state.factory.cap[1] >= 150.0, "Vollausbau nachgezogen")


func test_tick_split_with_factory_is_bit_identical() -> void:
	var a: GameState = _state(3)
	assert_eq(Factory.place_cells(defs, a, Factory.blueprint_cells(defs, "model:palmoil:full")), "")
	Factory.refresh(defs, a)
	Economy.new(defs).factory_latch(a)
	var b: GameState = a.copy()
	var sa: Simulation = Simulation.new(defs, 3)
	var sb: Simulation = Simulation.new(defs, 3)
	sa.rng = a.rng
	sb.rng = b.rng
	sa.tick(a, 60.0)
	for i: int in 600:
		sb.tick(b, Simulation.TICK_DT)
	assert_almost_eq(a.felled, b.felled, a.felled * 1e-12, "F10: 60 s = 600 × 0,1 s")
	assert_almost_eq(a.capital, b.capital, absf(a.capital) * 1e-12)
	assert_eq(a.factory.u, b.factory.u, "gleiche Schichtmeldungen")


func test_latch_runs_every_ten_seconds_live() -> void:
	var s: GameState = _state(3)
	s.factory.cap = PackedFloat64Array([0, 1e9, 1e9, 1e9, 0, 0, 0, 0, 0, 0])
	s.factory.u.fill(0.0)
	var sim: Simulation = Simulation.new(defs, 1)
	sim.tick(s, 5.0)
	assert_eq(s.factory.u[1], 0.0, "vor der Schichtmeldung konstant")
	sim.tick(s, 6.0)
	assert_eq(s.factory.u[1], 1.0, "nach 10 s gemeldet")
	assert_lt(sim.time_to_next_event(s), defs.factory.latch_s + 1e-6)


func test_offline_tracks_world_rate_in_latch_chunks() -> void:
	var s: GameState = _state(3)
	assert_eq(Factory.place_cells(defs, s, Factory.blueprint_cells(defs, "model:palmoil:base")), "")
	Factory.refresh(defs, s)
	s.factory.u.fill(0.0)
	s.last_saved_unix = T0
	var sim: Simulation = Simulation.new(defs, 1)
	var r: Simulation.OfflineResult = sim.apply_offline(s, T0 + 7200.0)
	assert_eq(r.seconds_counted, 7200.0)
	assert_gt(s.factory.u[1], 0.0, "offline gemeldet")
	assert_gt(r.earned, 0.0)
	# Dasselbe ohne Werk: kein Abschnitt, Ergebnis wie vor M5.7 (eine geschlossene Form).
	var e: GameState = _state(3)
	e.last_saved_unix = T0
	var r2: Simulation.OfflineResult = sim.apply_offline(e, T0 + 7200.0)
	assert_gt(r.earned, r2.earned, "Werk bringt offline mehr")


func test_save_v6_roundtrip_keeps_factory_and_digest() -> void:
	var s: GameState = _state(3)
	assert_eq(Factory.place_cells(defs, s, Factory.blueprint_cells(defs, "model:palmoil:base")), "")
	Factory.refresh(defs, s)
	Economy.new(defs).factory_latch(s)
	s.terrain_edits = [[1, 2, 3, "AAAA"]]
	s.hand_logs.delivered = 5
	s.bourse_rng.randf()
	var text: String = SaveCodec.serialize(s, T0)
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, T0)
	assert_true(back.ok, back.error)
	assert_eq(back.state.version, GameState.SAVE_VERSION)
	assert_eq(back.state.factory.entities.size(), s.factory.entities.size())
	assert_eq(back.state.factory.u, s.factory.u, "Auslastung bleibt (kein Neuberechnen beim Laden)")
	assert_eq(back.state.bourse_rng.state, s.bourse_rng.state, "eigener RNG der Waldbörse")
	assert_eq(back.state.hand_logs.delivered, 5)
	assert_eq(back.state.terrain_edits.size(), 1)
	assert_eq(back.state.digest(), s.digest(), "Rundlauf bitgleich (Digest)")
	assert_eq(back.state.copy().factory.cap, s.factory.cap, "Kopie ohne Spieldaten behält cap")


func test_migration_v5_to_v6_grants_blueprints() -> void:
	var s: GameState = _state(3, 5000.0)
	var d: Dictionary = SaveCodec.encode(s, T0)
	d["version"] = 5
	d.erase("factory")
	d.erase("bourse")
	d.erase(SaveCodec.EXACT_KEY)
	var r: SaveCodec.DecodeResult = SaveCodec.decode(d, defs, T0)
	assert_true(r.ok)
	assert_true(r.migrated)
	var st: GameState = r.state
	assert_false(st.factory.grant, "Marke eingelöst")
	assert_true(st.factory.granted_now)
	for k: int in range(1, 4):
		assert_true(st.factory.cap[k] >= 150.0, "Vollausbau Stufe %d übergeben" % k)
	assert_almost_eq(st.capital, 5000.0, 1e-9, "kostenlos (Bestandsschutz)")
	assert_eq(st.factory.u[1], 1.0, "gleich gemeldet")
	var gs: GameSession = GameSession.start(defs, st, T0)
	assert_false(st.factory.granted_now, "Ticker-Meldung beim Start")
	assert_not_null(gs)
	# Geschenkte Teile bringen beim Abriss kein Geld (kein Geld-Exploit).
	var cap_before: float = gs.state.capital
	var rm: CommandResult = gs.apply(GameCommand.factory_remove_rect(0, 0, 127, 127))
	assert_true(rm.ok, "alles abgerissen")
	assert_eq(gs.state.factory.entities.size(), 0)
	assert_eq(gs.state.capital, cap_before, "keine Erstattung für Geschenktes")
	assert_true(gs.state.factory.spent >= 0.0)
	assert_true(gs.state.factory.free.is_empty(), "geschenkte Stücke verbraucht")
	var raw: Dictionary = SaveCodec.migrate({"version": 5})
	var fac: Dictionary = raw["factory"]
	assert_eq(fac, {"grant": true})


func test_sanitize_drops_and_refunds_invalid_parts() -> void:
	var s: GameState = _state(1, 0.0)
	s.factory.add(FactoryLayout.Entity.make("intake", 0, 0))
	s.factory.add(FactoryLayout.Entity.make("intake", 1, 1))  # überlappt
	s.factory.add(FactoryLayout.Entity.make("bourse", 10, 10))  # gesperrt
	s.factory.add(FactoryLayout.Entity.make("unbekannt", 20, 20))
	s.factory.spent = 1.0e9
	var refund: float = Factory.sanitize(defs, s)
	assert_eq(s.factory.entities.size(), 1)
	assert_gt(refund, 0.0, "verworfen und erstattet")
	assert_eq(s.capital, refund)
	# Nie mehr erstatten, als bezahlt wurde (manipulierter Spielstand).
	var t: GameState = _state(1, 0.0)
	t.factory.add(FactoryLayout.Entity.make("intake", 0, 0))
	t.factory.add(FactoryLayout.Entity.make("bourse", 10, 10))
	t.factory.spent = 0.0
	assert_eq(Factory.sanitize(defs, t), 0.0, "nichts bezahlt, nichts erstattet")
	assert_eq(t.capital, 0.0)


func test_layout_dict_roundtrip_and_tolerance() -> void:
	var l: FactoryLayout = FactoryLayout.new()
	l.add(FactoryLayout.Entity.make("sawmill", 3, 4, 1, "saw"))
	l.u[2] = 0.5
	l.spent = 12.0
	var back: FactoryLayout = FactoryLayout.from_dict(l.to_dict())
	assert_eq(back.entities.size(), 1)
	assert_true(back.entities[0].same_as(l.entities[0]))
	assert_eq(back.u[2], 0.5)
	assert_eq(back.spent, 12.0)
	var broken: FactoryLayout = FactoryLayout.from_dict(
		{"entities": [[1, 2], "x", [1.5, 0, 0, "belt", 0, "", 100]], "u": ["a", 7.0], "spent": -4}
	)
	assert_eq(broken.entities.size(), 0, "kaputte Zellen verworfen")
	assert_eq(broken.u[1], 1.0, "geklemmt")
	assert_eq(broken.spent, 0.0)
	assert_eq(FactoryLayout.from_dict("kaputt").entities.size(), 0)
	assert_null(FactoryLayout.Entity.from_array([1, 2, 3]))
	l.clear()
	assert_eq(l.count("sawmill"), 0)


func test_free_parts_are_removed_first_and_paid_ones_refunded() -> void:
	var s: GameState = _state(1, 1.0e9)
	var cells: Array[FactoryLayout.Entity] = Factory.blueprint_cells(defs, "model:lumber:base")
	assert_eq(Factory.place_cells(defs, s, cells, false), "", "geschenkt")
	var saws: int = s.factory.count("sawmill")
	var gifted: int = s.factory.free.get("sawmill", 0)
	assert_eq(gifted, saws)
	assert_eq(Factory.refund_value(defs, s, "sawmill"), 0.0)
	var cap0: float = s.capital
	var corner: int = Factory.area(defs, s) - 4
	var e: FactoryLayout.Entity = FactoryLayout.Entity.make("sawmill", corner, corner)
	assert_eq(Factory.place(defs, s, e), "", "eine Säge gekauft")
	var paid: float = cap0 - s.capital
	assert_gt(paid, 0.0)
	assert_almost_eq(Factory.refund_value(defs, s, "sawmill"), paid, 1e-3)
	assert_eq(Factory.remove_at(defs, s, corner, corner, 0), "")
	assert_almost_eq(s.capital, cap0, 1e-6, "gekauftes Stück voll erstattet")
	var d: Dictionary = s.factory.to_dict()
	var back_free: Dictionary = FactoryLayout.from_dict(d).free
	var cur_free: Dictionary = s.factory.free
	assert_eq(back_free, cur_free, "free im Spielstand")
	assert_almost_eq(s.factory.spent, 0.0, 1e-6)


func test_remove_rect_huge_is_fast_and_clipped() -> void:
	var s: GameState = _state(2, 1.0e9)
	assert_eq(Factory.place_cells(defs, s, Factory.blueprint_cells(defs, "model:lumber:base")), "")
	var n: int = s.factory.entities.size()
	var t0: int = Time.get_ticks_msec()
	assert_eq(Factory.remove_rect(defs, s, -4096, -4096, 4096, 4096, 0), n)
	assert_lt(Time.get_ticks_msec() - t0, 500, "über die Teile, nicht über die Fläche")
	assert_eq(Factory.remove_rect(defs, s, -4096, -4096, 4096, 4096, 0), 0)
	assert_eq(Factory.remove_rect(defs, s, 0, 0, 10, 10, 3), 0, "Ebene außerhalb")


func test_interim_skips_blocked_blueprint() -> void:
	var s: GameState = _state(2, 1.0e9)
	var first: FactoryLayout.Entity = Factory.blueprint_cells(defs, "model:lumber:base")[0]
	# Fremdes Teil auf einer Zelle des Grundausbaus von Stufe 1.
	var blocker: FactoryLayout.Entity = FactoryLayout.Entity.make(
		"belt", first.x, first.y, posmod(first.rot + 1, 4)
	)
	if first.type == "belt":
		blocker = FactoryLayout.Entity.make("intake", first.x, first.y)
	assert_eq(Factory.place(defs, s, blocker), "")
	assert_false(Factory.blueprint_fits(defs, s, "model:lumber:base", s.capital))
	var id: String = Factory.interim_target(defs, s)
	assert_ne(id, "model:lumber:base", "blockiertes Musterwerk übersprungen")
	assert_eq(id, Factory.blueprint_id(defs, 2, Factory.SIZE_BASE), "Grundausbau Stufe 2")
	var gs: GameSession = GameSession.new(defs, s, 5)
	gs.advance(0.2)
	assert_true(
		Factory.missing_cells(defs, gs.state, Factory.blueprint_cells(defs, id)).is_empty(),
		"Stufe 2 trotzdem gesetzt"
	)


func test_interim_timer_in_save_keeps_digest() -> void:
	var a: GameSession = _session(1, 1.0e9)
	a.state.factory.interim_left_s = 3.0
	a.advance(1.0)
	var text: String = SaveCodec.serialize(a.state, T0)
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, T0)
	assert_true(back.ok, back.error)
	assert_almost_eq(back.state.factory.interim_left_s, a.state.factory.interim_left_s, 1e-9)
	var b: GameSession = GameSession.new(defs, back.state, 5)
	for i: int in 40:
		a.advance(0.5)
		b.advance(0.5)
	assert_eq(b.state.digest(), a.state.digest(), "Laden und Weiterspielen = Durchspielen")
	assert_gt(a.state.factory.entities.size(), 0, "Interim-Ausbau lief")


func test_debug_actions() -> void:
	var gs: GameSession = _session(2)
	assert_true(gs.apply(GameCommand.debug("factory_models")).ok)
	assert_true(gs.state.factory.cap[2] >= 150.0)
	assert_gt(DebugTools.factory_models(defs, gs.state), -1)
	assert_true(gs.apply(GameCommand.debug("factory_clear")).ok)
	assert_eq(gs.state.factory.entities.size(), 0)
	DebugTools.factory_clear(gs.state)
	assert_eq(gs.state.factory.cap[2], 0.0)


func test_layout_geometry_helpers() -> void:
	var f: DefsFactory.FactoryDef = defs.factory
	var m: DefsFactory.PartDef = f.part("debarker")
	assert_eq(FactoryLayout.rotated_size(m, 1), Vector2i(2, 1))
	var e: FactoryLayout.Entity = FactoryLayout.Entity.make("debarker", 3, 4, 1)
	assert_eq(FactoryLayout.cells_of(m, e).size(), 2)
	var ports: Array[FactoryLayout.Port] = FactoryLayout.ports_of(m, e)
	assert_eq(ports.size(), 3)
	for p: FactoryLayout.Port in ports:
		if p.name == "in":
			assert_true(p.is_input)
			assert_eq(p.normal, Vector2i(1, 0), "Front nach −x, Eingang rechts")
	var l: FactoryLayout = FactoryLayout.new()
	l.add(e)
	assert_eq(l.index_at(f, 4, 4), 0)
	assert_eq(l.index_at(f, 5, 4), -1)
	assert_eq(
		l.check_config(f, FactoryLayout.Entity.make("sawmill", 0, 0, 0, "glue"), 9), "bad_recipe"
	)
	l.add(FactoryLayout.Entity.make("belt", 0, 0))
	assert_eq(l.sorted_entities()[0].type, "belt", "sortiert nach (Ebene, y, x)")
	assert_lt(
		FactoryLayout.Entity.make("belt", 5, 0).order_key(),
		FactoryLayout.Entity.make("belt", 0, 1).order_key()
	)
	f.reindex()
	assert_not_null(f.part("belt"))


func test_factory_helpers() -> void:
	var s: GameState = _state(2, 1.0e9)
	assert_eq(Factory.area(defs, s), defs.factory.phase(2).area)
	assert_eq(Factory.context(defs, s).level, 2)
	var cells: Array[FactoryLayout.Entity] = Factory.blueprint_cells(defs, "model:lumber:base")
	var cost: float = Factory.cells_cost(defs, s, cells)
	assert_gt(cost, 0.0)
	assert_eq(Factory.missing_cells(defs, s, cells).size(), cells.size())
	assert_eq(Factory.place_cells(defs, s, cells), "")
	assert_eq(Factory.missing_cells(defs, s, cells).size(), 0)
	var n: int = s.factory.entities.size()
	assert_eq(Factory.remove_rect(defs, s, 0, 0, 39, 39, 0), n, "alles abgerissen")
	assert_eq(Factory.grant(defs, s), s.factory.entities.size(), "Bestandsschutz Stufen 1 und 2")
	assert_true(s.factory.granted_now)
	var bad: Array[FactoryLayout.Entity] = [FactoryLayout.Entity.make("laser", 0, 0)]
	assert_eq(Factory.cells_cost(defs, s, bad), INF)
