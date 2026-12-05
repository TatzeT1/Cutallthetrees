extends GutTest
## Röhre (Paket B3, `docs/PLAN_BASIS.md` 4.3): Puffer, Durchsatz, Lose am Schacht, Überlauf
## (Rohverkauf), Offline-Deckel, Speichern und Laden, Ereignis `tube_drop`.

const OpenDefs := preload("res://test/helpers/open_defs.gd")
const T0: float = 1_795_000_000.0
const CX: int = 60
const CZ: int = -38
const LOT: int = 12

var defs: Defs


func before_all() -> void:
	defs = OpenDefs.load_open()


func _session(p_seed: int = 9) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	st.refinement_level = 1
	st.last_saved_unix = T0
	st.bought["p1"] = 20
	st.progress.piles.crews = {"carrier": 40}
	return GameSession.new(defs, st, p_seed)


func _chute(s: GameSession) -> int:
	var why: Array[String] = []
	var id: int = FactoryChain.place(s, "chute", CX, CZ, 0, "", why)
	assert_gt(id, 0, "Schacht gebaut: %s" % why)
	return id


func _run(s: GameSession, seconds: float, step: float = 0.5) -> void:
	var t: float = 0.0
	while t < seconds - 1e-9:
		s.advance(step)
		t += step


# --- Daten ---------------------------------------------------------------------------------


func test_defs_and_chute_part() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	assert_true(defs.tube.enabled)
	assert_gt(defs.tube.levels(), 3)
	assert_lt(defs.tube.raw_factor, 1.0, "Rohverkauf zahlt weniger")
	var c: DefsFactory3.PartDef = defs.factory3.part("chute")
	assert_not_null(c)
	assert_true(c.tube_fed)
	assert_eq(c.kind, DefsFactory3.KIND_INTAKE)
	assert_false(defs.factory3.part("intake").tube_fed)


# --- Puffer und Durchsatz ------------------------------------------------------------------


func test_offer_forms_lots_and_stops_at_capacity() -> void:
	var t: Tube = Tube.new()
	var cap: int = defs.tube.buffer_at(0)
	assert_eq(t.free_milli(defs.tube, LOT), cap * LOT * 1000)
	assert_eq(t.offer(defs.tube, LOT, 30_000, 3000), 30_000)
	assert_eq(t.lot_count(), 2, "30 Stämme = zwei Lose und ein Rest")
	assert_eq(t.stems(LOT), 30)
	var rest: int = t.offer(defs.tube, LOT, cap * LOT * 1000, cap * 1000)
	assert_eq(rest, cap * LOT * 1000 - 30_000, "nur der freie Platz")
	assert_eq(t.lot_count(), cap)
	assert_eq(t.free_milli(defs.tube, LOT), 0)
	assert_eq(t.offer(defs.tube, LOT, 1000, 100), 0, "voll: nichts mehr")


func test_throughput_is_lots_per_minute() -> void:
	var t: Tube = Tube.new()
	t.offer(defs.tube, LOT, 20 * LOT * 1000, 2000)
	var hz: int = defs.factory3.tick_hz
	var got: Array[int] = []
	var push: Callable = func(tag: int) -> bool:
		got.append(tag)
		return true
	var moved: int = 0
	for _i: int in hz * 60:
		moved += t.step(defs.tube, LOT, hz, push)
	assert_eq(moved, roundi(defs.tube.rate_at(0)), "eine Minute = Lose/min der Stufe 0")
	assert_eq(got.size(), moved)
	# Ein verstopfter Schacht staut nur ein Los auf (kein Stoß danach).
	var blocked: Callable = func(_tag: int) -> bool: return false
	for _i: int in hz * 600:
		t.step(defs.tube, LOT, hz, blocked)
	assert_lte(t.carry, Tube.MILLI)
	var after: int = 0
	for _i: int in 10:
		after += t.step(defs.tube, LOT, hz, push)
	assert_lte(after, 1)


func test_dict_roundtrip_and_tolerant_load() -> void:
	var t: Tube = Tube.new()
	t.level = 2
	t.offer(defs.tube, LOT, 40_500, 4321)
	t.carry = 250
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(t.to_dict()))
	var back: Tube = Tube.from_dict(parsed)
	assert_eq(back.to_dict(), t.to_dict())
	var junk: Tube = Tube.from_dict({"buffer": [1, "x", -5, 999], "rate_level": "a", "carry": -1})
	assert_eq(junk.lot_count(), 1)
	assert_eq(junk.level, 0)
	assert_eq(junk.carry, 0)


