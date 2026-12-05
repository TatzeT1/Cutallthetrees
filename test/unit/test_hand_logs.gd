extends GutTest
## Handholz (M5.7 Holzwirtschaft Teil 2, M5.8 B2 `docs/FORTSCHRITT.md` 6): gefällte Stämme im
## Hand-Polter, Trage, Pick-up-Pritsche, Verkauf beim Händler (Kapital + Gewicht × N × Preis × 1,25
## × Direktvermarktung), Speichern/Laden, Determinismus und Koop-Digest.

## Rostige Axt (0,5 Bäume je Schlag): ein Baum fällt nach wenigen Schlägen.
const RUSTY_AXE: int = 7

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session(p_seed: int = 77) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1000.0
	st.tool_level = RUSTY_AXE
	return GameSession.new(defs, st, p_seed)


## Legt [param n] Stämme der Klasse 1 in einen Hand-Polter bei (x, z) (Art hand).
func _place_logs(s: GameSession, x: float, z: float, n: int) -> void:
	for i: int in n:
		s.state.progress.piles.add_hand_log(
			HandLogs.code(1, false),
			HandLogs.to_cm(x),
			HandLogs.to_cm(z),
			LogPiles.ART_HAND,
			s.state.sim_tick,
			defs.progress.haulers
		)


func _pile_logs(s: GameSession) -> int:
	return s.state.progress.piles.hand_count()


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
	var h: DefsHandLogs.HandLogsDef = defs.hand_logs
	assert_true(h.enabled)
	assert_eq(h.carry, PackedInt32Array([3, 6, 15]))
	assert_eq(h.truck_bed, 20)
	assert_almost_eq(h.hand_delivery_mult, 1.25, 1e-9)
	assert_eq(h.capacity(0), 3)
	assert_eq(h.capacity(9), 15, "begrenzt auf die letzte Stufe")
	assert_not_null(defs.get_vehicle(h.truck_model), "Pick-up existiert")
	assert_not_null(defs.get_upgrade("log_pickup"), "Abholservice-Knoten im Pfad Logistik")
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
	# Ohne Abschnitt: Handholz aus, die Daten bleiben gültig.
	var raw2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	raw2.erase("hand_logs")
	var off: Defs = Defs.from_dict(raw2)
	assert_false(off.hand_logs.enabled)
	assert_true(off.is_valid(), "ohne Handholz-Abschnitt gültig: %s" % str(off.errors))


# --- Kern -------------------------------------------------------------------------------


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
	assert_eq(HandLogs.value(k, paid, 7.0, 1.0), 0.0, "ein bezahlter Altstamm bringt nur den Rest")


func test_scaled_code_for_plantation_logs() -> void:
	var s: GameSession = _session()
	var k: Concession = s.concession()
	var c: int = HandLogs.code_scaled(1, 0.4)
	assert_eq(HandLogs.cls_of(c), 1)
	assert_almost_eq(HandLogs.scale_of(c), 0.4, 1e-9)
	assert_eq(HandLogs.scale_of(HandLogs.code(1, false)), 1.0, "ohne Skalierung")
	assert_eq(HandLogs.code_scaled(1, 1.0), HandLogs.code(1, false), "Faktor 1 = normaler Stamm")
	var plain: float = HandLogs.value(k, HandLogs.code(1, false), 10.0, 1.0)
	assert_almost_eq(HandLogs.value(k, c, 10.0, 1.0), 0.4 * plain, 1e-9)
	assert_almost_eq(HandLogs.scale_of(HandLogs.code_scaled(1, 99.0)), 4.095, 1e-9, "begrenzt")
	# Trage und Sanitize behalten den Faktor.
	assert_eq(HandLogs.codes_from([c], 5), PackedInt32Array([c]))
	var back: int = HandLogs.sanitize_codes(PackedInt32Array([HandLogs.code_scaled(9, 0.5)]), 5)[0]
	assert_eq(HandLogs.cls_of(back), 4)
	assert_almost_eq(HandLogs.scale_of(back), 0.5, 1e-9)
	assert_eq(HandLogs.to_cm(1.234), 123)
	assert_eq(HandLogs.to_cm(INF), 0)


