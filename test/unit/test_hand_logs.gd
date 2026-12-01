extends GutTest
## Handholz (M5.7 Holzwirtschaft Teil 2, `docs/HOLZWIRTSCHAFT.md` 7.3, 9.3): Stämme am Stumpf,
## Trage, Pick-up-Pritsche, Verkauf beim Händler (Kapital + Gewicht × N × Preis × 1,25),
## 200er-Grenze ohne Verlust, Abholservice, Speichern/Laden, Determinismus und Koop-Digest.

## Rostige Axt (0,5 Bäume je Schlag): ein Baum fällt nach wenigen Schlägen.
const RUSTY_AXE: int = 7

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session(p_seed: int = 77, service: bool = false) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1000.0
	st.tool_level = RUSTY_AXE
	if service:
		st.upgrades["log_pickup"] = true
	return GameSession.new(defs, st, p_seed)


func _as(cmd: Dictionary, pid: String) -> Dictionary:
	cmd["player"] = pid
	return cmd


func _tree_near(s: GameSession, wx: float, wz: float) -> ForestCells.TreeInfo:
	var fs: ForestState = s.forest()
	return fs.cells().nearest_tree(wx, wz, 30.0, fs.standing_check(s.state))


## Spieler neben den Baum stellen und schlagen, bis er fällt. Gibt das letzte Ergebnis zurück.
func _fell(s: GameSession, t: ForestCells.TreeInfo, pid: String = "") -> CommandResult:
	assert_true(s.apply(_as(GameCommand.teleport(t.wx + 1.5, t.wz, 0.0), pid)).ok)
	for i: int in 400:
		var r: CommandResult = s.apply(_as(GameCommand.strike(t.gx, t.gz), pid))
		assert_true(r.ok, "Schlag %d" % (i + 1))
		if not (r.data["cells"] as Array).is_empty():
			return r
	fail_test("Baum fiel nicht")
	return null


func _unit(s: GameSession) -> float:
	return s.concession().factor(s.state.felled) * s.eco.price_per_tree(s.state)


# --- Daten ------------------------------------------------------------------------------


func test_balance_has_hand_logs_section() -> void:
	var h: DefsFactory.HandLogsDef = defs.hand_logs
	assert_true(h.enabled)
	assert_eq(h.world_cap, 200)
	assert_eq(h.carry, PackedInt32Array([3, 6, 15]))
	assert_eq(h.truck_bed, 20)
	assert_almost_eq(h.hand_delivery_mult, 1.25, 1e-9)
	assert_eq(h.capacity(0), 3)
	assert_eq(h.capacity(9), 15, "begrenzt auf die letzte Stufe")
	assert_not_null(defs.get_vehicle(h.truck_model), "Pick-up existiert")
	assert_not_null(defs.get_upgrade("log_pickup"), "Abholservice im Pfad Logistik")
	# M5.8: Tragegurt und Handkarren sind Händler-Artikel (Konzernbesitz).
	for id: String in ["strap", "hand_cart"]:
		assert_not_null(defs.progress.shop_item(id), id)


func test_validator_rejects_bad_hand_logs() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	var hl: Dictionary = raw["hand_logs"]
	hl["carry"] = [6, 3, 15]
	hl["truck_model"] = "fahrrad"
	hl["haul_duty"] = [0.1]
	hl["hand_delivery_mult"] = 0.5
	var bad: Defs = Defs.from_dict(raw)
	assert_false(bad.is_valid())
	var text: String = "\n".join(bad.errors)
	assert_string_contains(text, "hand_logs.carry[1]")
	assert_string_contains(text, "hand_logs.truck_model")
	assert_string_contains(text, "hand_logs.haul_duty")
	assert_string_contains(text, "hand_logs.hand_delivery_mult")
	# Ohne Abschnitt: Handholz aus, aber dann darf kein Knoten carry_stage/log_service tragen.
	var raw2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	raw2.erase("hand_logs")
	var off: Defs = Defs.from_dict(raw2)
	assert_false(off.hand_logs.enabled)
	assert_string_contains("\n".join(off.errors), "log_service braucht den Abschnitt hand_logs")


# --- Kern -------------------------------------------------------------------------------


