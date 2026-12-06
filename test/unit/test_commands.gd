extends GutTest
## Befehls-Schicht (M5.6 Koop-Fundament, `docs/MULTIPLAYER.md` R2/R3/R5/R8/R9/R10):
## je Befehlstyp „JSON hin und zurück, anwenden, Ergebnis“, Prüfung kaputter Befehle,
## Wiederholungstest (gleiche Befehlsfolge zweimal = gleicher Zustands-Hash), Laden mitten im
## Lauf, zwei Spieler im selben Zustand, Ereignisse mit Takt und Nummer, Spiegel-Partie.

## Leiter-Stufen (M5.6b): Die Schlag-Tests laufen mit der rostigen Axt (0,5 Bäume je Schlag),
## mit dem Zahnstocher bräuchte ein Baum Hunderte Schläge.
const OpenDefs := preload("res://test/helpers/open_defs.gd")
const RUSTY_AXE: int = 7
const CHAINSAW: int = 10

var defs: Defs


func before_all() -> void:
	defs = OpenDefs.load_open()


func _session(p_seed: int = 77) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	st.tool_level = RUSTY_AXE
	return GameSession.new(defs, st, p_seed)


## JSON hin und zurück (wie über das Netz oder im Mitschnitt).
func _wire(cmd: Dictionary) -> Dictionary:
	var back: Variant = JSON.parse_string(JSON.stringify(cmd))
	assert_eq(typeof(back), TYPE_DICTIONARY)
	return back


## Ein stehender Baum nahe (wx, wz) laut Core.
func _tree_near(s: GameSession, wx: float, wz: float) -> ForestCells.TreeInfo:
	var fs: ForestState = s.forest()
	return fs.cells().nearest_tree(wx, wz, 30.0, fs.standing_check(s.state))


## Stellt Spieler [param pid] 1,5 m neben den Baum [param t].
func _stand_at(s: GameSession, t: ForestCells.TreeInfo, pid: String = "") -> void:
	var cmd: Dictionary = GameCommand.teleport(t.wx + 1.5, t.wz, 0.0)
	cmd["player"] = pid
	assert_true(s.apply(cmd).ok)


func _as(cmd: Dictionary, pid: String) -> Dictionary:
	cmd["player"] = pid
	return cmd


func _types(events: Array[Dictionary]) -> PackedStringArray:
	var out: PackedStringArray = []
	for e: Dictionary in events:
		out.append(GameEvent.type_of(e))
	return out


# --- je Befehlstyp ------------------------------------------------------------------------


