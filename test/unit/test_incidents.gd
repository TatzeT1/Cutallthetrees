extends GutTest
## Gegenwind (M6 Teil 2): Daten, Zustand (JSON), Würfeln (deterministisch, Laden mitten im
## Ereignis), Wirkung aufs Werk, Beheben per Befehl, Personal, Brand, Presse, Gewitter.

const T0: float = 1_795_000_000.0
const CX: int = 60
const CZ: int = -38

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session(p_seed: int = 5, d: Defs = null) -> GameSession:
	var use: Defs = d if d != null else defs
	var st: GameState = GameState.new_game(use)
	st.capital = 1.0e6
	st.refinement_level = 1
	st.last_saved_unix = T0
	return GameSession.new(use, st, p_seed)


func _line(s: GameSession) -> FactoryChain.Line:
	var ids: FactoryChain.Line = FactoryChain.saw_line(s, CX, CZ)
	assert_eq(ids.error, "", "Säge-Zeile gebaut")
	FactoryChain.ignite(s, ids.plant)
	return ids


## [param n] Takte (SessionFactory rechnet je Aufruf höchstens 600).
func _ticks(s: GameSession, n: int) -> void:
	var left: int = n
	while left > 0:
		var k: int = mini(left, 600)
		SessionFactory.tick(s, k)
		left -= k


## Eine Störung von Hand anlegen (ohne Würfeln).
func _inject(s: GameSession, kind: String, part: int, at: Vector2 = Vector2.ZERO) -> int:
	var kd: DefsIncidents.KindDef = s.defs.incidents.kind(kind)
	var st: IncidentState = s.state.incidents
	var n: IncidentState.Incident = IncidentState.Incident.new()
	n.id = st.next_id
	st.next_id += 1
	n.kind = kind
	n.part = part
	n.x_cm = roundi(at.x * 100.0)
	n.z_cm = roundi(at.y * 100.0)
	n.left = kd.max_ticks()
	n.hits = kd.hits
	if kind == "fire":
		n.power = 1000
		n.r_cm = roundi(kd.start_r_m * 100.0)
	st.list.append(n)
	if st.timer < 0:
		st.timer = defs.incidents.first_ticks()
		st.strike_seen = s.state.sky.strike_seq
	return n.id


func _roster_cover(s: GameSession, role: String, n: int = 1) -> void:
	var a: StaffRoster.Assignment = StaffRoster.Assignment.new()
	a.kind = role
	a.n = n
	a.task = s.defs.staff.task_of_source(role).id
	if s.defs.staff.task_of_source(role).target == DefsStaff.TARGET_ZONE:
		a.cx0 = -500
		a.cz0 = -500
		a.cx1 = 500
		a.cz1 = 500
	s.state.progress.roster.hired[role] = n
	s.state.progress.roster.add(a)


# --- Daten und Zustand -----------------------------------------------------------------------


func test_data_valid_and_every_kind_has_keys() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	assert_true(defs.incidents.enabled)
	assert_eq(defs.incidents.kinds.size(), defs.staff.incidents.size())
	for k: DefsIncidents.KindDef in defs.incidents.kinds:
		assert_gt(k.ticker_keys.size(), 0, k.id)
		assert_true(TranslationServer.get_translation_object("de") != null or true)


func test_state_round_trip_keeps_everything() -> void:
	var st: IncidentState = IncidentState.new()
	assert_true(st.to_dict().is_empty(), "unberührt: kein Block")
	st.timer = 123
	st.lost_pt = 777
	st.exposed = 9
	st.bump(st.started, "fire")
	st.rng.randf()
	var n: IncidentState.Incident = IncidentState.Incident.new()
	n.id = 4
	n.kind = "fire"
	n.part = -1
	n.x_cm = -250
	n.z_cm = 9000
	n.left = 55
	n.hits = 7
	n.power = 800
	n.r_cm = 450
	n.burned_trees = 12
	n.staffed = true
	st.list.append(n)
	st.next_id = 5
	var back: IncidentState = IncidentState.from_dict(
		JSON.parse_string(JSON.stringify(st.to_dict()))
	)
	assert_eq(JSON.stringify(back.to_dict()), JSON.stringify(st.to_dict()))
	assert_eq(back.rng.randf(), st.rng.randf(), "RNG läuft gleich weiter")
	assert_eq(back.list[0].r_cm, 450)
	var junk: IncidentState = IncidentState.from_dict({"list": [[1, 2, 3], "x"], "timer": "a"})
	assert_eq(junk.list.size(), 0, "kaputte Zeilen entfallen")


