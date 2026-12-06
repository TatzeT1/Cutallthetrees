extends GutTest
## Hand-Fällen als Minigame (Entscheidung 2026-12-06): Daten je Werkzeug, Kerb- und Schnittlogik
## ([HandFellGame]), Bruchleiste, Dauer je Werkzeug, Richtungsbonus und -gefahr, Befehl `fell`
## ([HandFellCommand]), Schnellfällen, Determinismus.

const OpenDefs := preload("res://test/helpers/open_defs.gd")
const RUSTY_AXE: int = 7
const CHAINSAW: int = 10

var defs: Defs
var g: DefsHandFell.HandFellDef


func before_all() -> void:
	defs = OpenDefs.load_open()
	g = defs.felling.hand


func _session(level: int = RUSTY_AXE) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	ToolKit.set_ladder(st.company, level)
	return GameSession.new(defs, st, 77)


func _tree_near(s: GameSession, wx: float, wz: float) -> ForestCells.TreeInfo:
	var fs: ForestState = s.forest()
	return fs.cells().nearest_tree(wx, wz, 30.0, fs.standing_check(s.state))


## Stellt den Spieler [param dist] m vom Baum entfernt in Richtung [param angle] (rad) auf.
func _stand(s: GameSession, t: ForestCells.TreeInfo, angle: float, dist: float = 1.5) -> void:
	var at: Vector2 = Vector2(t.wx, t.wz) + Vector2.from_angle(angle) * dist
	assert_true(s.apply(GameCommand.teleport(at.x, at.y, 0.0)).ok)


func _fell(t: ForestCells.TreeInfo, dir_deg: float, q: float, extra: Dictionary = {}) -> Dictionary:
	var args: Dictionary = {
		"gx": t.gx,
		"gz": t.gz,
		"dir": dir_deg,
		"outcome": "clean" if q >= g.clean_quality else "rough",
		"quality": q,
		"secs": 999.0,
	}
	args.merge(extra, true)
	return GameCommand.fell(args)


## Spielt ein Spiel mit [param td] perfekt durch (Bot) und gibt es zurück; Zeit in [member elapsed].
func _play(td: DefsHandFell.ToolDef, seed_value: int = 1) -> HandFellGame:
	var game: HandFellGame = HandFellGame.create(g, td, seed_value)
	var dt: float = 0.005
	game.advance(g.dir_s)
	game.confirm()
	var guard: int = 0
	while game.phase != HandFellGame.Phase.DONE and guard < 40000:
		guard += 1
		match game.phase:
			HandFellGame.Phase.NOTCH:
				if td.is_hold():
					game.set_guide(game.target_c)
					game.hold_notch(true)
				elif absf(game.marker - game.target_c) <= td.window * 0.3:
					game.hit_notch()
			HandFellGame.Phase.CUT:
				if game.sawing and game.hinge() <= g.hinge_center + td.hinge_tol * 0.2:
					game.saw(false)
				elif not game.sawing:
					game.saw(true)
		game.advance(dt)
	return game


# --- Daten ----------------------------------------------------------------------------------


func test_every_tool_has_data_and_durations_fall() -> void:
	assert_true(HandFellRules.enabled(defs))
	var prev: float = INF
	for tdef: Defs.ToolDef in defs.tools:
		var td: DefsHandFell.ToolDef = g.tool(tdef.id)
		assert_not_null(td, "Eintrag für %s" % tdef.id)
		assert_lte(td.duration_s, prev, "%s nicht langsamer als das schwächere" % tdef.id)
		prev = td.duration_s
		# Erwartete Dauer des Spiels liegt nahe an der Soll-Dauer.
		var e: float = HandFellRules.expected_s(g, td)
		assert_almost_eq(e, td.duration_s, td.duration_s * 0.2, "erwartete Dauer %s" % tdef.id)
	assert_eq(g.tool("toothpick").duration_s, 25.0, "Zahnstocher 20 bis 30 s")
	assert_eq(g.tool("axe").duration_s, 8.0)
	assert_eq(g.tool("chainsaw").duration_s, 3.0)
	assert_true(g.tool("chainsaw").is_hold(), "Kettensäge: Maus halten")
	assert_false(g.tool("axe").is_hold())
	assert_lt(g.tool("toothpick").window, g.tool("axe").window, "Zahnstocher: schmaleres Fenster")
	assert_gt(
		g.tool("toothpick").notch_hits, g.tool("axe").notch_hits, "viele Treffer, viele Späne"
	)


