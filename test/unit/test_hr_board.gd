extends GutTest
## HR-Tafel v1 (W3): Zuteilung der Abholer-Gruppen, Spielstand-JSON, Befehl `hr_assign`
## (R2), Wirkung auf die Lieferung an die Annahmen und die Kapazität ([HaulSim]), Zulauf-Zeilen
## der Annahme-Karte. Ohne Zuteilung bleibt alles bitgleich wie vor der Tafel.

const OpenDefs := preload("res://test/helpers/open_defs.gd")
const T0: float = 1_795_000_000.0
const CX: int = 60
const CZ: int = -38

var defs: Defs


func before_all() -> void:
	defs = OpenDefs.load_open()


func _session(carriers: int = 40, forwarders: int = 0, intakes: int = 1) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e4
	st.refinement_level = 1
	st.last_saved_unix = T0
	st.bought["p1"] = 20
	var crews: Dictionary = {}
	if carriers > 0:
		crews["carrier"] = carriers
	if forwarders > 0:
		crews["forwarder"] = forwarders
	st.progress.piles.crews = crews
	var s: GameSession = GameSession.new(defs, st, 9)
	for i: int in intakes:
		# Mit Säge und Lager dahinter: nur eine Annahme mit Abnehmer nimmt Stämme an.
		assert_gt(FactoryChain.basic_line(s, CX + i * 10, CZ).intake, 0)
	return s


func _run(s: GameSession, seconds: float, step: float = 0.5) -> void:
	var t: float = 0.0
	while t < seconds - 1e-9:
		s.advance(step)
		t += step


func _hr(s: GameSession, kind: String, target: String, n: int) -> CommandResult:
	var cmd: Dictionary = JSON.parse_string(JSON.stringify(GameCommand.hr_assign(kind, target, n)))
	return s.apply(cmd)


## Stämme, die die Abholer in den letzten 60 s an die Annahme [param n] geliefert haben (die Kette
## dahinter leert die Annahme laufend, darum zählt die Lieferung, nicht der Bestand).
func _fed(s: GameSession, n: int = 0) -> int:
	var w: FactoryWorks = s.state.works
	var hist: PackedInt64Array = w.fed_log.get(w.intake_ids()[n], PackedInt64Array())
	var sum: int = 0
	for i: int in range(1, hist.size(), 2):
		sum += hist[i]
	return FactoryNodes.idiv(sum, 1000)


func _logs(s: GameSession) -> int:
	return _fed(s)


# --- Tafel ---------------------------------------------------------------------------------


func test_empty_board_is_neutral() -> void:
	var b: HrBoard = HrBoard.new()
	assert_true(b.is_empty())
	assert_eq(b.to_dict(), {})
	var ids: PackedInt32Array = [3]
	assert_eq(b.target_for("carrier", 0, 10, ids), HrBoard.AUTO)
	assert_eq(b.auto_count("carrier", 10, ids), 10)
	assert_eq(b.effective_crews({"carrier": 10}), {"carrier": 10})
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	assert_eq(b.intake_share(h, {"carrier": 10}, 100.0, 1.0), 1.0)


func test_units_fill_targets_in_order_and_rest_is_auto() -> void:
	var b: HrBoard = HrBoard.new()
	var ids: PackedInt32Array = [3, 7]
	b.set_count("carrier", HrBoard.intake_target(7), 2)
	b.set_count("carrier", HrBoard.TRADER, 3)
	b.set_count("carrier", HrBoard.STORE, 1)
	var got: PackedStringArray = []
	for i: int in 8:
		got.append(b.target_for("carrier", i, 8, ids))
	var want: PackedStringArray = [
		"trader", "trader", "trader", "store", "intake:7", "intake:7", "auto", "auto"
	]
	assert_eq(got, want)
	assert_eq(b.auto_count("carrier", 8, ids), 2)
	assert_eq(b.assigned("carrier"), 6)
	# Eine verschwundene Annahme: ihre Köpfe folgen wieder dem Standard.
	var gone: PackedInt32Array = [3]
	assert_eq(b.target_for("carrier", 4, 8, gone), HrBoard.AUTO)
	assert_eq(b.auto_count("carrier", 8, gone), 4)


func test_target_rules() -> void:
	var ids: PackedInt32Array = [5]
	assert_true(HrBoard.target_valid("forwarder", HrBoard.intake_target(5), ids))
	assert_false(HrBoard.target_valid("forwarder", HrBoard.intake_target(6), ids))
	assert_false(HrBoard.target_valid("truck", HrBoard.intake_target(5), ids), "Lkw: nicht Annahme")
	assert_true(HrBoard.target_valid("truck", HrBoard.TRADER, ids))
	assert_false(HrBoard.target_valid("p1", HrBoard.TRADER, ids))
	assert_false(HrBoard.target_valid("carrier", HrBoard.AUTO, ids))
	assert_eq(HrBoard.intake_id("intake:12"), 12)
	assert_eq(HrBoard.intake_id("trader"), -1)