func test_every_command_type_roundtrips_and_applies() -> void:
	var a: GameSession = _session()
	var b: GameSession = _session()
	var t: ForestCells.TreeInfo = _tree_near(a, 40.0, 0.0)
	assert_not_null(t, "Baum vor der Lichtung")
	var node: String = a.tree.recommended(NumberFormat.new())
	var list: Array[Dictionary] = [
		GameCommand.teleport(t.wx + 1.5, t.wz, 0.3),
		GameCommand.body(t.wx + 1.4, t.wz, 0.2),
		GameCommand.strike(t.gx, t.gz, "axe"),
		# Hand-Fällen (Minigame): der Baum steht nach dem Schlag meist noch, sonst Ablehnung beidseitig.
		GameCommand.fell(
			{"gx": t.gx, "gz": t.gz, "dir": 10.0, "outcome": "clean", "quality": 0.9, "secs": 9.0}
		),
		# Handholz (M5.7 Teil 2): nach einem Schlag liegt noch kein Stamm; Ablehnung beidseitig.
		GameCommand.pile_take(),
		GameCommand.pile_put(),
		GameCommand.hand_drop("trader"),
		GameCommand.click(),
		GameCommand.buy_node(node, 1),
		GameCommand.producer_dismiss("p1", 1),
		GameCommand.debug("give_vehicle", 0.0, "pickup"),
		GameCommand.place("pickup", t.wx + 4.0, t.wz, 1.0),
		GameCommand.board("pickup"),
		GameCommand.body(t.wx, t.wz, 0.5, PackedFloat64Array([t.wx + 3.0, t.wz + 1.0, 0.7])),
		GameCommand.leave(t.wx + 6.0, t.wz + 2.0, 0.9),
		_as(GameCommand.join("Kollege"), "p-kollege"),
		GameCommand.debug("money", 2.0),
		GameCommand.overclock(1),
		GameCommand.bribe(),
		GameCommand.pay_resistance(),
		# Fabrik F3 (M5.9 Paket D): Teil-ID gibt es nicht; Ablehnung beidseitig gleich.
		GameCommand.f3_place("intake", 0, 0),
		GameCommand.f3_belt(0, 2, 0, 4),
		GameCommand.f3_config(1, "", 100),
		GameCommand.f3_remove(1),
		GameCommand.factory_insert(1),
		GameCommand.factory_take(1, "planks", 1),
		GameCommand.station_route(1, "trader", 1),
		# Bau-Modus (Paket F): Reihe gebaut, Blaupause ohne Knoten gesperrt, Undo der Reihe.
		GameCommand.f3_row("storage_s", 60, -20, 0, 0, 3, 0),
		GameCommand.blueprint_save(60, -20, 70, -10, 0, 0, "Test"),
		GameCommand.blueprint_paste(0, 60, -40, 0, 0),
		GameCommand.factory_undo(),
		# Schnellleiste (W6): Platz belegen.
		GameCommand.hotbar_set(2, "item:beer"),
		# Planieren und Räumen (M5.11 Teil 3): ohne Knoten „Betonwerk“ gesperrt, beidseitig gleich.
		GameCommand.terrain_level(60, -20, 63, -17, 100),
		GameCommand.terrain_clear(60, -20, 63, -17),
		# Fortschritt (M5.8): Händler, Verbrauchsgut, Gym (ohne Abo abgelehnt, beidseitig gleich).
		GameCommand.shop_buy("strap"),
		GameCommand.shop_buy("beer", 2),
		GameCommand.consume("beer"),
		GameCommand.shop_sell(),
		GameCommand.gym("bench", true),
		GameCommand.gym_result("bench", PackedInt32Array([2, 1, 0, 2])),
		# Mobiler Verkaufsstand (M5.10 B3): ohne Skill abgelehnt.
		GameCommand.place_stand(2.0, 3.0),
		GameCommand.continue_endless(),
		GameCommand.endless_upgrade(),
		# Große Karte (M6 Teil 4): Markierung setzen und löschen (Konzernzustand).
		GameCommand.map_mark("cut", 120.5, -40.25),
		GameCommand.map_unmark(1),
		# Personal (M6 Teil 3): ohne Personal abgelehnt, beidseitig gleich.
		GameCommand.staff_hire("dispatcher", 1),
		GameCommand.staff_assign("p1", 1, "clear", {"cx0": 0, "cz0": 0, "cx1": 4, "cz1": 4}),
		GameCommand.staff_unassign(1),
		# HR-Tafel: ohne Abholer abgelehnt, beidseitig gleich.
		GameCommand.hr_assign("carrier", "store", 1),
		GameCommand.incident_clear(1),
		# Ortswechsel (B2): von der Basis in die Welt, beidseitig gleich.
		GameCommand.travel("amazon"),
		# Basis-Ausbau (B4): Raum freischalten und Stufe kaufen, beidseitig gleich.
		GameCommand.room_unlock("hall_b"),
		GameCommand.base_stage_up(),
		GameCommand.base_bulb(),
		GameCommand.balcony_break(),
		GameCommand.tube_upgrade(),
		# Hand-Stationen (B5): beidseitig gleich (auch die Ablehnung außerhalb der Basis).
		GameCommand.travel("base"),
		GameCommand.station_place("saw_bench", 5, 3),
		GameCommand.hand_work("saw_bench", 1),
		GameCommand.station_upgrade("saw_bench"),
		# Kasino: außerhalb des Raums abgelehnt, beidseitig gleich.
		GameCommand.casino_bet_roulette([{"kind": "red", "arg": 0, "stake": 1000.0}]),
		GameCommand.casino_bj_deal(1000.0),
		GameCommand.casino_bj(GameCommand.CASINO_BJ_HIT),
		GameCommand.casino_bj(GameCommand.CASINO_BJ_STAND),
		GameCommand.casino_bj(GameCommand.CASINO_BJ_DOUBLE),
		# Annahmestellen (B11): außerhalb der Welt abgelehnt, beidseitig gleich.
		GameCommand.intake_place(20.0, 14.0),
		GameCommand.intake_hand_in(0),
		GameCommand.intake_sell(0),
		# Welt-Reset (B12): zu früh bzw. ohne Besetzung abgelehnt, beidseitig gleich.
		GameCommand.world_reset("amazon"),
		GameCommand.world_rehire("amazon"),
		# Werkzeug-Rad: nur gekaufte Werkzeuge; K1 gehört dem Konzern von Anfang an.
		GameCommand.tool_equip("toothpick"),
		GameCommand.tool_equip("chainsaw"),
	]
	var seen: Dictionary[String, bool] = {}
	for i: int in list.size():
		var cmd: Dictionary = list[i]
		cmd["seq"] = i + 1
		var wire: Dictionary = _wire(cmd)
		assert_eq(GameCommand.check(wire), "", "Form ok: %s" % cmd["type"])
		var ra: CommandResult = a.apply(cmd)
		var rb: CommandResult = b.apply(wire)
		assert_eq(ra.ok, rb.ok, "gleiches Ergebnis: %s" % cmd["type"])
		assert_eq(ra.reason, rb.reason)
		assert_eq(rb.seq, i + 1, "laufende Nummer zurück")
		assert_eq(a.state.digest(), b.state.digest(), "gleicher Zustand nach %s" % cmd["type"])
		seen[cmd["type"] as String] = true
	for type: String in GameCommand.TYPES:
		assert_true(seen.has(type), "Befehlstyp %s geprüft" % type)
	# Erwartete Wirkungen.
	assert_eq(a.state.host().strikes, 2, "Schlag + Fällen mit Ziel")
	assert_gt(a.state.clicks, 2, "Schlag + Fällen (mehrere Hiebe) + Klick")
	assert_true(a.state.fleet_owned.has("pickup"))
	var inst: VehicleInstance = Fleet.instance_of(a.state, a.state.host_player, "pickup")
	assert_almost_eq(inst.x, t.wx + 6.0, 1e-3, "abgestellt, wo ausgestiegen (1-mm-Raster)")
	assert_eq(inst.occupant, "")
	assert_eq(a.state.players.size(), 2, "Kollege beigetreten")
	assert_not_null(Fleet.instance_of(a.state, "p-host", "pickup"))
	assert_false(a.apply(GameCommand.overclock()).ok, "ohne Finale kein Übertakten")
	assert_false(a.apply(GameCommand.bribe()).ok, "kein Prüfer sichtbar")