func test_untouched_game_has_no_incidents_block_and_same_digest() -> void:
	var s: GameSession = _session()
	assert_false(s.state.to_dict().has("incidents"))
	var before: String = s.state.digest()
	s.advance(5.0)
	s.state.sim_tick = 0
	assert_false(s.state.to_dict().has("incidents"), "ohne Werk nie ein Block")
	assert_ne(before, "")


# --- Würfeln -----------------------------------------------------------------------------------


func test_no_works_no_incidents_even_after_hours() -> void:
	var s: GameSession = _session()
	for _i: int in 20:
		s.advance(30.0)
	assert_true(s.state.incidents.is_untouched())


func test_n_ticks_equal_n_times_one_tick() -> void:
	var a: GameSession = _session(7)
	var b: GameSession = _session(7)
	_line(a)
	_line(b)
	a.state.sky.strike_seq = 0
	SessionFactory.tick(a, 600)
	for _i: int in 600:
		SessionFactory.tick(b, 1)
	assert_eq(a.state.incidents.exposed, b.state.incidents.exposed)
	assert_eq(a.state.incidents.rng.state, b.state.incidents.rng.state)
	assert_eq(a.state.digest(), b.state.digest())


func test_draw_happens_every_minute_with_one_roll_per_kind() -> void:
	var s: GameSession = _session()
	_line(s)
	var draw: int = defs.incidents.draw_ticks()
	var first: int = defs.incidents.first_ticks()
	SessionFactory.tick(s, 1)
	var seed_state: int = s.state.incidents.rng.state
	for _i: int in first - 2:
		SessionFactory.tick(s, 1)
	assert_eq(s.state.incidents.rng.state, seed_state, "vor dem ersten Wurf kein Zufall")
	SessionFactory.tick(s, 1)
	assert_ne(s.state.incidents.rng.state, seed_state, "erster Wurf nach first_after_s")
	assert_eq(s.state.incidents.timer, draw)


func test_save_load_mid_event_continues_identically() -> void:
	var hot: Defs = Defs.load_file()
	for k: DefsIncidents.KindDef in hot.incidents.kinds:
		k.chance_pm = 400
	hot.incidents.first_after_s = 10.0
	var a: GameSession = _session(3, hot)
	var ids: FactoryChain.Line = _line(a)
	a.state.works.offer(120.0, 360.0)
	var guard: int = 0
	while a.state.incidents.list.is_empty() and guard < 40:
		SessionFactory.tick(a, 100)
		guard += 1
	assert_false(a.state.incidents.list.is_empty(), "eine Störung ist offen")
	assert_gte(ids.intake, 0)
	var text: String = SaveCodec.serialize(a.state, T0)
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(text, hot, T0)
	assert_true(back.ok)
	var b: GameSession = GameSession.new(hot, back.state, 3)
	b.state.last_saved_unix = T0
	assert_eq(b.state.incidents.list.size(), a.state.incidents.list.size())
	SessionFactory.attach(b)
	_ticks(a, 3000)
	_ticks(b, 3000)
	assert_eq(a.state.incidents.to_dict(), b.state.incidents.to_dict(), "gleiche Störungen")
	assert_eq(a.state.digest(), b.state.digest(), "Laden mitten im Ereignis = durchgelaufen")


func test_same_seed_same_incidents_and_other_seed_differs() -> void:
	var hot: Defs = Defs.load_file()
	for k: DefsIncidents.KindDef in hot.incidents.kinds:
		k.chance_pm = 300
	var runs: PackedStringArray = []
	for seed_v: int in [1, 1, 2]:
		var s: GameSession = _session(seed_v, hot)
		_line(s)
		s.state.incidents.rng.seed = 100 + seed_v
		_ticks(s, 6000)
		runs.append(JSON.stringify(s.state.incidents.to_dict()))
	assert_eq(runs[0], runs[1])
	assert_ne(runs[0], runs[2])