func test_world_cap_200_without_loss() -> void:
	var s: GameSession = _session()
	var k: Concession = s.concession()
	var h: HandLogs = s.state.hand_logs
	var u: float = 10.0
	for i: int in 200:
		assert_eq(h.place(defs, k, i * 0.5, 0.0, HandLogs.code(1, false), u, false), 0.0)
	assert_eq(h.world.size(), 200)
	var w: float = k.weight(1) * k.price_factor(1) * u
	var got: float = h.place(defs, k, 0.0, 9.0, HandLogs.code(1, false), u, false)
	assert_almost_eq(got, w * defs.hand_logs.overflow_price_factor, 1e-9, "Subunternehmer: halb")
	assert_eq(h.world.size(), 200, "nie mehr als 200 liegen")
	assert_eq(h.overflow, 1)
	assert_almost_eq(
		h.place(defs, k, 0.0, 9.0, HandLogs.code(1, false), u, true), w, 1e-9, "Abholservice: voll"
	)
	assert_eq(h.place(defs, k, 0.0, 9.0, HandLogs.code(1, true), u, true), 0.0, "bezahlt: nichts")
	assert_eq(h.overflow, 3, "jeder Überlauf gezählt")


func test_take_near_nearest_first_and_capacity() -> void:
	var h: HandLogs = HandLogs.new()
	var s: GameSession = _session()
	var k: Concession = s.concession()
	for x: float in [3.0, 0.5, 1.0, 1.5, 0.0]:
		h.place(defs, k, x, 0.0, HandLogs.code(int(x * 2.0) % 5, false), 1.0, false)
	var got: PackedInt32Array = h.take_near(0.0, 0.0, 2.0, 3)
	assert_eq(got.size(), 3, "Trage voll")
	assert_eq(HandLogs.cls_of(got[0]), 0, "nächster zuerst")
	assert_eq(HandLogs.cls_of(got[1]), 1)
	assert_eq(HandLogs.cls_of(got[2]), 2)
	assert_eq(h.world.size(), 2)
	assert_eq(h.take_near(0.0, 0.0, 2.0, 5).size(), 1, "3 m liegt außerhalb")
	assert_eq(h.world.size(), 1)


func test_value_uses_class_weight_n_and_price() -> void:
	var s: GameSession = _session()
	var k: Concession = s.concession()
	var palm: int = defs.world.class_index("palm")
	var c: int = HandLogs.code(palm, false)
	var v: float = HandLogs.value(k, c, 7.0, 1.25)
	assert_almost_eq(v, k.weight(palm) * k.price_factor(palm) * 7.0 * 1.25, 1e-9)
	var paid: int = HandLogs.code(palm, true)
	assert_almost_eq(
		HandLogs.value(k, paid, 7.0, 1.25), k.weight(palm) * k.price_factor(palm) * 7.0 * 0.25, 1e-9
	)
	assert_eq(
		HandLogs.value(k, paid, 7.0, 1.0), 0.0, "Abholservice zahlt Bezahltes nicht noch einmal"
	)


# --- Partie -------------------------------------------------------------------------------