func test_strike_is_checked_by_the_core() -> void:
	var s: GameSession = _session()
	var t: ForestCells.TreeInfo = _tree_near(s, 60.0, 20.0)
	var far: CommandResult = s.apply(GameCommand.strike(t.gx, t.gz))
	assert_false(far.ok)
	assert_eq(far.reason, CommandResult.OUT_OF_RANGE, "Reichweite der gemeldeten Position")
	_stand_at(s, t)
	var capital: float = s.state.capital
	# Baumklasse (M5.5b Teil 3): ein Schlag ist per Bruchteile des Ziels wert (Gewicht in Ä).
	var per: float = s.strike_share(t)
	var felled_at: int = -1
	for i: int in 64:
		var r: CommandResult = s.apply(GameCommand.strike(t.gx, t.gz))
		assert_true(r.ok, "Schlag %d" % (i + 1))
		if not (r.data["cells"] as Array).is_empty():
			felled_at = i + 1
			var cells: Array = r.data["cells"]
			assert_eq(cells, [[t.gx, t.gz]], "genau dieser Baum")
			assert_true(_types(r.events).has(GameEvent.FELLED), "Welt-Delta als Ereignis")
			break
	assert_eq(felled_at, ceili(1.0 / per - 1e-9), "Kerbe: der Schlag, der einen Baum vollmacht")
	# Handholz (M5.7 Teil 2, M5.8 B2): erst der Abholer bzw. der Händler zahlt für den Stamm.
	assert_eq(s.state.capital, capital, "kein Ertrag beim Fällen")
	assert_eq(s.state.progress.piles.hand_count(), 1, "Stamm im Hand-Polter am Stumpf")
	assert_gt(s.state.hand.total(), 0.0, "Gewicht des Baums als Hand-Fällung")
	var again: CommandResult = s.apply(GameCommand.strike(t.gx, t.gz))
	assert_eq(again.reason, CommandResult.NO_TREE, "gefällt steht nicht mehr")
	assert_false(s.apply(GameCommand.strike(99999, 99999)).ok, "weit weg")