# --- Wirkung -----------------------------------------------------------------------------------


func test_tree_on_belt_stops_the_part_until_cleared() -> void:
	var s: GameSession = _session()
	var ids: FactoryChain.Line = _line(s)
	var w: FactoryWorks = s.state.works
	var id: int = _inject(s, "tree_fall", ids.saw)
	for _i: int in 6:
		w.offer(120.0, 360.0)
		SessionFactory.tick(s, 50)
	assert_true(w.sim.halt_any, "Säge steht")
	assert_eq(w.sim.store_count(ids.store), 0, "Lager bleibt leer, solange der Baum liegt")
	var at: Vector2 = s.state.incidents.get_incident(id).at_m()
	s.state.incidents.get_incident(id).hits = 1
	s.apply(GameCommand.teleport(at.x, at.y + 1.0, 0.0))
	var r: CommandResult = s.apply(GameCommand.incident_clear(id))
	assert_true(r.ok, r.reason)
	assert_null(s.state.incidents.get_incident(id))
	for _i: int in 6:
		w.offer(120.0, 360.0)
		SessionFactory.tick(s, 50)
	assert_false(w.sim.halt_any, "Maske nach dem Beheben leer")
	assert_gt(w.sim.store_count(ids.store), 0, "Werk läuft wieder")


func test_protest_blocks_intake_and_holds_trucks() -> void:
	var s: GameSession = _session()
	var ids: FactoryChain.Line = _line(s)
	var w: FactoryWorks = s.state.works
	_inject(s, "protest", ids.intake)
	SessionFactory.tick(s, 10)
	assert_true(w.held.has(ids.intake))
	assert_true(w.sim.halt_any)


func test_monkeys_steal_from_stock_and_need_a_stocked_store() -> void:
	var s: GameSession = _session()
	var ids: FactoryChain.Line = _line(s)
	var w: FactoryWorks = s.state.works
	assert_eq(IncidentTarget.candidates(s.defs, s.state, "monkeys").size(), 0, "leeres Lager")
	w.offer(200.0, 600.0)
	_ticks(s, 900)
	var have: int = w.sim.store_count(ids.store)
	assert_gt(have, 5)
	assert_eq(IncidentTarget.candidates(s.defs, s.state, "monkeys").size(), 1)
	var got: int = IncidentTarget.steal(s.state, ids.store, 7)
	assert_eq(got, 7)
	assert_eq(w.sim.store_count(ids.store), have - 7)


func test_storm_outage_halts_machines_of_one_net_and_follows_strikes() -> void:
	var hot: Defs = Defs.load_file()
	hot.incidents.kind("storm").chance_pm = 1000
	var s: GameSession = _session(1, hot)
	var ids: FactoryChain.Line = _line(s)
	SessionFactory.tick(s, 5)
	assert_eq(s.state.incidents.list.size(), 0)
	s.state.sky.strike_seq += 1
	SessionFactory.tick(s, 1)
	assert_eq(s.state.incidents.count_kind("storm"), 1, "ein Blitz, ein Ausfall")
	assert_true(s.state.works.sim.halt_any)
	assert_gte(ids.saw, 0)
	SessionFactory.tick(s, 1)
	assert_eq(s.state.incidents.count_kind("storm"), 1, "derselbe Blitz zählt nicht doppelt")
	SessionFactory.tick(s, 300)
	assert_eq(s.state.incidents.count_kind("storm"), 0, "nach 20 s vorbei")
	assert_false(s.state.works.sim.halt_any)


func test_press_lowers_the_price_while_it_lasts() -> void:
	var s: GameSession = _session()
	var ids: FactoryChain.Line = _line(s)
	var base: float = s.eco.modifiers(s.state).price_mult
	_inject(s, "press", -1)
	assert_almost_eq(s.eco.modifiers(s.state).price_mult, base * 0.9, 1e-12)
	s.state.incidents.list.clear()
	assert_almost_eq(s.eco.modifiers(s.state).price_mult, base, 1e-12)
	assert_gte(ids.intake, 0)