func test_perfect_play_takes_between_min_share_and_average() -> void:
	for tdef: Defs.ToolDef in defs.tools:
		var td: DefsHandFell.ToolDef = g.tool(tdef.id)
		var game: HandFellGame = _play(td)
		assert_eq(game.phase, HandFellGame.Phase.DONE, "%s fertig" % tdef.id)
		assert_eq(game.outcome, HandFellRules.OUT_CLEAN, "%s sauber" % tdef.id)
		var secs: float = game.elapsed
		assert_lte(
			secs, td.duration_s, "%s: perfekt nicht langsamer als der Durchschnitt" % tdef.id
		)
		assert_gte(secs, td.duration_s * HandFellRules.MIN_SHARE, "%s: Mindestdauer" % tdef.id)


# --- Spiel ----------------------------------------------------------------------------------


func test_notch_taps_grade_and_stumble() -> void:
	var td: DefsHandFell.ToolDef = g.tool("axe")
	var game: HandFellGame = HandFellGame.create(g, td, 5)
	assert_eq(game.hit_notch(), -1, "vor der Richtung zählt nichts")
	game.confirm()
	game.marker = game.target_c
	assert_eq(game.hit_notch(), HandFellGame.GRADE_PERFECT)
	assert_gt(game.depth, g.notch_depth / float(td.notch_hits), "perfekt = mehr Späne")
	game.marker = clampf(game.target_c + td.window * 0.8, 0.0, 1.0)
	var d0: float = game.depth
	var grade: int = game.hit_notch()
	assert_true(grade == HandFellGame.GRADE_HIT or grade == HandFellGame.GRADE_MISS)
	game.marker = clampf(game.target_c + td.window * 2.0 + 0.2, 0.0, 1.0)
	game.stumble = 0.0
	d0 = game.depth
	assert_eq(game.hit_notch(), HandFellGame.GRADE_MISS, "daneben")
	assert_eq(game.depth, d0, "kein Span")
	assert_eq(game.hit_notch(), -1, "Stolpern sperrt kurz")
	game.advance(HandFellGame.STUMBLE_S + 0.01)
	assert_ne(game.hit_notch(), -1, "danach wieder frei")


func test_notch_depth_then_cut_phase() -> void:
	var td: DefsHandFell.ToolDef = g.tool("splitting_axe")
	var game: HandFellGame = HandFellGame.create(g, td, 3)
	game.confirm()
	for _i: int in 40:
		game.stumble = 0.0
		game.marker = game.target_c
		game.hit_notch()
		if game.phase == HandFellGame.Phase.CUT:
			break
	assert_eq(game.phase, HandFellGame.Phase.CUT, "Kerbe fertig")
	assert_almost_eq(game.depth, g.notch_depth, 1e-9)
	assert_almost_eq(game.hinge(), 1.0 - g.notch_depth, 1e-9, "Bruchleiste = Rest")


func test_cut_release_too_early_leaves_tree_standing() -> void:
	var td: DefsHandFell.ToolDef = g.tool("axe")
	var game: HandFellGame = HandFellGame.create(g, td, 3)
	game.confirm()
	game.depth = g.notch_depth
	game.phase = HandFellGame.Phase.CUT
	game.saw(true)
	game.advance(0.3)
	game.saw(false)
	assert_eq(game.phase, HandFellGame.Phase.CUT, "zu viel Rest: Baum steht, nachsetzen")
	assert_eq(game.stuck, 1)
	assert_true(game.take_events().has(HandFellGame.EV_STUCK))
	game.saw(true)
	game.advance(td.cut_s * 2.0)
	assert_eq(game.phase, HandFellGame.Phase.DONE, "zu weit gesägt")
	assert_eq(game.outcome, HandFellRules.OUT_SNAP, "Bruchleiste gerissen")


func test_cut_release_in_green_is_clean_and_deterministic() -> void:
	var td: DefsHandFell.ToolDef = g.tool("axe")
	var a: HandFellGame = _play(td, 9)
	var b: HandFellGame = _play(td, 9)
	assert_eq(a.command_args(), b.command_args(), "gleiche Saat, gleiche Eingaben")
	assert_eq(a.outcome, HandFellRules.OUT_CLEAN)
	assert_gt(a.quality, g.clean_quality)
	assert_almost_eq(a.fall_dir(), a.dir, 1e-9, "sauber: keine Streuung")
	var c: HandFellGame = _play(td, 10)
	assert_ne(a.target_c, c.target_c, "andere Saat, anderer Lauf")