func test_bad_commands_are_rejected_without_change() -> void:
	var s: GameSession = _session()
	var before: String = s.state.digest()
	var bad: Array = [
		{},
		{"type": "launch_missiles"},
		{"type": "strike", "args": {"gx": 1.5, "gz": 2}},
		{"type": "body", "args": {"x": INF, "z": 0, "yaw": 0}},
		{"type": "body", "args": {"x": 1e12, "z": 0, "yaw": 0}},
		{"type": "click", "seq": -3},
		{"type": "click", "args": {"nested": {"a": 1}}},
		{"type": "click", "player": 5},
		{"type": "debug", "args": {"action": "x".repeat(200)}},
	]
	for cmd: Variant in bad:
		var d: Dictionary = cmd
		var r: CommandResult = s.apply(d)
		assert_false(r.ok, JSON.stringify(d))
		assert_eq(r.reason, CommandResult.BAD_COMMAND)
	var who: Dictionary = GameCommand.click()
	who["player"] = "p-niemand"
	assert_eq(s.apply(who).reason, CommandResult.UNKNOWN_PLAYER)
	assert_eq(s.state.digest(), before, "nichts geändert")
	var noise: RandomNumberGenerator = RandomNumberGenerator.new()
	noise.seed = 11
	for _i: int in 200:
		var junk: Dictionary = {
			"type": GameCommand.TYPES[noise.randi_range(0, GameCommand.TYPES.size() - 1)],
			"args": {"gx": noise.randf_range(-1e9, 1e9), "x": noise.randf() * 1e8, "mode": -4},
		}
		s.apply(junk)
	assert_true(true, "Rauschen ohne Absturz")


# --- Wiederholung, Laden, Hash -------------------------------------------------------------


## Spielt eine feste, aufgezeichnete Befehlsfolge mit Takten dazwischen; gibt die Partie zurück.
func _replay(mitschnitt: Array) -> GameSession:
	var s: GameSession = _session(4242)
	s.state.bought["p1"] = 20
	s.state.bought["p2"] = 12
	for step: Variant in mitschnitt:
		var e: Array = step
		s.advance(e[0] as float)
		s.apply(JSON.parse_string(e[1] as String) as Dictionary)
	return s