func test_bot_fells_carries_and_sells() -> void:
	var s: GameSession = _session()
	var t: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	assert_not_null(t)
	var cls: int = s.forest().class_of(s.state, t)
	var capital: float = s.state.capital
	var r: CommandResult = _fell(s, t)
	assert_true(r.data["deferred"] as bool, "Schlag wartet auf den Händler")
	assert_eq(s.state.capital, capital, "Handfällen zahlt nicht sofort")
	assert_eq(r.number("earned"), 0.0)
	assert_eq(s.state.hand_logs.world.size(), 1, "Stamm am Stumpf")
	var l: HandLogs.Log = s.state.hand_logs.world[0]
	assert_almost_eq(l.pos().x, t.wx, 0.01)
	assert_almost_eq(l.pos().y, t.wz, 0.01)
	assert_eq(HandLogs.cls_of(l.code), cls, "Baumklasse am Stamm")
	# Zu weit weg: nichts aufzuheben.
	assert_true(s.apply(GameCommand.teleport(t.wx + 9.0, t.wz, 0.0)).ok)
	assert_eq(s.apply(GameCommand.hand_pickup()).reason, HandLogs.NOTHING)
	assert_true(s.apply(GameCommand.teleport(t.wx + 1.0, t.wz, 0.0)).ok)
	var up: CommandResult = s.apply(GameCommand.hand_pickup())
	assert_true(up.ok)
	assert_eq(s.state.host().logs.size(), 1, "auf der Trage")
	assert_eq(s.state.hand_logs.world.size(), 0)
	assert_true(GameEvent.type_of(up.events[0]) == GameEvent.HAND_LOGS)
	# Abgabe außerhalb der Händlerzone scheitert.
	assert_eq(s.apply(GameCommand.hand_drop("trader")).reason, HandLogs.TOO_FAR)
	var stand: Vector2 = defs.hand_logs.trader
	assert_true(s.apply(GameCommand.body(stand.x + 1.0, stand.y, 0.0)).ok)
	var expect: float = (
		s.state.capital
		+ (
			s.concession().weight(cls)
			* s.concession().price_factor(cls)
			* _unit(s)
			* defs.hand_logs.hand_delivery_mult
		)
	)
	var sold: CommandResult = s.apply(GameCommand.hand_drop("trader"))
	assert_true(sold.ok, sold.reason)
	assert_almost_eq(s.state.capital, expect, 1e-9, "Kapital + Gewicht × N × Preis × 1,25")
	assert_eq(s.state.host().logs.size(), 0)
	assert_eq(s.state.hand_logs.delivered, 1)
	assert_eq(int(sold.number("count")), 1)


func test_carry_stages_limit_pickup() -> void:
	var s: GameSession = _session()
	var k: Concession = s.concession()
	for i: int in 20:
		s.state.hand_logs.place(defs, k, 0.1 * i, 0.0, HandLogs.code(1, false), 1.0, false)
	assert_true(s.apply(GameCommand.teleport(0.5, 0.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.hand_pickup()).ok)
	assert_eq(s.state.host().logs.size(), 3, "Trage 3")
	assert_eq(s.apply(GameCommand.hand_pickup()).reason, HandLogs.NOTHING, "voll")
	s.state.progress.owned.append("strap")
	assert_true(s.apply(GameCommand.hand_pickup()).ok)
	assert_eq(s.state.host().logs.size(), 6, "Tragegurt 6")
	s.state.progress.owned.append("hand_cart")
	assert_true(s.apply(GameCommand.hand_pickup()).ok)
	assert_eq(s.state.host().logs.size(), 15, "Handkarren 15")
	# Ablegen am Boden: alles wieder in der Welt.
	assert_true(s.apply(GameCommand.hand_drop("ground")).ok)
	assert_eq(s.state.host().logs.size(), 0)
	assert_eq(s.state.hand_logs.world.size(), 20)


func test_pickup_truck_bed_20_and_sale() -> void:
	var s: GameSession = _session()
	var k: Concession = s.concession()
	for i: int in 25:
		s.state.hand_logs.place(defs, k, 50.0 + 0.1 * i, 0.0, HandLogs.code(1, false), 1.0, false)
	assert_true(s.apply(GameCommand.debug("give_vehicle", 0.0, "pickup")).ok)
	assert_true(s.apply(GameCommand.place("pickup", 51.0, 0.0, 0.0)).ok)
	# Zu Fuß Trage voll, dann auf die Pritsche umladen.
	assert_true(s.apply(GameCommand.teleport(50.5, 0.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.hand_pickup()).ok)
	assert_true(s.apply(GameCommand.hand_drop("truck")).ok)
	assert_eq(s.state.host().truck_logs.size(), 3)
	assert_true(s.apply(GameCommand.board("pickup")).ok)
	assert_true(s.apply(GameCommand.hand_pickup()).ok)
	assert_eq(s.state.host().truck_logs.size(), 20, "Pritsche 20")
	assert_eq(s.state.hand_logs.world.size(), 25 - 20, "Rest bleibt liegen")
	# Zum Händler fahren und verkaufen.
	var stand: Vector2 = defs.hand_logs.trader
	var pose: PackedFloat64Array = [stand.x + 4.0, stand.y, 0.0]
	assert_true(s.apply(GameCommand.body(stand.x + 4.0, stand.y, 0.0, pose)).ok)
	var c0: float = s.state.capital
	var sold: CommandResult = s.apply(GameCommand.hand_drop("trader"))
	assert_true(sold.ok, sold.reason)
	assert_eq(int(sold.number("count")), 20)
	var each: float = k.weight(1) * k.price_factor(1) * _unit(s) * defs.hand_logs.hand_delivery_mult
	assert_almost_eq(s.state.capital - c0, 20.0 * each, 1e-6)
	assert_eq(s.state.host().truck_logs.size(), 0)


func test_other_vehicles_cannot_carry() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.debug("give_vehicle", 0.0, "bulldozer")).ok)
	assert_true(s.apply(GameCommand.board("bulldozer")).ok)
	assert_eq(s.apply(GameCommand.hand_pickup()).reason, CommandResult.NOT_POSSIBLE)