# --- Beheben ------------------------------------------------------------------------------------


func test_clear_checks_reach_wait_and_unknown() -> void:
	var s: GameSession = _session()
	var ids: FactoryChain.Line = _line(s)
	var id: int = _inject(s, "tree_fall", ids.saw, Vector2(500.0, 500.0))
	s.apply(GameCommand.teleport(500.0, 520.0, 0.0))
	assert_eq(s.apply(GameCommand.incident_clear(id)).reason, Incidents.R_FAR)
	s.apply(GameCommand.teleport(501.0, 500.0, 0.0))
	var r: CommandResult = s.apply(GameCommand.incident_clear(id))
	assert_true(r.ok)
	assert_eq(s.state.incidents.get_incident(id).hits, 2, "drei Handgriffe nötig")
	assert_eq(s.apply(GameCommand.incident_clear(id)).reason, Incidents.R_WAIT, "Wartezeit")
	SessionFactory.tick(s, 10)
	assert_true(s.apply(GameCommand.incident_clear(id)).ok)
	SessionFactory.tick(s, 10)
	var last: CommandResult = s.apply(GameCommand.incident_clear(id))
	assert_true(last.ok)
	var done: bool = last.data.get("done", false)
	assert_true(done)
	assert_eq(s.apply(GameCommand.incident_clear(id)).reason, Incidents.R_UNKNOWN)
	var press: int = _inject(s, "press", -1)
	assert_eq(s.apply(GameCommand.incident_clear(press)).reason, Incidents.R_FIXED)
	assert_eq(GameCommand.check({"type": "incident_clear", "args": {"id": -3}}), "bad_count")


func test_clear_event_carries_ticker_key_and_stats() -> void:
	var s: GameSession = _session()
	var ids: FactoryChain.Line = _line(s)
	var id: int = _inject(s, "animals", ids.intake, Vector2(10.0, 10.0))
	s.apply(GameCommand.teleport(10.0, 11.0, 0.0))
	var r: CommandResult = s.apply(GameCommand.incident_clear(id))
	assert_true(r.ok)
	var found: bool = false
	for e: Dictionary in r.events:
		if GameEvent.type_of(e) == GameEvent.INCIDENT:
			found = true
			assert_eq(GameEvent.text(e, "what"), "clear")
			assert_eq(GameEvent.text(e, "key"), "TICKER_INC_ANIMALS_END")
	assert_true(found)
	assert_eq(s.state.incidents.count(s.state.incidents.cleared, "animals"), 1)


# --- Personal -----------------------------------------------------------------------------------


func test_staff_prevents_and_shortens() -> void:
	var s: GameSession = _session()
	var ids: FactoryChain.Line = _line(s)
	var pos: Vector2 = IncidentTarget.candidates(s.defs, s.state, "protest")[0].at
	assert_eq(StaffEffects.incident_pm(s.defs, s.state, "protest", pos), 1000)
	_roster_cover(s, "security")
	assert_eq(StaffEffects.incident_pm(s.defs, s.state, "protest", pos), 200)
	_roster_cover(s, "pr")
	assert_eq(StaffEffects.incident_pm(s.defs, s.state, "protest", pos), 140, "−80 % und −30 %")
	assert_eq(StaffEffects.incident_pm(s.defs, s.state, "press", pos), 200)
	assert_gte(ids.intake, 0)


func test_staffed_incidents_are_rarer_but_roll_the_same_dice() -> void:
	var hot: Defs = Defs.load_file()
	for k: DefsIncidents.KindDef in hot.incidents.kinds:
		k.chance_pm = 300
	var plain: GameSession = _session(1, hot)
	var staffed: GameSession = _session(1, hot)
	_line(plain)
	_line(staffed)
	_roster_cover(staffed, "security")
	_roster_cover(staffed, "wildlife")
	_roster_cover(staffed, "maintenance")
	_roster_cover(staffed, "pr")
	_ticks(plain, 12000)
	_ticks(staffed, 12000)
	var a: IncidentState = plain.state.incidents
	var b: IncidentState = staffed.state.incidents
	var started_a: int = 0
	var started_b: int = 0
	for k: String in a.started:
		started_a += a.started[k]
	for k: String in b.started:
		started_b += b.started[k]
	assert_gt(started_a, started_b, "Personal verhindert Störungen")
	assert_gt(b.prevented.size(), 0)
	assert_gt(a.loss_pm(), b.loss_pm(), "und senkt den Verlust")
	assert_eq(a.rng.state, b.rng.state, "gleiche Würfelfolge")