func _recording() -> Array:
	var s: GameSession = _session(4242)
	var t: ForestCells.TreeInfo = _tree_near(s, 45.0, -10.0)
	var u: ForestCells.TreeInfo = _tree_near(s, -50.0, 30.0)
	var rec: Array = []
	var cmds: Array[Dictionary] = [GameCommand.teleport(t.wx + 1.5, t.wz, 0.2)]
	for _i: int in 8:
		cmds.append(GameCommand.strike(t.gx, t.gz, "axe"))
	cmds.append(GameCommand.teleport(u.wx - 1.5, u.wz, 2.0))
	for _i: int in 3:
		cmds.append(GameCommand.strike(u.gx, u.gz, "axe"))
	cmds.append(GameCommand.buy_node("p1", 10))
	cmds.append(GameCommand.debug("give_vehicle", 0.0, "pickup"))
	cmds.append(GameCommand.board("pickup"))
	cmds.append(GameCommand.body(0.0, 0.0, 1.0, PackedFloat64Array([12.0, 5.0, 1.0])))
	cmds.append(GameCommand.leave(12.0, 5.0, 1.0))
	for i: int in cmds.size():
		cmds[i]["seq"] = i + 1
		rec.append([0.7 + 0.1 * (i % 3), JSON.stringify(cmds[i])])
	return rec


func test_replay_twice_gives_the_same_digest() -> void:
	var rec: Array = _recording()
	var a: GameSession = _replay(rec)
	var b: GameSession = _replay(rec)
	assert_eq(a.state.digest(), b.state.digest(), "Wiederholung bitgleich")
	assert_eq(a.state.sim_tick, b.state.sim_tick)
	assert_gt(a.state.sim_tick, 0, "ganzzahliger Takt läuft")
	assert_gt(a.state.hand.tree_count(), 0, "von Hand gefällt")
	assert_ne(a.state.digest(), _session(4242).state.digest(), "Hash hängt am Zustand")


func test_digest_ignores_bodies_and_save_time() -> void:
	var s: GameSession = _session()
	var d0: String = s.state.digest()
	s.apply(GameCommand.body(123.0, -45.0, 1.0))
	s.state.last_saved_unix = 5.0e9
	assert_eq(s.state.digest(), d0, "Körper und Speicherzeit zählen nicht")
	s.state.capital += 1.0
	assert_ne(s.state.digest(), d0)


func test_load_midway_continues_identically() -> void:
	# R5: Ereignis-Zufall samt Zustand im Spielstand – laden und weiterspielen ergibt dieselben
	# Ereignisse wie durchspielen.
	var a: GameSession = _session(99)
	a.state.bought["p3"] = 40
	a.state.bought["p4"] = 5
	var b: GameSession = _session(99)
	b.state.bought["p3"] = 40
	b.state.bought["p4"] = 5
	for _i: int in 3000:
		a.advance(0.1)
		b.advance(0.1)
	var text: String = SaveCodec.serialize(b.state, 1.0e9)
	var loaded: GameState = SaveCodec.deserialize(text, defs, 1.0e9).state
	assert_eq(loaded.digest(), b.state.digest(), "Spielstand gibt den Zustand verlustfrei wieder")
	var c: GameSession = GameSession.new(defs, loaded)
	for _i: int in 6000:
		a.advance(0.1)
		c.advance(0.1)
	assert_gt(a.state.inspector_count + a.state.resistances_faced, 0, "es gab Zufallsereignisse")
	assert_eq(c.state.digest(), a.state.digest(), "gleicher Hash nach weiteren 10 min")
	assert_eq(c.state.rng.state, a.state.rng.state)


# --- Spieler, Ereignisse, Spiegel ----------------------------------------------------------