func test_service_pays_strikes_and_collects_logs() -> void:
	var s: GameSession = _session(77, true)
	var t: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	var c0: float = s.state.capital
	var r: CommandResult = _fell(s, t)
	assert_false(r.data["deferred"] as bool, "mit Abholservice zahlt der Schlag")
	assert_gt(s.state.capital, c0)
	assert_eq(s.state.hand_logs.world.size(), 1, "Stamm liegt trotzdem (Träger holen ihn)")
	assert_true(HandLogs.is_paid(s.state.hand_logs.world[0].code))
	# Ein alter, unbezahlter Stamm (von vor dem Abholservice) bringt beim Abholen ×1.
	var k: Concession = s.concession()
	s.state.hand_logs.place(defs, k, 5.0, 5.0, HandLogs.code(1, false), 0.0, true, s.state.sim_tick)
	var c1: float = s.state.capital
	var expect: float = c1 + k.weight(1) * k.price_factor(1) * _unit(s)
	var ar: GameSession.AdvanceResult = s.advance(defs.hand_logs.service_linger_s - 1.0)
	assert_eq(s.state.hand_logs.world.size(), 2, "liegen noch")
	ar = s.advance(2.0)
	assert_eq(s.state.hand_logs.world.size(), 0, "abgeholt")
	assert_true(ar.has(GameEvent.HAND_LOGS))
	assert_almost_eq(s.state.capital, expect, maxf(1e-6, expect * 1e-9), "nur der unbezahlte")
	assert_eq(s.state.hand_logs.collected, 2)


func test_paid_log_brings_only_the_premium_at_the_trader() -> void:
	var s: GameSession = _session(77, true)
	var k: Concession = s.concession()
	var stand: Vector2 = defs.hand_logs.trader
	s.state.hand_logs.place(defs, k, stand.x, stand.y, HandLogs.code(1, true), 0.0, true)
	assert_true(s.apply(GameCommand.body(stand.x, stand.y, 0.0)).ok)
	assert_true(s.apply(GameCommand.hand_pickup()).ok)
	var c0: float = s.state.capital
	assert_true(s.apply(GameCommand.hand_drop("trader")).ok)
	var prem: float = (
		k.weight(1) * k.price_factor(1) * _unit(s) * (defs.hand_logs.hand_delivery_mult - 1.0)
	)
	assert_almost_eq(s.state.capital - c0, prem, 1e-9, "Direktanlieferung +25 %")


func test_offline_service_collects_everything() -> void:
	var s: GameSession = _session(77, true)
	var k: Concession = s.concession()
	for i: int in 5:
		s.state.hand_logs.place(defs, k, i, 0.0, HandLogs.code(1, false), 0.0, true)
	var c0: float = s.state.capital
	var ar: GameSession.AdvanceResult = s.advance(0.0, 1.0, 3600.0)
	assert_not_null(ar.offline)
	assert_eq(s.state.hand_logs.world.size(), 0)
	assert_gt(s.state.capital, c0)


# --- Spielstand, Determinismus, Koop ---------------------------------------------------------