# --- Partie -------------------------------------------------------------------------------


func test_bot_fells_carries_and_sells() -> void:
	var s: GameSession = _session()
	var t: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	assert_not_null(t)
	var cls: int = s.forest().class_of(s.state, t)
	var capital: float = s.state.capital
	var r: CommandResult = _fell(s, t)
	assert_true(r.data["deferred"] as bool, "Schlag wartet auf den Abholer")
	assert_eq(s.state.capital, capital, "Handfällen zahlt nicht sofort")
	assert_eq(r.number("earned"), 0.0)
	var piles: LogPiles = s.state.progress.piles
	assert_eq(piles.hand_piles.size(), 1, "Stamm im Hand-Polter am Stumpf")
	assert_eq(s.state.hand_logs.world.size(), 0, "keine losen Stämme mehr")
	var pile: Array = piles.hand_piles[0]
	var first: int = (pile[4] as Array)[0] as int
	assert_eq(pile[3] as String, LogPiles.ART_HAND)
	assert_almost_eq(LogCommands.pile_pos_of(pile).x, t.wx, 0.01)
	assert_almost_eq(LogCommands.pile_pos_of(pile).y, t.wz, 0.01)
	assert_eq(HandLogs.cls_of(first), cls, "Baumklasse am Stamm")
	assert_false(HandLogs.is_paid(first))
	assert_eq(s.state.progress.rot_hand.size(), 1, "Fällung für die Verrottung gemerkt")
	assert_eq((s.state.progress.rot_hand[0] as Array)[0] as int, LogCommands.rot_key(t.gx, t.gz))
	# Zu weit weg: nichts zu nehmen.
	assert_true(s.apply(GameCommand.teleport(t.wx + 9.0, t.wz, 0.0)).ok)
	assert_eq(s.apply(GameCommand.pile_take()).reason, HandLogs.NOTHING)
	assert_eq(s.apply(GameCommand.pile_take(pile[0] as int)).reason, HandLogs.TOO_FAR)
	assert_true(s.apply(GameCommand.teleport(t.wx + 1.0, t.wz, 0.0)).ok)
	var up: CommandResult = s.apply(GameCommand.pile_take())
	assert_true(up.ok)
	assert_eq(s.state.host().logs.size(), 1, "auf der Trage")
	assert_eq(_pile_logs(s), 0)
	assert_eq(piles.hand_piles.size(), 0, "leerer Polter verschwindet")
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


func test_direct_marketing_raises_the_trader_factor() -> void:
	var s: GameSession = _session()
	s.state.upgrades["direct_marketing"] = true
	var k: Concession = s.concession()
	var stand: Vector2 = defs.hand_logs.trader
	s.state.host().logs = PackedInt32Array([HandLogs.code(1, false)])
	assert_true(s.apply(GameCommand.body(stand.x + 1.0, stand.y, 0.0)).ok)
	var mult: float = defs.hand_logs.hand_delivery_mult * 1.08
	var prev: HandLogs.Payout = HandLogCommands.sale_preview(
		defs, s.eco, k, s.state, s.state.host()
	)
	var c0: float = s.state.capital
	assert_true(s.apply(GameCommand.hand_drop("trader")).ok)
	var each: float = k.weight(1) * k.price_factor(1) * _unit(s) * mult
	assert_almost_eq(s.state.capital - c0, each, 1e-9, "1,25 × 1,08 = 1,35")
	assert_almost_eq(prev.money, each, 1e-9, "Vorschau zeigt denselben Betrag")