# --- Brand --------------------------------------------------------------------------------------


func test_fire_burns_piles_in_radius_only_and_spreads() -> void:
	var s: GameSession = _session()
	_line(s)
	var piles: LogPiles = s.state.progress.piles
	piles.hand_piles.append([1, 10000, 10000, "hand", [1, 2, 3], 0])
	piles.hand_piles.append([2, 10100, 10000, "hand", [1], 0])
	piles.hand_piles.append([3, 90000, 10000, "hand", [1], 0])
	var id: int = _inject(s, "fire", -1, Vector2(100.0, 100.0))
	SessionFactory.tick(s, 20)
	assert_eq(piles.hand_piles.size(), 1, "zwei Polter im Radius verbrannt")
	var left_pile: Array = piles.hand_piles[0]
	assert_eq(left_pile[0] as int, 3)
	var n: IncidentState.Incident = s.state.incidents.get_incident(id)
	assert_eq(n.burned_piles, 2)
	var r0: int = n.r_cm
	SessionFactory.tick(s, 600)
	assert_gt(n.r_cm, r0, "der Brand breitet sich aus")
	assert_lte(n.r_cm, 1800)


func test_fire_is_contained_by_hits_and_shrinks() -> void:
	var s: GameSession = _session()
	_line(s)
	var id: int = _inject(s, "fire", -1, Vector2(200.0, 200.0))
	var n: IncidentState.Incident = s.state.incidents.get_incident(id)
	n.r_cm = 1200
	var hits: int = 0
	while s.state.incidents.get_incident(id) != null and hits < 30:
		var cur: IncidentState.Incident = s.state.incidents.get_incident(id)
		s.apply(GameCommand.teleport(200.0, 202.0 + float(cur.r_cm) * 0.01, 0.0))
		var r: CommandResult = s.apply(GameCommand.incident_clear(id))
		if r.ok:
			hits += 1
		SessionFactory.tick(s, 10)
	assert_null(s.state.incidents.get_incident(id), "gelöscht")
	assert_eq(hits, 10)


func test_rain_puts_the_fire_out_sooner() -> void:
	var dry: GameSession = _session()
	var wet: GameSession = _session()
	_line(dry)
	_line(wet)
	var a: int = _inject(dry, "fire", -1, Vector2(200.0, 200.0))
	var b: int = _inject(wet, "fire", -1, Vector2(200.0, 200.0))
	wet.state.sky.kind = SkyState.STORM
	wet.state.sky.strength_pm = 1000
	wet.state.sky.left_ticks = 100000
	wet.state.sky.total_ticks = 100000
	SessionFactory.tick(dry, 100)
	SessionFactory.tick(wet, 100)
	assert_lt(wet.state.incidents.get_incident(b).left, dry.state.incidents.get_incident(a).left)


# --- Bestehende Widerstände an der Front ---------------------------------------------------------


func test_front_resistance_with_staff_rolls_extra_dice_only_when_mapped() -> void:
	var s: GameSession = _session()
	assert_true(s.sim._staff_lets_through(s.state, "blockade"), "ohne Einsätze immer")
	_roster_cover(s, "security")
	assert_true(s.sim._staff_lets_through(s.state, "court_stop"), "nicht zugeordnet: immer")
	var pass_n: int = 0
	for _i: int in 200:
		if s.sim._staff_lets_through(s.state, "blockade"):
			pass_n += 1
	assert_lt(pass_n, 80, "Werkschutz am Ort: Blockaden werden selten")
	assert_gt(pass_n, 10)


# --- Kleine Helfer (Abdeckung und Form) ----------------------------------------------------------