func test_save_roundtrip_keeps_logs_and_digest() -> void:
	var s: GameSession = _session()
	var t: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	_fell(s, t)
	var t2: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	_fell(s, t2)
	assert_true(s.apply(GameCommand.teleport(t.wx + 0.5, t.wz, 0.0)).ok)
	assert_true(s.apply(GameCommand.hand_pickup()).ok)
	s.state.hand_logs.world[0].due = 1234
	var text: String = SaveCodec.serialize(s.state, 1.0e9)
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, 1.0e9)
	assert_true(back.ok, back.error)
	assert_eq(back.state.digest(), s.state.digest(), "Rundlauf bitgleich")
	assert_eq(back.state.host().logs, s.state.host().logs)
	assert_eq(back.state.hand_logs.world.size(), s.state.hand_logs.world.size())
	assert_eq(back.state.hand_logs.world[0].due, 1234)
	assert_eq(back.state.version, GameState.SAVE_VERSION, "kein neuer Spielstand nötig (v6)")


func test_part1_world_format_and_broken_entries_load() -> void:
	var d: Dictionary = {
		"delivered": 3,
		"world": [[120, -340, 2], [1, 2], "kaputt", [5, 6, 999, 1, 77], [7, 8, -3]],
	}
	var h: HandLogs = HandLogs.from_dict(d)
	assert_eq(h.delivered, 3)
	assert_eq(h.world.size(), 3)
	assert_eq(h.world[0].x_cm, 120)
	assert_false(HandLogs.is_paid(h.world[0].code))
	assert_eq(HandLogs.cls_of(h.world[1].code), HandLogs.CLS_MASK, "Klasse begrenzt")
	assert_true(HandLogs.is_paid(h.world[1].code))
	assert_eq(h.world[1].due, 77)
	h.sanitize(5)
	assert_eq(HandLogs.cls_of(h.world[1].code), 4, "auf die Spieldaten begrenzt")
	var p: PlayerState = PlayerState.from_dict("p-x", {"logs": [1, 257, -1, "a", 99999]})
	assert_eq(p.logs, PackedInt32Array([1, 257]))


func _replay() -> GameSession:
	var s: GameSession = _session(5)
	assert_true(s.apply(_as(GameCommand.join("Kollege"), "p-2")).ok)
	var t: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	_fell(s, t)
	var t2: ForestCells.TreeInfo = _tree_near(s, 40.0, 10.0)
	_fell(s, t2, "p-2")
	assert_true(s.apply(_as(GameCommand.teleport(t.wx + 0.5, t.wz, 0.0), "p-host")).ok)
	assert_true(s.apply(_as(GameCommand.hand_pickup(), "p-host")).ok)
	assert_true(s.apply(_as(GameCommand.teleport(t2.wx + 0.5, t2.wz, 0.0), "p-2")).ok)
	assert_true(s.apply(_as(GameCommand.hand_pickup(), "p-2")).ok)
	var stand: Vector2 = defs.hand_logs.trader
	assert_true(s.apply(_as(GameCommand.teleport(stand.x, stand.y, 0.0), "p-2")).ok)
	assert_true(s.apply(_as(GameCommand.hand_drop("trader"), "p-2")).ok)
	s.advance(3.0)
	return s


func test_determinism_and_coop_digest() -> void:
	var a: GameSession = _replay()
	var b: GameSession = _replay()
	assert_eq(a.state.digest(), b.state.digest(), "gleiche Befehle, gleicher Zustand")
	assert_eq(a.state.host().logs.size(), 1, "Host trägt seinen Stamm")
	assert_eq(a.state.player("p-2").logs.size(), 0, "Kollege hat verkauft")
	assert_eq(a.state.hand_logs.delivered, 1)
	# Trage je Spieler im Digest: ein Stamm mehr beim Host ändert den Hash.
	var c: GameState = a.state.copy()
	c.host().logs = PackedInt32Array([1, 1])
	assert_ne(c.digest(), a.state.digest())
	# Über JSON (wie im Netz) angewendet: derselbe Zustand.
	var cmd: Dictionary = JSON.parse_string(JSON.stringify(GameCommand.hand_drop("ground")))
	assert_eq(GameCommand.check(cmd), "")
	assert_true(a.apply(cmd).ok)
	assert_true(b.apply(GameCommand.hand_drop("ground")).ok)
	assert_eq(a.state.digest(), b.state.digest())