func test_json_roundtrip_and_tolerant_read() -> void:
	var b: HrBoard = HrBoard.new()
	b.set_count("forwarder", "intake:4", 3)
	b.set_count("carrier", HrBoard.STORE, 5)
	var back: Variant = JSON.parse_string(JSON.stringify(b.to_dict()))
	var c: HrBoard = HrBoard.from_dict(back)
	assert_eq(c.count("forwarder", "intake:4"), 3)
	assert_eq(c.count("carrier", HrBoard.STORE), 5)
	assert_eq(c.to_dict(), b.to_dict())
	var bad: Dictionary = {
		"carrier": {"trader": -2, "quatsch": 3, "store": "x", "intake:9": 2.0},
		"p1": {"trader": 4},
		"truck": 5,
	}
	var d: HrBoard = HrBoard.from_dict(bad)
	assert_eq(d.to_dict(), {"carrier": {"intake:9": 2}})
	assert_true(HrBoard.from_dict("kaputt").is_empty())


# --- Befehl und Spielstand ------------------------------------------------------------------


func test_command_validates_and_sets() -> void:
	var s: GameSession = _session(10, 4)
	var w: FactoryWorks = s.state.works
	var intake: String = HrBoard.intake_target(w.intake_ids()[0])
	assert_true(_hr(s, "carrier", intake, 6).ok)
	assert_eq(s.state.progress.hr.count("carrier", intake), 6)
	assert_eq(_hr(s, "carrier", HrBoard.TRADER, 5).reason, HrBoard.NO_HEADS, "nur 10 Köpfe")
	assert_true(_hr(s, "carrier", HrBoard.TRADER, 4).ok)
	assert_true(_hr(s, "carrier", intake, 0).ok, "0 löscht")
	assert_eq(s.state.progress.hr.count("carrier", intake), 0)
	assert_eq(_hr(s, "carrier", "intake:999", 1).reason, HrBoard.BAD_TARGET)
	assert_eq(_hr(s, "truck", intake, 1).reason, HrBoard.BAD_TARGET)
	assert_eq(_hr(s, "gibt_es_nicht", HrBoard.TRADER, 1).reason, HrBoard.BAD_KIND)
	assert_ne(GameCommand.check(GameCommand.make(GameCommand.HR_ASSIGN, {"kind": 1})), "")
	var neg: Dictionary = GameCommand.hr_assign("carrier", "store", -1)
	assert_ne(GameCommand.check(neg), "")


func test_board_survives_save_and_does_not_touch_empty_saves() -> void:
	var plain: GameState = GameState.new_game(defs)
	assert_false(plain.progress.to_dict().has("hr"), "ohne Zuteilung kein Block")
	var s: GameSession = _session(10, 4)
	assert_true(_hr(s, "forwarder", HrBoard.STORE, 2).ok)
	var text: String = SaveCodec.serialize(s.state, T0)
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, T0)
	assert_true(back.ok)
	assert_eq(back.state.progress.hr.count("forwarder", HrBoard.STORE), 2)
	assert_eq(back.state.digest(), s.state.digest())


# --- Wirkung --------------------------------------------------------------------------------


func test_trader_assignment_stops_delivery_to_intake() -> void:
	var base: GameSession = _session(40)
	var trader: GameSession = _session(40)
	assert_true(_hr(trader, "carrier", HrBoard.TRADER, 40).ok)
	_run(base, 60.0)
	_run(trader, 60.0)
	assert_gt(_logs(base), 0, "Standard liefert an die Annahme")
	assert_eq(_logs(trader), 0, "Händler: nichts an die Annahme")
	assert_gt(trader.state.total_earned, base.state.total_earned, "Rohholz zahlt sofort")


func test_half_to_trader_delivers_about_half() -> void:
	var all: GameSession = _session(40)
	var half: GameSession = _session(40)
	assert_true(_hr(half, "carrier", HrBoard.TRADER, 20).ok)
	_run(all, 40.0)
	_run(half, 40.0)
	assert_gt(_logs(half), 0)
	assert_almost_eq(float(_logs(half)) / float(_logs(all)), 0.5, 0.08)


func test_parked_heads_lower_capacity() -> void:
	var s: GameSession = _session(40)
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	var full: float = s.sim.haul.capacity(s.state, m)
	assert_true(_hr(s, "carrier", HrBoard.STORE, 20).ok)
	var half: float = s.sim.haul.capacity(s.state, m)
	assert_almost_eq(half / full, 0.5, 0.001)
	assert_true(_hr(s, "carrier", HrBoard.STORE, 40).ok)
	assert_eq(s.sim.haul.capacity(s.state, m), 0.0)