## Paket K1 (F7.2): Die Verkaufs-Vorschau zählt Waren der Trage mit; Wert = Ergebnis von
## [method FactoryCarry.sell].
func test_sale_preview_counts_goods_on_the_carrier() -> void:
	var s: GameSession = _session()
	var stand: Vector2 = defs.hand_logs.trader
	assert_true(s.apply(GameCommand.body(stand.x + 1.0, stand.y, 0.0)).ok)
	var me: PlayerState = s.state.host()
	var none: HandLogs.Payout = HandLogCommands.sale_preview(
		defs, s.eco, s.concession(), s.state, me
	)
	assert_eq(none.goods, 0, "keine Waren auf der Trage")
	assert_eq(none.count, 0)
	me.goods = {"planks": [3, 4.2]}
	var prev: HandLogs.Payout = HandLogCommands.sale_preview(
		defs, s.eco, s.concession(), s.state, me
	)
	assert_not_null(prev)
	assert_eq(prev.count, 0, "keine Stämme")
	assert_eq(prev.goods, 3)
	var pv: Dictionary = FactoryCarry.preview(defs, s.eco, s.state, me)
	assert_almost_eq(prev.goods_money, pv["money"] as float, 1e-9)
	var c0: float = s.state.capital
	var res: Dictionary = FactoryCarry.sell(s, me)
	assert_eq(res["count"] as int, 3)
	assert_almost_eq(s.state.capital - c0, prev.goods_money, 1e-9, "Vorschau = Erlös")
	assert_true(me.goods.is_empty())


func test_carry_stages_limit_pickup() -> void:
	var s: GameSession = _session()
	_place_logs(s, 0.0, 0.0, 20)
	assert_true(s.apply(GameCommand.teleport(0.5, 0.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.pile_take()).ok)
	assert_eq(s.state.host().logs.size(), 3, "Trage 3")
	assert_eq(s.apply(GameCommand.pile_take()).reason, HandLogs.NOTHING, "voll")
	s.state.progress.owned.append("strap")
	assert_true(s.apply(GameCommand.pile_take()).ok)
	assert_eq(s.state.host().logs.size(), 6, "Tragegurt 6")
	s.state.progress.owned.append("hand_cart")
	assert_true(s.apply(GameCommand.pile_take()).ok)
	assert_eq(s.state.host().logs.size(), 15, "Handkarren 15")
	# Ablegen: alles wieder in einem Polter.
	assert_true(s.apply(GameCommand.pile_put()).ok)
	assert_eq(s.state.host().logs.size(), 0)
	assert_eq(_pile_logs(s), 20)


func test_pickup_truck_bed_20_and_sale() -> void:
	var s: GameSession = _session()
	var k: Concession = s.concession()
	_place_logs(s, 50.0, 0.0, 25)
	assert_true(s.apply(GameCommand.debug("give_vehicle", 0.0, "pickup")).ok)
	assert_true(s.apply(GameCommand.place("pickup", 51.0, 0.0, 0.0)).ok)
	# Zu Fuß Trage voll, dann auf die Pritsche umladen.
	assert_true(s.apply(GameCommand.teleport(50.5, 0.0, 0.0)).ok)
	assert_true(s.apply(GameCommand.pile_take()).ok)
	assert_true(s.apply(GameCommand.hand_drop("truck")).ok)
	assert_eq(s.state.host().truck_logs.size(), 3)
	assert_true(s.apply(GameCommand.board("pickup")).ok)
	assert_true(s.apply(GameCommand.pile_take()).ok)
	assert_eq(s.state.host().truck_logs.size(), 20, "Pritsche 20")
	assert_eq(_pile_logs(s), 25 - 20, "Rest bleibt im Polter")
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
	assert_eq(s.apply(GameCommand.pile_take()).reason, CommandResult.NOT_POSSIBLE)
	assert_eq(s.apply(GameCommand.pile_put()).reason, CommandResult.NOT_POSSIBLE)


func test_service_effect_no_longer_pays_strikes() -> void:
	# M5.8 B2: Den Abholservice gibt es nicht mehr; auch mit dem alten Knoten zahlt kein Schlag.
	var s: GameSession = _session()
	s.state.upgrades["log_pickup"] = true
	var t: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	var c0: float = s.state.capital
	var r: CommandResult = _fell(s, t)
	assert_true(r.data["deferred"] as bool, "Schlag wartet auf den Abholer")
	assert_eq(s.state.capital, c0)
	assert_eq(_pile_logs(s), 1)
	s.advance(5.0)
	assert_eq(_pile_logs(s), 1, "kein Abholservice: der Stamm bleibt, bis Abholer kommen")


# --- Spielstand, Determinismus, Koop ---------------------------------------------------------


func test_save_roundtrip_keeps_piles_and_digest() -> void:
	var s: GameSession = _session()
	var t: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	_fell(s, t)
	var t2: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	_fell(s, t2)
	assert_true(s.apply(GameCommand.teleport(t.wx + 0.5, t.wz, 0.0)).ok)
	assert_true(s.apply(GameCommand.pile_take(-1, 1)).ok)
	var text: String = SaveCodec.serialize(s.state, 1.0e9)
	var back: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs, 1.0e9)
	assert_true(back.ok, back.error)
	assert_eq(back.state.digest(), s.state.digest(), "Rundlauf bitgleich")
	assert_eq(back.state.host().logs, s.state.host().logs)
	assert_eq(back.state.progress.piles.hand_count(), s.state.progress.piles.hand_count())
	assert_eq(back.state.progress.rot_hand, s.state.progress.rot_hand)
	assert_eq(back.state.version, GameState.SAVE_VERSION)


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
	var p: PlayerState = PlayerState.from_dict("p-x", {"logs": [1, 257, -1, "a", 99999999]})
	assert_eq(p.logs, PackedInt32Array([1, 257]))