func test_target_switch_credits_the_lost_notch() -> void:
	# Reviewer-Fund: Ohne Abholservice zahlt der Schlag nichts; eine Kerbe, die durch einen
	# Zielwechsel verfällt, wird nie ein Stamm und muss deshalb gleich bezahlt werden.
	var s: GameSession = _session()
	s.state.tool_level = 0  # Zahnstocher: ein Schlag fällt keinen Baum.
	var a: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	var fs: ForestState = s.forest()
	var b: ForestCells.TreeInfo = null
	for t: ForestCells.TreeInfo in fs.cells().trees_in_radius(
		a.wx, a.wz, 6.0, fs.standing_check(s.state)
	):
		if t.key() != a.key():
			b = t
			break
	assert_not_null(b)
	assert_true(s.apply(GameCommand.teleport(a.wx + 1.0, a.wz, 0.0)).ok)
	var c0: float = s.state.capital
	var r: CommandResult = s.apply(GameCommand.strike(a.gx, a.gz))
	assert_true(r.ok and (r.data["cells"] as Array).is_empty(), "erster Schlag fällt nicht")
	assert_eq(s.state.capital, c0, "angefangene Kerbe zahlt noch nichts")
	var notch: float = s.state.host().notch
	assert_gt(notch, 0.0)
	var r2: CommandResult = s.apply(GameCommand.strike(b.gx, b.gz))
	assert_true(r2.ok and (r2.data["cells"] as Array).is_empty(), "neues Ziel fällt nicht")
	assert_almost_eq(s.state.capital - c0, notch * _unit(s), 1e-9, "alte Kerbe gutgeschrieben")
	assert_almost_eq(r2.number("earned"), notch * _unit(s), 1e-9)


func test_no_log_income_after_the_end() -> void:
	# Reviewer-Fund: Nach dem Spielende fließt kein Geld mehr (Abholservice, Händler).
	var s: GameSession = _session(77, true)
	_place_logs(s, 60.0, 0.0, 3)
	s.state.host().logs = PackedInt32Array([HandLogs.code(1, false)])
	var stand: Vector2 = defs.hand_logs.trader
	assert_true(s.apply(GameCommand.body(stand.x + 1.0, stand.y, 0.0)).ok)
	s.state.felled = defs.target_trees
	assert_true(s.is_finished())
	var c0: float = s.state.capital
	var e0: float = s.state.total_earned
	s.advance(defs.hand_logs.service_linger_s + 5.0)
	var sold: CommandResult = s.apply(GameCommand.hand_drop(HandLogs.WHERE_TRADER))
	assert_false(sold.ok)
	assert_eq(sold.reason, CommandResult.FINISHED)
	assert_eq(s.state.capital, c0)
	assert_eq(s.state.total_earned, e0)
	assert_eq(s.state.hand_logs.world.size(), 3, "Träger holen nach dem Ende nichts mehr")


func _place_logs(s: GameSession, x: float, z: float, n: int) -> void:
	for i: int in n:
		s.state.hand_logs.place(
			defs, s.concession(), x + 0.05 * i, z, HandLogs.code(1, false), 1.0, false
		)


func test_bad_drop_target_is_rejected() -> void:
	var cmd: Dictionary = GameCommand.hand_drop("mars")
	assert_eq(GameCommand.check(cmd), "bad_where")
	var s: GameSession = _session()
	assert_eq(s.apply(cmd).reason, CommandResult.BAD_COMMAND)


func test_hand_logs_off_without_section_pays_on_strike() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	raw.erase("hand_logs")
	var keep: Array = []
	for u: Variant in raw["upgrades"]:
		if (
			not (str((u as Dictionary)["id"]) in ["log_pickup", "dispatch_1", "direct_marketing"])
		):
			keep.append(u)
	raw["upgrades"] = keep
	var d: Defs = Defs.from_dict(raw)
	assert_true(d.is_valid(), "\n".join(d.errors))
	var st: GameState = GameState.new_game(d)
	st.tool_level = RUSTY_AXE
	var s: GameSession = GameSession.new(d, st, 77)
	var t: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	assert_true(s.apply(GameCommand.teleport(t.wx + 1.5, t.wz, 0.0)).ok)
	var r: CommandResult = s.apply(GameCommand.strike(t.gx, t.gz))
	assert_gt(r.number("earned"), 0.0, "ohne Handholz zahlt der Schlag wie vor M5.7")
	assert_eq(s.apply(GameCommand.hand_pickup()).reason, CommandResult.NOT_POSSIBLE)