func test_two_players_in_the_same_state() -> void:
	var s: GameSession = _session()
	var join: Dictionary = GameCommand.join("Zweite")
	join["player"] = "p-zwei"
	assert_true(s.apply(join).ok)
	s.apply(GameCommand.debug("give_vehicles"))
	var t1: ForestCells.TreeInfo = _tree_near(s, 40.0, 0.0)
	var t2: ForestCells.TreeInfo = _tree_near(s, -40.0, 10.0)
	_stand_at(s, t1, "p-host")
	_stand_at(s, t2, "p-zwei")
	var c2: Dictionary = GameCommand.strike(t2.gx, t2.gz)
	c2["player"] = "p-zwei"
	var per: float = s.eco.click_trees(s.state)
	assert_true(s.apply(GameCommand.strike(t1.gx, t1.gz)).ok)
	assert_true(s.apply(c2.duplicate(true)).ok)
	assert_almost_eq(s.state.player("p-host").notch, per, 1e-9, "eigene Kerbe")
	assert_almost_eq(s.state.player("p-zwei").notch, per, 1e-9, "eigene Kerbe des Kollegen")
	var n: int = 1
	while not s.state.hand.has_tree(t2.key()) and n < 20:
		s.apply(c2.duplicate(true))
		n += 1
	assert_true(s.state.hand.has_tree(t2.key()), "Kollege fällt seinen Baum")
	assert_almost_eq(s.state.player("p-host").notch, per, 1e-9, "Kerbe 1 unberührt")
	assert_eq(s.state.player("p-zwei").strikes, n)
	# Jeder hat seine eigene Instanz jedes Modells und steigt ein.
	var b2: Dictionary = GameCommand.board("helicopter")
	b2["player"] = "p-zwei"
	assert_true(s.apply(GameCommand.board("helicopter")).ok)
	assert_true(s.apply(b2).ok, "kein Streit um den einen Hubschrauber")
	assert_ne(s.state.player("p-host").vehicle, s.state.player("p-zwei").vehicle)
	assert_eq(s.state.vehicles.size(), 2 * defs.vehicles.size())
	var back: GameState = GameState.from_dict(s.state.to_dict())
	assert_eq(back.players.size(), 2)
	assert_eq(back.digest(), s.state.digest(), "Rundlauf mit zwei Spielern")
	# Höchstens vier Spieler.
	for id: String in ["p-3", "p-4", "p-5"]:
		var j: Dictionary = GameCommand.join()
		j["player"] = id
		assert_eq(s.apply(j).ok, id != "p-5", id)


func test_premium_wood_bonus_counts_per_felled_tree() -> void:
	var s: GameSession = _session()
	s.state.tool_level = CHAINSAW
	# Seit M5.8 B2 zahlt kein Schlag sofort: der Edelholz-Aufschlag steckt im Wert der Stämme.
	var fs: ForestState = s.forest()
	var k: Concession = s.concession()
	var palm: int = defs.world.class_index("palm")
	var standing: Callable = fs.standing_check(s.state)
	var target: ForestCells.TreeInfo = null
	for t: ForestCells.TreeInfo in fs.cells().trees_in_radius(60.0, 0.0, 40.0, standing):
		if fs.class_of(s.state, t) == palm:
			target = t
			break
	assert_not_null(target, "Palme in der Nähe")
	_stand_at(s, target)
	var cls: Dictionary[int, int] = {}
	var wts: Dictionary[int, float] = {}
	var wcheck: Callable = fs.weight_check(s.state)
	for t: ForestCells.TreeInfo in fs.cells().trees_in_radius(
		target.wx, target.wz, HandFelled.CHAIN_RADIUS + 1.0, standing
	):
		cls[t.key()] = fs.class_of(s.state, t)
		wts[t.key()] = wcheck.call(t)
	var r: CommandResult = s.apply(GameCommand.strike(target.gx, target.gz))
	assert_true(r.ok)
	var cells: Array = r.data.get("cells", [])
	assert_gt(cells.size(), 1, "Kette mit Nachbarn")
	var premium: float = 0.0
	var mixed: bool = false
	for e: Variant in cells:
		var c: PackedFloat64Array = HandFelled.numbers(e, 2)
		var key: int = fs.cells().tree_at(int(c[0]), int(c[1])).key()
		premium += (k.price_factor(cls[key]) - 1.0) * wts[key]
		mixed = mixed or cls[key] != palm
	var unit: float = HandLogCommands.unit(s.eco, k, s.state, s.eco.modifiers(s.state))
	var worth: float = 0.0
	var expect: float = 0.0
	for e: Array in s.state.progress.piles.hand_piles:
		for code: int in e[4] as Array:
			worth += HandLogs.value(k, code, unit, 1.0)
	for e: Variant in cells:
		var c: PackedFloat64Array = HandFelled.numbers(e, 2)
		var key: int = fs.cells().tree_at(int(c[0]), int(c[1])).key()
		expect += wts[key] * k.price_factor(cls[key]) * unit
	assert_eq(r.number("earned"), 0.0, "Schlag zahlt nicht sofort")
	assert_gt(premium, 0.0, "Edelholz in der Kette")
	assert_almost_eq(worth, expect, maxf(1e-6, expect * 1e-9), "Aufschlag je Baum im Stamm")
	if mixed:
		assert_eq(str(r.data.get("class", "")), "", "gemischte Kette ohne Klassennamen")