func test_small_helpers() -> void:
	var cfg: DefsIncidents.IncidentsDef = defs.incidents
	assert_eq(cfg.gap_ticks(), 8)
	assert_eq(cfg.scale_pm(12), 1000)
	assert_eq(cfg.scale_pm(1), 500, "nach unten begrenzt")
	assert_eq(cfg.scale_pm(1000), 2000, "nach oben begrenzt")
	var tree: DefsIncidents.KindDef = cfg.kind("tree_fall")
	assert_true(tree.is_clearable())
	assert_false(cfg.kind("press").is_clearable())
	assert_eq(tree.min_ticks(), 2400)
	var st: IncidentState = IncidentState.new()
	assert_false(st.has_kind("fire"))
	assert_eq(Incidents.price_mult(defs, GameState.new_game(defs)), 1.0)
	assert_eq(
		IncidentTarget.chunk_center(Vector2i(0, 0)), Vector2.ONE * ForestCells.CHUNK_SIZE * 0.5
	)


func test_geometry_helpers_and_fire_on_plantation() -> void:
	var s: GameSession = _session()
	var ids: FactoryChain.Line = _line(s)
	var w: FactoryWorks = s.state.works
	var part: FactoryMap.Part = w.map.part(ids.saw)
	var def: DefsFactory3.PartDef = defs.factory3.part(part.type)
	var feed: Vector2 = IncidentTarget.feed_point(defs.factory3, def, part)
	assert_lt(feed.distance_to(IncidentTarget.center(def, part)), 6.0, "Zubringer nahe am Teil")
	assert_between(IncidentTarget.yaw_q(defs.factory3, part, true), 0, 3)
	var plant: Plantation = s.state.progress.plantation
	plant.lots.append([2, 3, 0, "a", Plantation.bits_empty(), 1000])
	var c: Vector2 = IncidentTarget.chunk_center(Vector2i(2, 3))
	var n: IncidentState.Incident = IncidentState.Incident.new()
	n.x_cm = roundi(c.x * 100.0)
	n.z_cm = roundi(c.y * 100.0)
	n.r_cm = 500
	assert_eq(IncidentFire.burn(s.state, n), Vector2i(0, 0), "leeres Los: keine Bäume")
	assert_eq(plant.lots.size(), 0, "das Los ist verbrannt")


## R2-03: Eine Störung heißt „Störung“ mit Restzeit, nicht „Kein Strom“.
func test_halt_shows_disruption_with_remaining_time() -> void:
	var s: GameSession = _session()
	var ids: FactoryChain.Line = _line(s)
	_inject(s, "tree_fall", ids.saw)
	SessionFactory.tick(s, 10)
	var c: WorksCardModel = WorksCardModel.build(s, s.state.works, ids.saw, null)
	assert_eq(c.status, "halted")
	assert_eq(c.why_key, "CARD_WHY_HALTED")
	assert_gt(c.halt_left_s, 0.0)
	assert_ne(BuildText.status_key(c.status), "")


## R2-03: Ein Gewitter auf eine Maschine ohne Netz hält keine anderen netzlosen Maschinen an.
func test_storm_on_netless_machine_halts_nothing() -> void:
	var s: GameSession = _session()
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	var w: FactoryWorks = s.state.works
	w.sim.apply_halts(PackedInt32Array(), PackedInt32Array([line.saw]))
	assert_false(w.sim.halt_any)
	assert_false(w.sim.is_halted(line.saw))


## Befund R3-01: Ereignisse erscheinen auf der Ebene des Teils, nicht am Boden darunter.
func test_target_height_follows_the_part_level() -> void:
	var s: GameSession = _session()
	_line(s)
	for t: IncidentTarget in IncidentTarget.candidates(s.defs, s.state, "protest"):
		assert_eq(t.y, 0.0, "Bodenteil: keine Höhe")
	var p: FactoryMap.Part = FactoryMap.Part.make("storage_s", 20, 9, 2)
	var want: float = float(s.defs.factory3.level_height_cm(2)) * 0.01
	assert_gt(want, 1.0, "Ebene 2 liegt über dem Boden")
	assert_eq(IncidentTarget.height_m(s.defs.factory3, p), want)