func test_emptied_board_run_is_bit_identical_to_before() -> void:
	var a: GameSession = _session(40)
	var b: GameSession = _session(40)
	assert_true(_hr(b, "carrier", HrBoard.TRADER, 5).ok)
	assert_true(_hr(b, "carrier", HrBoard.TRADER, 0).ok, "wieder leer")
	for i: int in 200:
		a.advance(0.3)
		b.advance(0.3)
	assert_eq(a.state.capital, b.state.capital)
	assert_eq(a.state.progress.piles.backlog_st, b.state.progress.piles.backlog_st)


func test_card_lists_who_delivers() -> void:
	var s: GameSession = _session(10, 4)
	var w: FactoryWorks = s.state.works
	var id: int = w.intake_ids()[0]
	assert_true(_hr(s, "forwarder", HrBoard.intake_target(id), 3).ok)
	var model: WorksCardModel = WorksCardModel.build(s, w, id, null)
	var who: Array = []
	for ln: Array in model.feed_lines:
		if ln[0] == "CARD_FEED_WHO":
			who.append(ln[1])
	assert_eq(who.size(), 2, "Träger und Rückezüge")
	var fw: Array = []
	for e: Array in who:
		if e[0] == "forwarder":
			fw = e
	assert_eq(fw[1] as int, 3, "zugewiesen")
	assert_eq(fw[2] as int, 1, "automatisch")
	assert_gt(fw[3] as float, 0.0, "Stämme/min")


# --- Review R1 -------------------------------------------------------------------------------


func test_orphan_assignment_does_not_block_heads() -> void:
	var s: GameSession = _session(10, 0, 2)
	var ids: PackedInt32Array = s.state.works.intake_ids()
	var a: String = HrBoard.intake_target(ids[0])
	var b: String = HrBoard.intake_target(ids[1])
	assert_true(_hr(s, "carrier", a, 6).ok)
	assert_true(_hr(s, "carrier", b, 4).ok)
	s.state.works.map.remove(ids[0])
	# Die verwaiste Zeile zählt nicht mehr: 6 Köpfe sind wieder frei.
	assert_true(_hr(s, "carrier", HrBoard.TRADER, 6).ok)
	assert_eq(s.state.progress.hr.count("carrier", a), 0, "verwaiste Zuteilung bereinigt")
	assert_eq(s.state.progress.hr.assigned("carrier"), 10)


func test_prune_on_settle_and_assigned_valid() -> void:
	var b: HrBoard = HrBoard.new()
	var ids: PackedInt32Array = [3]
	b.set_count("carrier", "intake:3", 2)
	b.set_count("carrier", "intake:9", 5)
	assert_eq(b.assigned_valid("carrier", ids), 2)
	assert_true(b.prune(ids))
	assert_eq(b.assigned("carrier"), 2)
	assert_false(b.prune(ids))
	var s: GameSession = _session(10, 0, 1)
	s.state.progress.hr.set_count("carrier", "intake:999", 4)
	_run(s, 5.0)
	assert_eq(s.state.progress.hr.count("carrier", "intake:999"), 0)


func test_assigned_intake_gets_its_own_share() -> void:
	var s: GameSession = _session(40, 0, 2)
	var ids: PackedInt32Array = s.state.works.intake_ids()
	assert_true(_hr(s, "carrier", HrBoard.intake_target(ids[1]), 40).ok)
	_run(s, 40.0)
	assert_eq(_fed(s, 0), 0, "Annahme 1: nichts")
	assert_gt(_fed(s, 1), 0, "Annahme 2: alles")


func test_split_matches_share_and_auto_only_is_unchanged() -> void:
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	var b: HrBoard = HrBoard.new()
	var ids: PackedInt32Array = [3, 7]
	var crews: Dictionary = {"carrier": 10}
	var plain: Dictionary[int, float] = b.intake_split(h, crews, 100.0, 1.0, ids)
	assert_eq(plain.size(), 1)
	assert_eq(plain[HrBoard.SPLIT_AUTO], 1.0)
	b.set_count("carrier", "intake:7", 4)
	b.set_count("carrier", HrBoard.TRADER, 2)
	var sp: Dictionary[int, float] = b.intake_split(h, crews, 100.0, 1.0, ids)
	var sum: float = 0.0
	for k: int in sp:
		sum += sp[k]
	assert_almost_eq(sum, b.intake_share(h, crews, 100.0, 1.0), 1e-9)
	assert_almost_eq(sp[7], 0.4, 1e-9)
	assert_almost_eq(sp[HrBoard.SPLIT_AUTO], 0.4, 1e-9)


func test_card_splits_auto_heads_by_free_room() -> void:
	var s: GameSession = _session(10, 0, 2)
	var w: FactoryWorks = s.state.works
	var model: WorksCardModel = WorksCardModel.build(s, w, w.intake_ids()[0], null)
	var auto: float = 0.0
	for ln: Array in model.feed_lines:
		if ln[0] == "CARD_FEED_WHO":
			auto = (ln[1] as Array)[2] as float
	assert_almost_eq(auto, 5.0, 0.01, "zwei gleiche Annahmen teilen die Standard-Köpfe")