func test_join_limit_counts_connected_players_only() -> void:
	var s: GameSession = _session()
	for id: String in ["p-a", "p-b", "p-c"]:
		var j: Dictionary = GameCommand.join()
		j["player"] = id
		assert_true(s.apply(j).ok, id)
	var full: Dictionary = GameCommand.join()
	full["player"] = "p-d"
	assert_false(s.apply(full.duplicate(true)).ok, "vier gleichzeitig verbunden")
	assert_false(s.disconnect_player(s.state.host_player), "der Host bleibt")
	for id: String in ["p-a", "p-b", "p-c"]:
		assert_true(s.disconnect_player(id), id)
	assert_true(s.apply(full.duplicate(true)).ok, "fünfter Spieler, nachdem drei gegangen sind")
	var e: Dictionary = GameCommand.join()
	e["player"] = "p-e"
	assert_true(s.apply(e).ok, "sechster Spieler")
	assert_eq(s.state.players.size(), 6, "alle bleiben im Spielstand (R10)")
	assert_eq(s.connected.size(), 3)
	var back: Dictionary = GameCommand.join()
	back["player"] = "p-a"
	assert_true(s.apply(back).ok, "Rückkehrer")
	assert_eq(s.state.players.size(), 6, "kein neuer Eintrag")
	# Getrennte Spieler geben ihr Fahrzeug frei.
	s.apply(GameCommand.debug("give_vehicles"))
	var b: Dictionary = GameCommand.board("pickup")
	b["player"] = "p-e"
	assert_true(s.apply(b).ok)
	assert_true(s.disconnect_player("p-e"))
	assert_eq(s.state.player("p-e").vehicle, "", "Sitz frei")


func test_home_slots_of_two_players_do_not_overlap() -> void:
	var s: GameSession = _session()
	var j: Dictionary = GameCommand.join()
	j["player"] = "p-zwei"
	assert_true(s.apply(j).ok)
	s.apply(GameCommand.debug("give_vehicles"))
	var ids: PackedStringArray = s.state.vehicle_ids()
	for a: int in ids.size():
		for b: int in range(a + 1, ids.size()):
			var va: VehicleInstance = s.state.vehicles[ids[a]]
			var vb: VehicleInstance = s.state.vehicles[ids[b]]
			var d: float = Vector2(va.x - vb.x, va.z - vb.z).length()
			var need: float = maxf(_model_size(va.model), _model_size(vb.model)) * 0.5
			assert_gt(d, need, "%s/%s (%s, %s)" % [va.model, vb.model, va.owner, vb.owner])