func test_direct_api_of_hand_logs() -> void:
	var s: GameSession = _session()
	var k: Concession = s.concession()
	var h: HandLogs = HandLogs.new()
	assert_eq(HandLogs.linger_ticks(defs), 80, "8 s bei 10 Hz")
	assert_almost_eq(defs.hand_logs.duty(0), 0.2, 1e-9)
	assert_almost_eq(defs.hand_logs.duty(7), defs.hand_logs.haul_duty[2], 1e-9)
	var codes: PackedInt32Array = [HandLogs.code(0, false), HandLogs.code(2, false)]
	var v: float = HandLogs.value_of(k, codes, 2.0, 1.25)
	assert_almost_eq(
		v, HandLogs.value(k, codes[0], 2.0, 1.25) + HandLogs.value(k, codes[1], 2.0, 1.25), 1e-12
	)
	assert_eq(h.put_down(defs, k, 3.0, 4.0, codes, 2.0, true, 10), 0.0)
	assert_eq(h.world.size(), 2)
	assert_ne(h.world[0].pos(), h.world[1].pos(), "abgelegt im Kreis, nicht aufeinander")
	assert_eq(h.next_due(), 90, "mit Abholservice gleich eingeplant")
	var arr: Array = h.world[0].to_array()
	assert_eq(arr[4] as int, 90)
	assert_eq(h.collect_due(defs, k, 89, 2.0).count, 0, "noch nicht fällig")
	var pay: HandLogs.Payout = h.collect_due(defs, k, 90, 2.0)
	assert_eq(pay.count, 2)
	assert_almost_eq(pay.money, HandLogs.value_of(k, codes, 2.0, 1.0), 1e-12)
	assert_eq(h.next_due(), -1)
	var sold: HandLogs.Payout = h.sell(defs, k, codes, 2.0)
	assert_almost_eq(sold.money, v, 1e-12)
	assert_eq(h.delivered, 2)
	assert_eq(
		HandLogs.sanitize_codes(PackedInt32Array([HandLogs.code(9, true)]), 5),
		PackedInt32Array([HandLogs.code(4, true)])
	)
	assert_eq(HandLogs.codes_from([3, 2.0, "x"], 1), PackedInt32Array([3]), "Obergrenze")
	# Befehlsschicht direkt: Schlag aufgeschoben, Überlauf, Abholservice, Gutschrift.
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	assert_true(HandLogCommands.deferred(defs, m, 1.0))
	assert_false(HandLogCommands.deferred(defs, m, HandFelled.SWATH_MIN_TREES), "Schneise zahlt")
	assert_eq(HandLogCommands.capacity(defs, m), 3)
	assert_gt(HandLogCommands.unit(s.eco, k, s.state, m), 0.0)
	var c0: float = s.state.capital
	HandLogCommands.credit(s.state, 5.0)
	assert_eq(s.state.capital, c0 + 5.0)
	var t: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	var over: float = HandLogCommands.spawn(
		defs, k, s.state, [t], PackedInt32Array([1]), 1.0, false, false
	)
	assert_eq(over, 0.0)
	assert_eq(s.state.hand_logs.world.size(), 1)
	assert_null(
		HandLogCommands.service(defs, s.eco, k, s.state, true), "ohne Abholservice holt keiner"
	)
	s.state.upgrades["log_pickup"] = true
	var got: HandLogs.Payout = HandLogCommands.service(defs, s.eco, k, s.state, true)
	assert_eq(got.count, 1)
	var out: Dictionary = {}
	assert_eq(
		HandLogCommands.run(
			defs,
			s.eco,
			k,
			s.state,
			GameCommand.HAND_PICKUP,
			GameCommand.hand_pickup(),
			s.state.host(),
			out
		),
		HandLogs.NOTHING
	)
