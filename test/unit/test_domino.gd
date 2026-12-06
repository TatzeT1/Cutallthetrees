extends GutTest
## Domino-Fällen (Entscheidung 2026-12-06): Lizenz-Stufen und Preise, nicht kaufbar vor der Axt,
## ohne Lizenz genau ein Baum, Kegel in Fallrichtung, Determinismus, Spielstand ([DominoFall],
## [StrikeCommand]).

const OpenDefs := preload("res://test/helpers/open_defs.gd")
const AXE: int = 8
const TOOTHPICK: int = 0
const IDS: Array[String] = ["domino_1", "domino_2", "domino_3"]

var defs: Defs
var g: DefsDomino.DominoDef


func before_all() -> void:
	defs = OpenDefs.load_open()
	g = defs.felling.domino


func _session(level: int = AXE) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e9
	ToolKit.set_ladder(st.company, level)
	return GameSession.new(defs, st, 77)


func _fell(t: ForestCells.TreeInfo, dir_deg: float, outcome: String = "clean") -> Dictionary:
	return (
		GameCommand
		. fell(
			{
				"gx": t.gx,
				"gz": t.gz,
				"dir": dir_deg,
				"outcome": outcome,
				"quality": 1.0 if outcome == "clean" else 0.0,
				"secs": 999.0,
			}
		)
	)


func _stand_at(s: GameSession, t: ForestCells.TreeInfo, dir_deg: float) -> void:
	# Spieler auf der Gegenseite der Fallrichtung (kein Fall auf den Spieler).
	var at: Vector2 = Vector2(t.wx, t.wz) - Vector2.from_angle(deg_to_rad(dir_deg)) * 1.5
	assert_true(s.apply(GameCommand.teleport(at.x, at.y, 0.0)).ok)


func _tree(s: GameSession, wx: float, wz: float) -> ForestCells.TreeInfo:
	var fs: ForestState = s.forest()
	return fs.cells().nearest_tree(wx, wz, 30.0, fs.standing_check(s.state))


func _license(s: GameSession, n: int) -> void:
	var p: PlayerState = s.state.host()
	for i: int in n:
		p.gear.append(IDS[i])


func test_tiers_and_prices_in_the_data() -> void:
	var sum: float = 0.0
	var prev_cost: float = 0.0
	var want: Array[float] = [0.10, 0.25, 0.40]
	for i: int in 3:
		var it: DefsProgress.ShopItemDef = defs.progress.shop_item(IDS[i])
		assert_not_null(it, IDS[i])
		assert_eq(it.scope, DefsProgress.SCOPE_PLAYER)
		assert_gt(it.cost, prev_cost, "Preise steigen")
		prev_cost = it.cost
		assert_eq(it.req, "axe" if i == 0 else IDS[i - 1], "Reihe ab der Axt")
		sum += it.effects[0].value
		assert_almost_eq(sum, want[i], 1e-9, "Stufe %d" % (i + 1))
	assert_true(g.enabled)


func test_not_purchasable_before_the_axe() -> void:
	var s: GameSession = _session(TOOTHPICK)
	var p: PlayerState = s.state.host()
	assert_eq(ShopCatalog.buy(defs, s.state, p, "domino_1"), ShopCatalog.LOCKED, "Zahnstocher")
	ToolKit.set_ladder(s.state.company, AXE - 1)
	assert_eq(ShopCatalog.buy(defs, s.state, p, "domino_1"), ShopCatalog.LOCKED, "rostige Axt")
	ToolKit.set_ladder(s.state.company, AXE)
	assert_eq(ShopCatalog.buy(defs, s.state, p, "domino_2"), ShopCatalog.LOCKED, "Stufe 2 zuerst 1")
	var want: Array[float] = [0.10, 0.25, 0.40]
	for i: int in 3:
		assert_eq(ShopCatalog.buy(defs, s.state, p, IDS[i]), "", "Kauf " + IDS[i])
		assert_almost_eq(DominoFall.chance(defs, s.state, p), want[i], 1e-9)
	assert_eq(ShopCatalog.buy(defs, s.state, p, "domino_3"), ShopCatalog.OWNED)


func test_no_licence_fells_exactly_one_tree() -> void:
	for k: int in 6:
		var s: GameSession = _session()
		var t: ForestCells.TreeInfo = _tree(s, 60.0 + 9.0 * k, 20.0)
		_stand_at(s, t, 0.0)
		var r: CommandResult = s.apply(_fell(t, 0.0))
		assert_true(r.ok)
		assert_eq((r.data["cells"] as Array).size(), 1, "ein Baum")
		assert_eq(int(r.number("domino")), 0)
		assert_eq(s.state.hand.tree_count(), 1)


func test_only_clean_falls_count() -> void:
	var plan: HandFellRules.Plan = HandFellRules.Plan.new()
	assert_true(DominoFall.counts(plan, false))
	assert_false(DominoFall.counts(plan, true), "Schnellfällen")
	plan.tag = HandFellRules.TAG_HANG
	assert_true(
		DominoFall.counts(plan, false), "hängend zählt: der Nachbar im Fallweg wird mitgerissen"
	)
	plan.tag = HandFellRules.TAG_FREE
	plan.outcome = HandFellRules.OUT_ROUGH
	assert_false(DominoFall.counts(plan, false), "unsauber")
	var s: GameSession = _session()
	_license(s, 3)
	for k: int in 6:
		var t: ForestCells.TreeInfo = _tree(s, 60.0 + 11.0 * k, 20.0)
		_stand_at(s, t, 0.0)
		var r: CommandResult = s.apply(_fell(t, 0.0, "rough"))
		assert_true(r.ok)
		assert_eq(int(r.number("domino")), 0, "Pfusch reißt nichts mit")