func test_hinge_window_gets_narrower_for_small_tools() -> void:
	# Fenster der Bruchleiste in Sekunden: Zahnstocher großzügig, Kettensäge knapp, nie unter 0,25 s.
	for tdef: Defs.ToolDef in defs.tools:
		var td: DefsHandFell.ToolDef = g.tool(tdef.id)
		var speed: float = (1.0 - g.notch_depth - g.hinge_center) / td.cut_s
		assert_gte(2.0 * td.hinge_tol / speed, 0.25, "Fenster %s" % tdef.id)


func test_chainsaw_follows_the_line() -> void:
	var td: DefsHandFell.ToolDef = g.tool("chainsaw")
	var game: HandFellGame = HandFellGame.create(g, td, 2)
	game.confirm()
	game.hold_notch(true)
	game.set_guide(0.0 if game.target_c > 0.5 else 1.0)
	for _i: int in 100:
		game.advance(0.01)
	var off: float = game.depth
	var on: HandFellGame = HandFellGame.create(g, td, 2)
	on.confirm()
	on.hold_notch(true)
	for _i: int in 100:
		on.set_guide(on.target_c)
		on.advance(0.01)
	assert_gt(on.depth, off * 2.0, "auf der Linie geht es viel schneller")
	assert_gt(on.notch_quality(), 0.9)
	assert_lt(game.notch_quality(), 0.2)


# --- Richtung -------------------------------------------------------------------------------


func test_scatter_only_when_sloppy() -> void:
	var cell: Vector2i = Vector2i(12, -7)
	assert_eq(HandFellRules.scatter(g, "clean", 0.95, cell), 0.0)
	var rough: float = absf(HandFellRules.scatter(g, "rough", 0.3, cell))
	assert_gt(rough, 0.0, "Pfusch streut")
	assert_lte(rough, deg_to_rad(g.scatter_deg) + 1e-9)
	var snap: float = absf(HandFellRules.scatter(g, "snap", 0.3, cell))
	assert_gte(snap, deg_to_rad(g.snap_scatter_deg) * 0.5 - 1e-9, "Bruch streut stark")
	assert_eq(
		HandFellRules.scatter(g, "snap", 0.3, cell), HandFellRules.scatter(g, "snap", 0.3, cell)
	)


func test_direction_tags_near_pickup_and_hang() -> void:
	var s: GameSession = _session()
	var t: ForestCells.TreeInfo = _tree_near(s, 60.0, 20.0)
	var fs: ForestState = s.forest()
	var cells: ForestCells = fs.cells()
	var standing: Callable = fs.standing_check(s.state)
	var p: PlayerState = s.state.host()
	var player: Vector2 = Vector2(t.wx, t.wz) + Vector2(0.0, 2.0)
	# Auf den Spieler: Gefahr.
	var to_p: float = Vector2(0.0, 2.0).angle()
	assert_eq(
		HandFellRules.tag_of(defs, s.state, cells, standing, t, to_p, player),
		HandFellRules.TAG_NEAR
	)
	# Weg vom Spieler und zur Annahme (Landepad): Abholpunkt.
	var pd: float = HandFellRules.pickup_dir(defs, s.state, t)
	assert_false(is_nan(pd), "es gibt eine Haupt-Annahme")
	var far: Vector2 = Vector2(t.wx, t.wz) - Vector2.from_angle(pd) * 4.0
	var tag: String = HandFellRules.tag_of(defs, s.state, cells, standing, t, pd, far)
	assert_true(
		tag == HandFellRules.TAG_PICKUP or tag == HandFellRules.TAG_HANG,
		"zur Annahme (oder ein Baum steht im Weg)"
	)
	# Ein stehender Baum direkt im Fallweg: Stamm hängt.
	var neighbour: ForestCells.TreeInfo = null
	for o: ForestCells.TreeInfo in cells.trees_in_radius(t.wx, t.wz, 8.0, standing):
		var d: float = Vector2(o.wx - t.wx, o.wz - t.wz).length()
		if o.key() != t.key() and d > 2.5:
			neighbour = o
			break
	assert_not_null(neighbour, "Nachbar im Wald")
	var along: float = Vector2(neighbour.wx - t.wx, neighbour.wz - t.wz).angle()
	var hung: Array[Vector2i] = []
	var away: Vector2 = Vector2(t.wx, t.wz) - Vector2.from_angle(along) * 5.0
	assert_eq(
		HandFellRules.tag_of(defs, s.state, cells, standing, t, along, away, hung),
		HandFellRules.TAG_HANG,
		"Baum im Weg"
	)
	assert_eq(hung, [Vector2i(neighbour.gx, neighbour.gz)])
	assert_not_null(p)