func _replay() -> GameSession:
	var s: GameSession = _session(5)
	assert_true(s.apply(_as(GameCommand.join("Kollege"), "p-2")).ok)
	var t: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	_fell(s, t)
	var t2: ForestCells.TreeInfo = _tree_near(s, 40.0, 70.0)
	_fell(s, t2, "p-2")
	assert_true(s.apply(_as(GameCommand.teleport(t.wx + 0.5, t.wz, 0.0), "p-host")).ok)
	assert_true(s.apply(_as(GameCommand.pile_take(-1, 1), "p-host")).ok)
	assert_true(s.apply(_as(GameCommand.teleport(t2.wx + 0.5, t2.wz, 0.0), "p-2")).ok)
	assert_true(s.apply(_as(GameCommand.pile_take(-1, 1), "p-2")).ok)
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
	var cmd: Dictionary = JSON.parse_string(JSON.stringify(GameCommand.pile_put()))
	assert_eq(GameCommand.check(cmd), "")
	assert_true(a.apply(cmd).ok)
	assert_true(b.apply(GameCommand.pile_put()).ok)
	assert_eq(a.state.digest(), b.state.digest())


func test_target_switch_credits_the_lost_notch() -> void:
	# Reviewer-Fund: Ein Schlag zahlt nichts (Stamm im Polter); eine Kerbe, die durch einen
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
	# Reviewer-Fund: Nach dem Spielende fließt kein Geld mehr (Händler); Polter bleiben liegen.
	var s: GameSession = _session(77)
	_place_logs(s, 60.0, 0.0, 3)
	s.state.host().logs = PackedInt32Array([HandLogs.code(1, false)])
	var stand: Vector2 = defs.hand_logs.trader
	assert_true(s.apply(GameCommand.body(stand.x + 1.0, stand.y, 0.0)).ok)
	s.state.felled = defs.target_trees
	assert_true(s.is_finished())
	var c0: float = s.state.capital
	var e0: float = s.state.total_earned
	s.advance(5.0)
	var sold: CommandResult = s.apply(GameCommand.hand_drop(HandLogs.WHERE_TRADER))
	assert_false(sold.ok)
	assert_eq(sold.reason, CommandResult.FINISHED)
	assert_eq(s.apply(GameCommand.pile_take()).reason, CommandResult.FINISHED)
	assert_eq(s.state.capital, c0)
	assert_eq(s.state.total_earned, e0)
	assert_eq(_pile_logs(s), 3, "nach dem Ende holt keiner mehr Holz")