## Kegel: nur Bäume vor dem Fall, innerhalb von Reichweite und Öffnungswinkel; nie dahinter.
func test_cone_follows_the_fall_direction() -> void:
	var half: float = deg_to_rad(g.cone_deg) * 0.5
	var total: int = 0
	for k: int in 8:
		var s: GameSession = _session()
		var fs: ForestState = s.forest()
		var t: ForestCells.TreeInfo = _tree(s, 60.0 + 13.0 * k, 25.0)
		var dir: float = deg_to_rad(45.0 * k)
		var ranks: Callable = fs.rank_check(s.state)
		var weights: Callable = fs.weight_check(s.state)
		var standing: Callable = fs.standing_check(s.state)
		var r0: float = ranks.call(t)
		var w0: float = weights.call(t)
		s.state.hand.add_tree(t.key(), r0, w0)
		var out: DominoFall.Result = DominoFall.run(
			g,
			s.state.hand,
			fs.cells(),
			t,
			r0,
			w0,
			dir,
			1.0,
			fs.seed_value,
			1,
			standing,
			ranks,
			weights
		)
		assert_lte(out.count(), g.max_trees)
		var heading: Vector2 = Vector2.from_angle(dir)
		for i: int in out.count():
			var ft: ForestCells.TreeInfo = out.felled[i]
			var rel: Vector2 = Vector2(ft.wx - t.wx, ft.wz - t.wz)
			assert_gt(rel.dot(heading), 0.0, "nie hinter dem Fall")
			assert_true(s.state.hand.has_tree(ft.key()), "eingetragen")
			# Im Kegel eines Glieds (Ziel oder ein früheres Glied), innerhalb der Reichweite.
			var ok: bool = false
			var cands: Array = [t]
			cands.append_array(out.felled.slice(0, i))
			for c: ForestCells.TreeInfo in cands:
				var v: Vector2 = Vector2(ft.wx - c.wx, ft.wz - c.wz)
				if v.length() <= g.reach_m + 0.01 and v.length() > 0.0:
					if absf(v.angle_to(heading)) <= half + 1e-6:
						ok = true
			assert_true(ok, "im Kegel eines Glieds")
		total += out.count()
	assert_gt(total, 0, "bei 100 % fällt etwas mit")


func test_deterministic_for_seed_and_state() -> void:
	var a: Array[int] = _chain_keys(77, 1)
	var b: Array[int] = _chain_keys(77, 1)
	assert_eq(a, b, "gleicher Seed, gleiche Kette")
	for i: int in 200:
		var u: float = DominoFall.roll(5, i * 7919, 3, 1)
		assert_true(u >= 0.0 and u < 1.0)
		assert_eq(u, DominoFall.roll(5, i * 7919, 3, 1))
	var differs: bool = false
	for seed_value: int in range(1, 12):
		if _chain_keys(seed_value, 1) != a:
			differs = true
	assert_true(differs, "andere Seeds geben andere Ketten")


func _chain_keys(seed_value: int, strikes: int) -> Array[int]:
	var s: GameSession = _session()
	var fs: ForestState = s.forest()
	var t: ForestCells.TreeInfo = _tree(s, 80.0, 30.0)
	var ranks: Callable = fs.rank_check(s.state)
	var weights: Callable = fs.weight_check(s.state)
	var r0: float = ranks.call(t)
	var w0: float = weights.call(t)
	s.state.hand.add_tree(t.key(), r0, w0)
	var out: DominoFall.Result = DominoFall.run(
		g,
		s.state.hand,
		fs.cells(),
		t,
		r0,
		1.0,
		0.7,
		0.6,
		seed_value,
		strikes,
		fs.standing_check(s.state),
		ranks,
		weights
	)
	var keys: Array[int] = []
	for ft: ForestCells.TreeInfo in out.felled:
		keys.append(ft.key())
	return keys


## Befehl `fell` mit voller Lizenz: Mitgefallene werden gebucht (Fällstand und Einträge gleich).
func test_command_books_the_extra_trees() -> void:
	var seen: int = 0
	for k: int in 30:
		var s: GameSession = _session()
		_license(s, 3)
		var t: ForestCells.TreeInfo = _tree(s, 50.0 + 7.0 * k, 20.0 + 5.0 * k)
		_stand_at(s, t, 0.0)
		var before: float = s.state.felled
		var r: CommandResult = s.apply(_fell(t, 0.0))
		assert_true(r.ok)
		var n: int = int(r.number("domino"))
		assert_eq((r.data["cells"] as Array).size(), 1 + n)
		assert_eq(s.state.hand.tree_count(), 1 + n)
		assert_gte(s.state.felled, before, "Fällstand wächst")
		seen += n
	assert_gt(seen, 0, "mit 40 % fällt in 30 Versuchen etwas mit")


func test_licence_survives_a_savegame() -> void:
	var s: GameSession = _session()
	_license(s, 2)
	var back: GameState = GameState.from_dict(s.state.to_dict())
	assert_not_null(back)
	var p: PlayerState = back.host()
	assert_true(p.gear.has("domino_1") and p.gear.has("domino_2"))
	assert_almost_eq(DominoFall.chance(defs, back, p), 0.25, 1e-9)