# --- Befehl ---------------------------------------------------------------------------------


func test_fell_command_fells_the_target_and_is_checked() -> void:
	var s: GameSession = _session()
	var t: ForestCells.TreeInfo = _tree_near(s, 60.0, 20.0)
	var far: CommandResult = s.apply(_fell(t, 0.0, 0.9))
	assert_eq(far.reason, CommandResult.OUT_OF_RANGE, "zu weit weg")
	_stand(s, t, PI)
	var r: CommandResult = s.apply(_fell(t, 0.0, 0.9))
	assert_true(r.ok, "Fällen")
	var cells: Array = r.data["cells"]
	assert_eq(cells.front() as Array, [t.gx, t.gz], "der Zielbaum fällt zuerst (Ketten möglich)")
	var fell: Dictionary = r.data["fell"]
	var tag: String = fell["tag"]
	assert_true(["free", "pickup", "hang"].has(tag))
	var hits: int = fell["hits"]
	assert_gt(hits, 1, "mehrere Hiebe auf einmal")
	assert_eq(s.apply(_fell(t, 0.0, 0.9)).reason, CommandResult.NO_TREE, "steht nicht mehr")
	var bad: CommandResult = s.apply(_fell(t, 0.0, 0.9, {"quick": true}))
	assert_false(bad.ok)


func test_fell_always_fells_even_with_a_weak_tool() -> void:
	var s: GameSession = _session(0)
	var t: ForestCells.TreeInfo = _tree_near(s, 60.0, 20.0)
	_stand(s, t, PI)
	var r: CommandResult = s.apply(_fell(t, 0.0, 0.0, {"outcome": "snap"}))
	assert_true(r.ok)
	var cells: Array = r.data["cells"]
	assert_eq(cells.front() as Array, [t.gx, t.gz], "Zahnstocher fällt den Baum")
	var fell: Dictionary = r.data["fell"]
	var hits: int = fell["hits"]
	assert_gte(hits, 40, "Gewicht des Baums in Hieben")


func _tag_mult(tag: String) -> float:
	match tag:
		HandFellRules.TAG_PICKUP:
			return g.pickup_mult
		HandFellRules.TAG_HANG:
			return g.hang_mult
	return 1.0


func test_quality_and_pickup_raise_the_yield_and_hang_lowers_it() -> void:
	var s: GameSession = _session()
	var t: ForestCells.TreeInfo = _tree_near(s, 60.0, 20.0)
	var fs: ForestState = s.forest()
	var standing: Callable = fs.standing_check(s.state)
	var player: Vector2 = Vector2(t.wx, t.wz) + Vector2(-3.0, 0.0)
	var p: PlayerState = s.state.host()
	p.x = player.x
	p.z = player.y
	var good: HandFellRules.Plan = HandFellRules.plan(
		defs, s.state, fs.cells(), standing, t, Vector2(p.x, p.z), 0.0, "clean", 1.0, 99.0, false
	)
	var poor: HandFellRules.Plan = HandFellRules.plan(
		defs, s.state, fs.cells(), standing, t, Vector2(p.x, p.z), 0.0, "clean", 0.2, 99.0, false
	)
	assert_gt(good.mult, poor.mult, "bessere Güte, mehr Ertrag")
	var snap: HandFellRules.Plan = HandFellRules.plan(
		defs, s.state, fs.cells(), standing, t, Vector2(p.x, p.z), 0.0, "snap", 1.0, 99.0, false
	)
	assert_lt(snap.mult / _tag_mult(snap.tag), good.mult / _tag_mult(good.tag), "Bruch kostet")
	var fast: HandFellRules.Plan = HandFellRules.plan(
		defs, s.state, fs.cells(), standing, t, Vector2(p.x, p.z), 0.0, "clean", 1.0, 0.2, false
	)
	assert_lt(fast.mult, good.mult * 0.5, "zu kurz gemeldet zählt anteilig")
	assert_lte(good.mult, g.yield_max * g.pickup_mult + 1e-9)