## Grobe Modellgröße (m) je Controller-Art: Flügler wie der Frachtjet (40 m Spannweite),
## Schweber mit Rotor, Bodenfahrzeuge.
func _model_size(model: String) -> float:
	match defs.get_vehicle(model).controller:
		"wing":
			return 40.0
		"hover":
			return 16.0
		_:
			return 8.0


func test_events_carry_tick_and_sequence() -> void:
	var s: GameSession = _session()
	s.state.felled = 2000.0
	var r: GameSession.AdvanceResult = s.advance(0.3)
	assert_true(r.has(GameEvent.LANDMARK))
	var e: Dictionary = r.first(GameEvent.LANDMARK)
	assert_eq(int(GameEvent.number(e, "tick")), 3, "Takt des Ereignisses")
	assert_between(int(GameEvent.number(e, "seq")), 1, s.state.event_seq)
	var back: Dictionary = JSON.parse_string(JSON.stringify(e))
	assert_eq(GameEvent.text(back, "id"), GameEvent.text(e, "id"), "JSON-tauglich")
	assert_eq(GameEvent.number(back, "tick"), GameEvent.number(e, "tick"))
	assert_eq(s.take_events().size(), 0, "abgeholt")


func test_mirror_session_generates_nothing_and_replays_ticker() -> void:
	var host: GameSession = _session()
	host.state.felled = 2000.0
	var events: Array[Dictionary] = host.advance(0.1).events
	var mirror: GameSession = GameSession.new(defs, GameState.from_dict(host.state.to_dict()))
	mirror.mirror = true
	mirror.state.felled = 9.0e5
	assert_eq(mirror.advance(1.0).events.size(), 0, "Spiegel erzeugt keine Ereignisse")
	assert_eq(mirror.apply(GameCommand.click()).reason, CommandResult.MIRROR)
	mirror.receive_events(events)
	assert_eq(mirror.take_events(), events)
	assert_eq(mirror.ticker.next_key(0), host.ticker.next_key(0), "gleiche Vorrangmeldung")


func test_inspector_is_placed_by_the_core() -> void:
	var s: GameSession = _session()
	s.apply(GameCommand.teleport(100.0, -20.0, 0.0))
	s.state.inspector_visible_s = 10.0
	var r: CommandResult = s.apply(GameCommand.body(100.0, -20.0, 0.0))
	assert_eq(r.events.size(), 0, "Körpermeldung allein prüft nichts nach")
	var adv: GameSession.AdvanceResult = s.advance(0.1)
	assert_true(adv.has(GameEvent.INSPECTOR_APPEARED))
	var d: float = Vector2(s.state.inspector_x - 100.0, s.state.inspector_z + 20.0).length()
	assert_almost_eq(d, GameSession.INSPECTOR_DISTANCE, 1e-6, "vor dem Bezugsspieler")
	assert_lt(s.state.inspector_z, -20.0, "in Blickrichtung (−Z)")
	assert_eq(s.state.inspector_player, s.state.host_player)
	assert_true(s.apply(GameCommand.bribe()).ok)
	assert_eq(s.state.inspector_player, "")


func test_office_moves_in_core_with_event() -> void:
	var s: GameSession = _session()
	# Kompakte Welt: die Erstrodung wächst bis ~1 km (danach Folgerotationen im Nachwuchs).
	s.state.felled = 1.2e5
	s.advance(0.1)
	var rho: float = s.state.field_office_rho
	assert_gt(rho, 0.0, "Feldbüro im Core aufgestellt")
	s.state.felled = 2.0e6
	var r: GameSession.AdvanceResult = s.advance(0.1)
	assert_true(r.has(GameEvent.OFFICE_MOVED), "Umzug als Ereignis")
	assert_gt(s.state.field_office_rho, rho)
	var keys: PackedStringArray = []
	while s.ticker.pending() > 0:
		keys.append(s.ticker.next_key(0))
	assert_true(keys.has(GameSession.OFFICE_TICKER_KEY), "Ticker meldet den Umzug")