func test_bad_drop_target_is_rejected() -> void:
	for where: String in ["mars", "ground"]:
		var cmd: Dictionary = GameCommand.hand_drop(where)
		assert_eq(GameCommand.check(cmd), "bad_where", where)
		var s: GameSession = _session()
		assert_eq(s.apply(cmd).reason, CommandResult.BAD_COMMAND)


func test_hand_logs_off_without_section_pays_on_strike() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Defs.DEFAULT_PATH))
	raw.erase("hand_logs")
	var keep: Array = []
	var gone: PackedStringArray = [
		"log_pickup",
		"dispatch_1",
		"dispatch_2",
		"dispatch_3",
		"direct_marketing",
		"yard_order",
		"order_hotline",
		"mobile_stand",
		"carrier_cart"
	]
	for u: Variant in raw["upgrades"]:
		if not (str((u as Dictionary)["id"]) in gone):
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
	assert_eq(s.apply(GameCommand.pile_take()).reason, CommandResult.NOT_POSSIBLE)


func test_direct_api_of_hand_logs() -> void:
	var s: GameSession = _session()
	var k: Concession = s.concession()
	var h: HandLogs = HandLogs.new()
	assert_almost_eq(defs.hand_logs.duty(0), 0.2, 1e-9)
	assert_almost_eq(defs.hand_logs.duty(7), defs.hand_logs.haul_duty[2], 1e-9)
	var codes: PackedInt32Array = [HandLogs.code(0, false), HandLogs.code(2, false)]
	var v: float = HandLogs.value_of(k, codes, 2.0, 1.25)
	assert_almost_eq(
		v, HandLogs.value(k, codes[0], 2.0, 1.25) + HandLogs.value(k, codes[1], 2.0, 1.25), 1e-12
	)
	var sold: HandLogs.Payout = h.sell(defs, k, codes, 2.0)
	assert_almost_eq(sold.money, v, 1e-12)
	assert_eq(h.delivered, 2)
	var sold2: HandLogs.Payout = h.sell(defs, k, codes, 2.0, 1.08)
	assert_almost_eq(sold2.money, v * 1.08, 1e-12, "Faktor der Direktvermarktung")
	assert_eq(
		HandLogs.sanitize_codes(PackedInt32Array([HandLogs.code(9, true)]), 5),
		PackedInt32Array([HandLogs.code(4, true)])
	)
	assert_eq(HandLogs.codes_from([3, 2.0, "x"], 1), PackedInt32Array([3]), "Obergrenze")
	# Befehlsschicht direkt: Schlag aufgeschoben, Polter, Gutschrift.
	var m: Economy.Modifiers = s.eco.modifiers(s.state)
	assert_true(HandLogCommands.deferred(defs, 1.0))
	assert_false(HandLogCommands.deferred(defs, HandFelled.SWATH_MIN_TREES), "Schneise zahlt")
	assert_eq(HandLogCommands.capacity(defs, m), 3)
	assert_gt(HandLogCommands.unit(s.eco, k, s.state, m), 0.0)
	var c0: float = s.state.capital
	HandLogCommands.credit(s.state, 5.0)
	assert_eq(s.state.capital, c0 + 5.0)
	var t: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	assert_eq(HandLogCommands.spawn(defs, s.state, [t], PackedInt32Array([1])), 1)
	assert_eq(_pile_logs(s), 1)
	assert_eq(s.state.progress.rot_hand.size(), 1)
	var out: Dictionary = {}
	assert_eq(
		HandLogCommands.run(
			defs,
			s.eco,
			k,
			s.state,
			GameCommand.HAND_DROP,
			GameCommand.hand_drop("ground"),
			s.state.host(),
			out
		),
		CommandResult.NOT_POSSIBLE
	)