func test_fall_towards_the_player_costs_stamina() -> void:
	var s: GameSession = _session()
	var t: ForestCells.TreeInfo = _tree_near(s, 60.0, 20.0)
	_stand(s, t, 0.0)
	var p: PlayerState = s.state.host()
	var before: int = Character.sp_milli(defs, p, Character.mods(defs, s.state, p))
	var r: CommandResult = s.apply(_fell(t, 0.0, 1.0))
	assert_true(r.ok)
	var fell: Dictionary = r.data["fell"]
	var tag: String = fell["tag"]
	assert_eq(tag, "near", "Fall in Richtung Spieler")
	var after: int = Character.sp_milli(defs, p, Character.mods(defs, s.state, p))
	assert_lt(after, before - roundi(g.near_sp * Character.MILLI * 0.5), "Ausdauer-Abzug, kein Tod")
	assert_gt(p.sp, -1)


func test_quick_fell_needs_the_licence_and_is_slower_than_good_play() -> void:
	var s: GameSession = _session()
	var t: ForestCells.TreeInfo = _tree_near(s, 60.0, 20.0)
	_stand(s, t, PI)
	var td: DefsHandFell.ToolDef = HandFellRules.tool_of(defs, s.state)
	var secs: float = HandFellRules.quick_s(g, td)
	assert_almost_eq(secs, td.duration_s / g.quick_mult, 1e-9)
	assert_false(s.apply(_fell(t, 0.0, 0.0, {"quick": true, "secs": secs})).ok, "ohne Lizenz nein")
	s.state.progress.owned.append("quick_saw")
	assert_true(HandFellRules.quick_unlocked(defs, s.state, s.state.host()))
	var fs: ForestState = s.forest()
	var p: PlayerState = s.state.host()
	var quick: HandFellRules.Plan = HandFellRules.plan(
		defs,
		s.state,
		fs.cells(),
		fs.standing_check(s.state),
		t,
		Vector2(p.x, p.z),
		0.0,
		"clean",
		0.0,
		secs,
		true
	)
	var perfect: HandFellRules.Plan = HandFellRules.plan(
		defs,
		s.state,
		fs.cells(),
		fs.standing_check(s.state),
		t,
		Vector2(p.x, p.z),
		0.0,
		"clean",
		1.0,
		99.0,
		false
	)
	var rate_quick: float = quick.mult / secs
	var rate_perfect: float = perfect.mult / td.duration_s
	assert_lt(rate_quick, rate_perfect, "Schnellfällen langsamer als perfektes Spiel")
	assert_almost_eq(rate_quick / (1.05 / td.duration_s), g.quick_mult, 0.15, "etwa 70 % der Rate")
	assert_true(s.apply(_fell(t, 0.0, 0.0, {"quick": true, "secs": secs})).ok, "mit Lizenz")


## Ein Minigame fällt genau den Zielbaum: kein Rest und keine Kette an Nachbarn, auch nicht
## mit großer Rest-Kerbe aus früheren Schlägen oder hohem Ertrag.
func test_fell_fells_exactly_one_tree_without_chain_leftovers() -> void:
	for level: int in [0, RUSTY_AXE, CHAINSAW]:
		var s: GameSession = _session(level)
		var t: ForestCells.TreeInfo = _tree_near(s, 60.0, 20.0)
		_stand(s, t, PI)
		var fs: ForestState = s.forest()
		var near: int = (
			fs.cells().trees_in_radius(t.wx, t.wz, 10.0, fs.standing_check(s.state)).size()
		)
		assert_gt(near, 3, "Nachbarn stehen, sonst sagt der Test nichts")
		var p: PlayerState = s.state.player(s.state.host_player)
		p.notch_key = t.key()
		p.notch = 6.0
		var r: CommandResult = s.apply(_fell(t, 0.0, 1.0))
		assert_true(r.ok, "Fällen")
		assert_eq((r.data["cells"] as Array).size(), 1, "genau ein Baum (Stufe %d)" % level)
		assert_eq((r.data["swath"] as Array).size(), 0, "keine Schneise")
		assert_eq(p.notch, 0.0, "keine Restarbeit")
		assert_eq(p.notch_key, -1)
		var after: int = (
			fs.cells().trees_in_radius(t.wx, t.wz, 10.0, fs.standing_check(s.state)).size()
		)
		assert_eq(after, near - 1, "Nachbarn unberührt")