# --- Lieferung der Abholer ------------------------------------------------------------------


func test_crew_wood_arrives_as_lots_at_the_chute() -> void:
	var s: GameSession = _session()
	var chute: int = _chute(s)
	var w: FactoryWorks = s.state.works
	var ids: PackedInt32Array = WorldIntakes.target_ids(defs, s.state)
	assert_eq(ids, PackedInt32Array([WorldIntakes.MAIN_ID]), "Ziel: Haupt-Annahme")
	var dropped: int = 0
	for _i: int in 120:
		var r: GameSession.AdvanceResult = s.advance(0.5)
		for e: Dictionary in r.events:
			if GameEvent.type_of(e) == GameEvent.TUBE_DROP:
				var lots: int = e["lots"]
				dropped += lots
	assert_gt(dropped, 0, "Ereignis tube_drop")
	var in_chute: int = w.sim.intake_stems(chute)
	assert_gt(in_chute + s.state.base.tube.stems(LOT), 0, "Holz ist in Röhre oder Schacht")
	assert_gt(in_chute, 0, "Lose liegen am Schacht")
	assert_eq(in_chute % LOT, 0, "ganze Lose")


func test_overflow_pays_raw_factor_and_tube_pays_later() -> void:
	var with_chute: GameSession = _session()
	_chute(with_chute)
	var without: GameSession = _session()
	_run(with_chute, 30.0)
	_run(without, 30.0)
	assert_lt(with_chute.state.total_earned, without.state.total_earned, "Röhre: nichts sofort")
	# Röhre voll: der Rest kostet nur den Rohverkauf-Anteil.
	var t: Tube = with_chute.state.base.tube
	t.offer(defs.tube, LOT, t.free_milli(defs.tube, LOT), 1)
	var before: float = with_chute.state.total_earned
	_run(with_chute, 30.0)
	var raw: float = with_chute.state.total_earned - before
	assert_gt(raw, 0.0, "voll: Rohverkauf")
	var tw: float = without.state.total_earned
	_run(without, 30.0)
	var full: float = without.state.total_earned - tw
	# Der Schacht zieht weiter Lose ab, also geht nicht jeder Stamm als Rohverkauf weg: grob.
	assert_lt(raw, full * (defs.tube.raw_factor + 0.15), "Rohverkauf zahlt höchstens den Teilpreis")
	assert_gt(raw, full * defs.tube.raw_factor * 0.4)


func test_no_chute_no_tube() -> void:
	var s: GameSession = _session()
	assert_false(WorldIntakes.active(defs, s.state))
	_run(s, 30.0)
	assert_eq(s.state.base.tube.lot_count(), 0, "ohne Schacht bleibt die Röhre leer")
	assert_eq(s.state.base.tube.acc_stems, 0)


func test_offline_fills_tube_up_to_the_buffer() -> void:
	var s: GameSession = _session()
	_chute(s)
	var off: GameSession.AdvanceResult = s.advance(0.0, 1.0, 6.0 * 3600.0)
	assert_not_null(off.offline)
	var t: Tube = s.state.base.tube
	assert_lte(t.lot_count(), defs.tube.buffer_at(t.level), "Offline-Deckel = Puffer")
	assert_gt(t.lot_count(), 0)
	var payload: int = 0
	for e: Dictionary in off.events:
		if GameEvent.type_of(e) == GameEvent.OFFLINE:
			var n: int = e["tube_stems"]
			payload = n
	assert_gt(payload, 0, "Meldung nennt die Stämme in der Röhre")


func test_save_and_load_keep_the_tube() -> void:
	var s: GameSession = _session()
	_chute(s)
	_run(s, 40.0)
	var text: String = SaveCodec.serialize(s.state, T0)
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, T0)
	assert_true(r.ok, r.error)
	var back: GameState = r.state
	assert_eq(back.base.tube.to_dict(), s.state.base.tube.to_dict())
	assert_eq(back.digest(), s.state.digest())
