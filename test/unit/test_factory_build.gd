extends GutTest
## Bau-Kern (M5.9 Teil 3, Paket F): Ghost-Gründe und Verbindungen, Auto-Rotation, L-Pfad mit
## Rampen, Liften und Brücken, Reihen-Zoop, Kosten und Erstattung, Undo, Blaupausen.

var fd: DefsFactory3.Factory3Def
var m: FactoryMap


func before_each() -> void:
	fd = Defs.load_file().factory3
	m = FactoryMap.new(fd)


func _put(type: String, cx: int, cz: int, lvl: int = 0, rot: int = 0, mk: int = 1) -> int:
	return m.add(FactoryMap.Part.make(type, cx, cz, lvl, rot, "", mk))


## Sortierte Zeilen ohne IDs (Vergleich nach Undo: IDs werden nie wiederverwendet).
func _sig(map: FactoryMap) -> PackedStringArray:
	var out: PackedStringArray = []
	for p: FactoryMap.Part in map.parts_sorted():
		var row: Array = p.to_array()
		row.remove_at(0)
		out.append(str(row))
	out.sort()
	return out


## Ausgang des Teils i trifft einen Eingang des Teils i+1 (Ort, Höhe, Gegen-Normale).
func _chained(parts: Array[FactoryMap.Part]) -> bool:
	for i: int in parts.size() - 1:
		var hit: bool = false
		for o: FactoryNet.Port in FactoryNet.ports_of(fd, parts[i]):
			for n: FactoryNet.Port in FactoryNet.ports_of(fd, parts[i + 1]):
				if not o.is_input and n.is_input and o.pos == n.pos and o.normal == -n.normal:
					hit = true
		if not hit:
			return false
	return true


func _types(parts: Array[FactoryMap.Part]) -> PackedStringArray:
	var out: PackedStringArray = []
	for p: FactoryMap.Part in parts:
		out.append(p.type)
	return out


func _cmd_apply(cmd: Dictionary, money: float = INF) -> FactoryBuildCmds.Outcome:
	return FactoryBuildCmds.apply(fd, m, cmd, FactoryMap.LandCtx.flat(), money)


# --- Ghost -----------------------------------------------------------------------------------


func test_ghost_reasons() -> void:
	var land: FactoryMap.LandCtx = FactoryMap.LandCtx.flat()
	var g: FactoryBuild.Ghost = FactoryBuild.ghost(fd, m, FactoryMap.Part.make("belt", 0, 0), land)
	assert_true(g.ok)
	assert_eq(g.reason, "")
	assert_eq(g.price, 1.0)
	_put("belt", 0, 0)
	g = FactoryBuild.ghost(fd, m, FactoryMap.Part.make("belt", 0, 0), land)
	assert_false(g.ok)
	assert_eq(g.reason, FactoryMap.OCCUPIED)
	g = FactoryBuild.ghost(fd, m, FactoryMap.Part.make("nope", 5, 5), land)
	assert_eq(g.reason, FactoryMap.INVALID)
	land.is_clear = func(cx: int, _cz: int) -> bool: return cx != 7
	g = FactoryBuild.ghost(fd, m, FactoryMap.Part.make("belt", 7, 0), land)
	assert_eq(g.reason, FactoryMap.NO_LAND)
	land = FactoryMap.LandCtx.flat()
	land.height = func(cx: int, _cz: int) -> int: return 100 * cx
	g = FactoryBuild.ghost(fd, m, FactoryMap.Part.make("sawmill", 2, 2), land)
	assert_eq(g.reason, FactoryMap.UNEVEN)
	land = FactoryMap.LandCtx.flat()
	land.unlocked = func(_t: String, _mk: int) -> bool: return false
	g = FactoryBuild.ghost(fd, m, FactoryMap.Part.make("belt", 9, 9), land)
	assert_eq(g.reason, FactoryMap.LOCKED)
	land = FactoryMap.LandCtx.flat()
	land.affordable = func(_t: String) -> bool: return false
	g = FactoryBuild.ghost(fd, m, FactoryMap.Part.make("belt", 9, 9), land)
	assert_eq(g.reason, FactoryMap.TOO_EXPENSIVE)
	fd.limits[0] = 1
	g = FactoryBuild.ghost(fd, m, FactoryMap.Part.make("belt", 9, 9), FactoryMap.LandCtx.flat())
	assert_eq(g.reason, FactoryMap.LIMIT)


func test_ghost_connects_with_neighbours() -> void:
	var intake: int = _put("intake", 0, 0)
	var land: FactoryMap.LandCtx = FactoryMap.LandCtx.flat()
	var g: FactoryBuild.Ghost = FactoryBuild.ghost(fd, m, FactoryMap.Part.make("belt", 0, 2), land)
	assert_true(g.ok)
	assert_eq(g.connects.size(), 1)
	assert_eq(g.connects[0].part_id, intake)
	assert_eq(g.connects[0].type, "intake")
	assert_eq(g.connects[0].port, "in")
	assert_eq(g.connects[0].peer_port, "out_main")
	assert_false(g.connects[0].is_output)
	g = FactoryBuild.ghost(fd, m, FactoryMap.Part.make("belt", 6, 6), land)
	assert_eq(g.connects.size(), 0)
	# Ausgang an einen Eingang: Lager hinter dem Band.
	_put("belt", 0, 2)
	g = FactoryBuild.ghost(fd, m, FactoryMap.Part.make("storage_s", 0, 3), land)
	assert_eq(g.connects.size(), 1)
	assert_eq(g.connects[0].peer_port, "out_main")


func test_auto_rotate_snaps_to_free_port() -> void:
	_put("intake", 0, 0)
	var land: FactoryMap.LandCtx = FactoryMap.LandCtx.flat()
	for start: int in 4:
		var saw: FactoryMap.Part = FactoryMap.Part.make("sawmill", 0, 2, 0, start)
		var r: int = FactoryBuild.auto_rotate(fd, m, saw, land)
		assert_eq(r, 0, "Eingang zeigt zur Annahme (Start %d)" % start)
	var lone: FactoryMap.Part = FactoryMap.Part.make("sawmill", 20, 20, 0, 3)
	assert_eq(FactoryBuild.auto_rotate(fd, m, lone, land), 3, "ohne Nachbarn bleibt die Drehung")


# --- Bänder ----------------------------------------------------------------------------------


func test_belt_straight_and_curve() -> void:
	var parts: Array[FactoryMap.Part] = FactoryBuild.plan_belt(
		fd, m, Vector3i(0, 0, 0), Vector3i(0, 5, 0), 1
	)
	assert_eq(parts.size(), 6)
	for p: FactoryMap.Part in parts:
		assert_eq(p.type, "belt")
		assert_eq(p.rot, 0)
	assert_true(_chained(parts))
	# L-Pfad: erst x, dann z (Linkskurve), Ecke 1: erst z, dann x (Rechtskurve).
	parts = FactoryBuild.plan_belt(fd, m, Vector3i(0, 0, 0), Vector3i(3, 2, 0), 1, 0)
	assert_eq(parts.size(), 6)
	assert_eq(parts[3].type, "belt_curve_l")
	assert_eq(parts[0].rot, 3)
	assert_eq(parts[4].rot, 0)
	assert_true(_chained(parts))
	parts = FactoryBuild.plan_belt(fd, m, Vector3i(0, 0, 0), Vector3i(3, 2, 0), 1, 1)
	assert_eq(parts[2].type, "belt_curve_r")
	assert_true(_chained(parts))
	# Alle vier Richtungen.
	for b: Vector3i in [Vector3i(-3, 2, 0), Vector3i(3, -2, 0), Vector3i(-3, -2, 0)]:
		for corner: int in 2:
			assert_true(_chained(FactoryBuild.plan_belt(fd, m, Vector3i.ZERO, b, 1, corner)))
	# Einzelzelle, Richtungsvorgabe, Wende ist kein Pfad.
	var one: BeltPlanProbe = BeltPlanProbe.new(
		FactoryBuild.plan_belt_ex(fd, m, Vector3i(4, 4, 0), Vector3i(4, 4, 0), 2)
	)
	assert_eq(one.n, 1)
	var turn: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 0, 0), Vector3i(0, 3, 0), 1, 0, null, 2
	)
	assert_eq(turn.reason, FactoryBuild.NO_PATH)
	var bent: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 0, 0), Vector3i(0, 3, 0), 1, 0, null, 3, 1
	)
	assert_eq(bent.parts[0].type, "belt_curve_l", "Port zeigt nach +x, Pfad nach +z")
	assert_eq(bent.parts[3].type, "belt_curve_l", "aus der letzten Zelle nach −x")
	assert_true(bent.ok)


## Kleine Hilfe: Zahl der Teile eines Plans.
class BeltPlanProbe:
	var n: int = 0

	func _init(p: FactoryBuild.BeltPlan) -> void:
		n = p.parts.size()


func test_belt_mk_and_too_long() -> void:
	var parts: Array[FactoryMap.Part] = FactoryBuild.plan_belt(
		fd, m, Vector3i(0, 0, 0), Vector3i(0, 3, 0), 3
	)
	for p: FactoryMap.Part in parts:
		assert_eq(p.mk, 3)
	var plan: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 0, 0), Vector3i(0, 64, 0), 1
	)
	assert_eq(plan.reason, FactoryBuild.TOO_LONG)
	assert_true(plan.parts.is_empty())
	plan = FactoryBuild.plan_belt_ex(fd, m, Vector3i(0, 0, 0), Vector3i(0, 63, 0), 1)
	assert_true(plan.ok, "64 Felder gehen")
	assert_eq(plan.parts.size(), 64)


func test_belt_blocked_reports_cell() -> void:
	_put("storage_s", 0, 3)
	var plan: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 0, 0), Vector3i(0, 5, 0), 1
	)
	assert_false(plan.ok)
	assert_eq(plan.reason, FactoryMap.OCCUPIED)
	assert_eq(plan.check.index, 3)
	assert_eq(plan.check.cell, Vector3i(0, 3, 0))
	assert_eq(plan.parts.size(), 6, "Teile bleiben für den roten Ghost")


func test_belt_ramp_up_lands_on_foundation() -> void:
	_put("foundation", 0, 4, 1)
	_put("foundation", 0, 6, 1)
	var plan: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 0, 0), Vector3i(0, 6, 1), 1
	)
	assert_true(plan.ok, plan.reason)
	assert_eq(
		_types(plan.parts), PackedStringArray(["belt", "belt", "belt_ramp", "belt", "belt", "belt"])
	)
	assert_eq(plan.parts[2].cz, 2, "Rampe auf Boden direkt vor der Platte")
	assert_eq(plan.parts[2].lvl, 0)
	assert_eq(plan.parts[3].lvl, 1)
	assert_true(_chained(plan.parts))
	# Abwärts auf demselben Weg zurück.
	var down: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 7, 1), Vector3i(0, 0, 0), 1
	)
	assert_true(down.ok, down.reason)
	assert_eq(_types(down.parts)[4], "belt_ramp_down")
	assert_true(_chained(down.parts))


func test_belt_lift_up_and_down() -> void:
	_put("foundation", 0, 0, 1)
	_put("foundation", 0, 2, 1)
	_put("foundation", 0, 2, 2)
	var up: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 0, 1), Vector3i(0, 3, 2), 1
	)
	assert_true(up.ok, up.reason)
	assert_eq(_types(up.parts), PackedStringArray(["belt", "belt_lift", "belt", "belt"]))
	assert_eq(up.parts[1].lvl, 1)
	assert_true(_chained(up.parts))
	var down: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 3, 2), Vector3i(0, 0, 1), 1
	)
	assert_true(down.ok, down.reason)
	assert_true(_types(down.parts).has("belt_lift_down"))
	assert_true(_chained(down.parts))
	# Kein Platz für den Wechsel: eine Zelle bis zum Ziel auf anderer Ebene.
	var none: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 0, 1), Vector3i(0, 0, 3), 1
	)
	assert_eq(none.reason, FactoryBuild.NO_RAMP_ROOM)


func _cross_setup(rot: int = 0) -> int:
	var first: int = -1
	for z: int in 5:
		var id: int = _put("belt", 5, z, 0, rot)
		first = id if first < 0 else first
	return first


func test_belt_crosses_with_bridge() -> void:
	var existing: int = _cross_setup()
	var plan: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 2, 0), Vector3i(10, 2, 0), 2
	)
	assert_true(plan.ok, plan.reason)
	assert_eq(
		_types(plan.parts),
		PackedStringArray(
			[
				"belt",
				"belt",
				"belt",
				"belt_ramp",
				"bridge",
				"belt_ramp_down",
				"belt",
				"belt",
				"belt"
			]
		)
	)
	assert_eq(plan.replaced.size(), 1)
	assert_eq(m.part(plan.replaced[0]).cx, 5)
	assert_eq(plan.parts[4].mk, 2, "Brücke übernimmt die höhere Stufe")
	assert_true(plan.replaced[0] >= existing)
	assert_true(_chained(plan.parts))
	var q: FactoryBuild.Quote = FactoryBuild.quote(fd, m, plan.parts, plan.replaced)
	assert_eq(q.total, 14.0, "6 Bänder, 2 Rampen à 2, Brücke 4")
	assert_eq(q.refund, 1.0)
	assert_eq(q.net(), 13.0)
	# Mit der Referenz-Ausführung wird die Brücke gesetzt und das Band abgerissen.
	var o: FactoryBuildCmds.Outcome = _cmd_apply(
		FactoryBuildCmds.belt(Vector3i(0, 2, 0), Vector3i(10, 2, 0), 2)
	)
	assert_true(o.ok, o.reason)
	assert_eq(o.removed.size(), 1)
	assert_eq(o.placed.size(), 9)
	assert_not_null(m.part_at(5, 2, 0))
	assert_eq(m.part_at(5, 2, 0).type, "bridge")


func test_belt_cannot_cross_wrong_direction_or_without_room() -> void:
	_cross_setup(2)
	var plan: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 2, 0), Vector3i(10, 2, 0), 1
	)
	assert_eq(plan.reason, FactoryBuild.CANNOT_CROSS)
	assert_true(plan.parts.is_empty())
	m.clear()
	_cross_setup(0)
	plan = FactoryBuild.plan_belt_ex(fd, m, Vector3i(4, 2, 0), Vector3i(10, 2, 0), 1)
	assert_eq(plan.reason, FactoryBuild.CANNOT_CROSS, "kein Platz für die Rampe davor")


# --- Reihe -----------------------------------------------------------------------------------


func test_row_spacing_and_direction() -> void:
	var a: Vector3i = Vector3i(0, 0, 0)
	var parts: Array[FactoryMap.Part] = FactoryBuild.row(fd, m, "sawmill", a, Vector3i(7, 0, 0), 0)
	assert_eq(parts.size(), 4)
	assert_eq(parts[3].cx, 6)
	parts = FactoryBuild.row(fd, m, "sawmill", a, Vector3i(7, 0, 0), 0, 1)
	assert_eq(parts.size(), 3, "Abstand 1 Feld")
	assert_eq(parts[2].cx, 6)
	parts = FactoryBuild.row(fd, m, "sawmill", Vector3i(10, 0, 0), Vector3i(0, 0, 0), 0)
	assert_eq(parts.size(), 6)
	assert_eq(parts[5].cx, 0)
	parts = FactoryBuild.row(fd, m, "sawmill", a, Vector3i(1, 9, 0), 1)
	assert_eq(parts[1].cz, 2)
	assert_eq(parts[1].cx, 0)
	assert_eq(parts[0].rot, 1)
	parts = FactoryBuild.row(fd, m, "belt", a, Vector3i(100, 0, 0), 0)
	assert_eq(parts.size(), FactoryBuild.MAX_ROW)
	assert_true(FactoryBuild.row(fd, m, "nope", a, Vector3i(3, 0, 0), 0).is_empty())
	assert_eq(FactoryBuild.row(fd, m, "belt", a, a, 0).size(), 1)


func test_row_command_roundtrip() -> void:
	var cmd: Dictionary = FactoryBuildCmds.row_between(
		fd, m, "sawmill", Vector3i(10, 0, 0), Vector3i(0, 0, 0), 0, 1
	)
	var args: Dictionary = cmd["args"]
	assert_eq(args.get("n") as int, 4)
	assert_eq(args.get("dir") as int, 1)
	assert_lte(args.size(), GameCommand.MAX_ARGS)
	var o: FactoryBuildCmds.Outcome = _cmd_apply(cmd)
	assert_true(o.ok, o.reason)
	assert_eq(o.placed.size(), 4)
	assert_not_null(m.part_at(1, 0))
	assert_null(m.part_at(3, 0), "Lücke")
	var bad: FactoryBuildCmds.Outcome = _cmd_apply(cmd)
	assert_false(bad.ok)
	assert_eq(bad.reason, FactoryMap.OCCUPIED)
	assert_eq(m.count(), 4, "ganz oder gar nicht")


# --- Kosten, Erstattung, Undo ---------------------------------------------------------------


func test_quote_growth_and_free_first() -> void:
	assert_eq(FactoryBuild.unit_price(fd, "intake", 0), 0.0)
	assert_eq(FactoryBuild.unit_price(fd, "intake", 1), 1000.0)
	assert_eq(FactoryBuild.unit_price(fd, "intake", 2), 1500.0)
	assert_almost_eq(FactoryBuild.unit_price(fd, "sawmill", 2), 56.0 * 1.04 * 1.04, 1e-9)
	assert_eq(FactoryBuild.unit_price(fd, "nope", 0), 0.0)
	var parts: Array[FactoryMap.Part] = [
		FactoryMap.Part.make("intake", 0, 0),
		FactoryMap.Part.make("intake", 4, 0),
		FactoryMap.Part.make("intake", 8, 0),
	]
	var q: FactoryBuild.Quote = FactoryBuild.quote(fd, m, parts)
	assert_eq(q.prices, PackedFloat64Array([0.0, 1000.0, 1500.0]))
	assert_eq(q.total, 2500.0)
	assert_eq(q.net(), 2500.0)
	_put("intake", 20, 20)
	assert_eq(FactoryBuild.quote(fd, m, parts).prices[0], 1000.0)
	assert_eq(FactoryBuild.refund_of(fd, m, 99), 0.0)


func test_refund_is_symmetric() -> void:
	var spent: float = 0.0
	for i: int in 4:
		var o: FactoryBuildCmds.Outcome = _cmd_apply(
			FactoryBuildCmds.place(FactoryMap.Part.make("intake", i * 4, 0))
		)
		assert_true(o.ok, o.reason)
		spent += o.spent
	var gone: FactoryBuildCmds.Outcome = _cmd_apply(FactoryBuildCmds.remove_rect(0, 0, 20, 4, 0))
	assert_true(gone.ok)
	assert_eq(gone.removed.size(), 4)
	assert_almost_eq(gone.refunded, spent, 1e-9)
	assert_eq(m.count(), 0)


func test_too_expensive_changes_nothing() -> void:
	var cmd: Dictionary = FactoryBuildCmds.place(FactoryMap.Part.make("sawmill", 0, 0))
	var o: FactoryBuildCmds.Outcome = _cmd_apply(cmd, 10.0)
	assert_false(o.ok)
	assert_eq(o.reason, FactoryMap.TOO_EXPENSIVE)
	assert_eq(m.count(), 0)
	assert_true(_cmd_apply(cmd, 56.0).ok)


func test_undo_restores_exactly() -> void:
	_cross_setup()
	var base: PackedStringArray = _sig(m)
	var recs: Array = []
	var cmds: Array[Dictionary] = [
		FactoryBuildCmds.place(FactoryMap.Part.make("intake", 0, 8)),
		FactoryBuildCmds.belt(Vector3i(0, 2, 0), Vector3i(10, 2, 0), 1),
		FactoryBuildCmds.row_between(fd, m, "sawmill", Vector3i(12, 10, 0), Vector3i(20, 10, 0), 0),
		FactoryBuildCmds.remove_rect(5, 0, 5, 1, 0),
	]
	for c: Dictionary in cmds:
		var o: FactoryBuildCmds.Outcome = _cmd_apply(c)
		assert_true(o.ok, o.reason)
		recs.append(o.record)
	assert_ne(_sig(m), base)
	for u: Dictionary in FactoryBuildCmds.undo_of(recs):
		var r: FactoryBuildCmds.Outcome = _cmd_apply(u)
		assert_true(r.ok, "%s: %s" % [u["type"], r.reason])
	assert_eq(_sig(m), base, "Undo stellt die Teile exakt wieder her")


func test_undo_of_bare_place_and_empty() -> void:
	var cmd: Dictionary = FactoryBuildCmds.place(FactoryMap.Part.make("belt", 3, 4, 0, 1))
	var inv: Array = FactoryBuildCmds.undo_of([cmd])
	assert_eq(inv.size(), 1)
	var args: Dictionary = (inv[0] as Dictionary)["args"]
	assert_eq(args.get("cx0") as int, 3)
	assert_eq(args.get("cz1") as int, 4)
	assert_eq(args.get("expect") as String, "belt")
	assert_true(FactoryBuildCmds.undo_of([]).is_empty())
	assert_true(
		(
			FactoryBuildCmds
			. undo_of([{"cmd": FactoryBuildCmds.blueprint_save(0, 0, 1, 1, 0, 0, "x")}])
			. is_empty()
		)
	)


func test_remove_checks_changes_and_loads() -> void:
	_put("foundation", 0, 0, 1)
	_put("belt", 0, 0, 1)
	var f: int = m.part_at(0, 0, 1).id
	var floor_id: int = m.floor_at(0, 0, 1).id
	var o: FactoryBuildCmds.Outcome = _cmd_apply(FactoryBuildCmds.remove_id(floor_id))
	assert_false(o.ok)
	assert_eq(o.reason, FactoryBuildCmds.LOADED)
	o = _cmd_apply(FactoryBuildCmds.remove_id(f, "sawmill"))
	assert_eq(o.reason, FactoryBuildCmds.CHANGED)
	o = _cmd_apply(FactoryBuildCmds.remove_id(999))
	assert_eq(o.reason, FactoryBuildCmds.NOT_FOUND)
	assert_true(_cmd_apply(FactoryBuildCmds.remove_id(f, "belt")).ok)
	assert_true(_cmd_apply(FactoryBuildCmds.remove_id(floor_id)).ok)
	assert_eq(_cmd_apply({"type": "nope", "args": {}}).reason, FactoryBuildCmds.BAD_TYPE)
	assert_eq(
		_cmd_apply(FactoryBuildCmds.remove_rect(50, 50, 51, 51)).reason, FactoryBuildCmds.NOT_FOUND
	)


func test_command_args_are_flat_and_small() -> void:
	var cmds: Array[Dictionary] = [
		FactoryBuildCmds.place(FactoryMap.Part.make("belt", 0, 0)),
		FactoryBuildCmds.belt(Vector3i.ZERO, Vector3i.ONE, 1),
		FactoryBuildCmds.row("sawmill", Vector3i.ZERO, 0, 3, 0),
		FactoryBuildCmds.remove_id(3),
		FactoryBuildCmds.blueprint_save(0, 0, 3, 3, 0, 2, "Säge"),
		FactoryBuildCmds.blueprint_paste(2, 4, 4, 0, 1),
	]
	for c: Dictionary in cmds:
		assert_true(FactoryBuildCmds.TYPES.has(c["type"] as String))
		var args: Dictionary = c["args"]
		assert_lte(args.size(), GameCommand.MAX_ARGS)
		for v: Variant in args.values():
			assert_true(typeof(v) in [TYPE_INT, TYPE_STRING, TYPE_FLOAT, TYPE_BOOL])


# --- Blaupausen ------------------------------------------------------------------------------


func _small_plant() -> void:
	_put("intake", 0, 0)
	_put("belt", 0, 2)
	_put("belt", 0, 3)
	_put("sawmill", 0, 4)
	var sorter: int = _put("sorter", 4, 4)
	m.configure(fd, sorter, "filters", PackedStringArray(["planks", "*", ""]))


func test_blueprint_capture_rotate_paste() -> void:
	_small_plant()
	var bp: FactoryBlueprint = FactoryBlueprint.capture(fd, m, 0, 0, 4, 5, 0, "Sägestraße")
	assert_eq(bp.reason, "")
	assert_eq(bp.rows.size(), 5)
	assert_eq(bp.w, 5)
	assert_eq(bp.h, 6)
	var r1: FactoryBlueprint = bp.rotated(fd, 1)
	assert_eq(r1.w, 6)
	assert_eq(r1.h, 5)
	assert_eq(bp.rotated(fd, 4).rows, bp.rows, "vier Vierteldrehungen = Original")
	assert_eq(bp.rotated(fd, 0).rows, bp.rows)
	var r2: FactoryBlueprint = r1.rotated(fd, 1)
	assert_eq(r2.rows, bp.rotated(fd, 2).rows)
	# Eingesetzt bleiben die Verbindungen erhalten, in jeder Drehung.
	for q: int in 4:
		var target: FactoryMap = FactoryMap.new(fd)
		var parts: Array[FactoryMap.Part] = bp.to_parts(fd, 20, -10, 0, q)
		assert_eq(parts.size(), 5)
		for p: FactoryMap.Part in parts:
			assert_ne(target.add(p), -1, "Drehung %d: Teil passt" % q)
		var net: FactoryNet = FactoryNet.build(fd, target)
		var chain: int = 0
		for s: FactoryNet.Segment in net.segments:
			if s.from_id > 0 and s.to_id > 0:
				chain += 1
		assert_eq(chain, 1, "Annahme → Band → Säge bleibt verbunden (Drehung %d)" % q)
		var sorter_part: FactoryMap.Part = null
		for p: FactoryMap.Part in target.parts_sorted():
			if p.type == "sorter":
				sorter_part = p
		assert_eq(sorter_part.filters, PackedStringArray(["planks", "*", ""]))
		assert_eq(sorter_part.rot, q)


func test_blueprint_limits_and_json() -> void:
	_small_plant()
	var big: FactoryBlueprint = FactoryBlueprint.capture(fd, m, 0, 0, 32, 2, 0, "")
	assert_eq(big.reason, FactoryBlueprint.TOO_BIG)
	var none: FactoryBlueprint = FactoryBlueprint.capture(fd, m, 50, 50, 52, 52, 0, "")
	assert_eq(none.reason, FactoryBlueprint.EMPTY)
	var cut: FactoryBlueprint = FactoryBlueprint.capture(fd, m, 0, 0, 0, 1, 0, "x")
	assert_eq(cut.reason, FactoryBlueprint.EMPTY, "halbe Teile zählen nicht")
	fd.limits[9] = 3
	assert_eq(FactoryBlueprint.capture(fd, m, 0, 0, 4, 5, 0, "").reason, FactoryBlueprint.TOO_MANY)
	fd.limits[9] = 256
	var bp: FactoryBlueprint = FactoryBlueprint.capture(fd, m, 0, 0, 4, 5, 0, "A".repeat(80))
	assert_eq(bp.bp_name.length(), FactoryBlueprint.NAME_MAX)
	var text: String = JSON.stringify(bp.to_dict())
	var back: FactoryBlueprint = FactoryBlueprint.from_dict(JSON.parse_string(text))
	assert_not_null(back)
	assert_eq(back.rows, bp.rows)
	assert_eq(back.w, bp.w)
	assert_eq(back.bp_name, bp.bp_name)
	for junk: Variant in [
		null,
		5,
		{},
		{"w": 3, "h": 3, "rows": 5},
		{"w": 3, "h": 3, "rows": [[1, 2]]},
		{"w": 99, "h": 3, "rows": []},
		{"w": 3, "h": 3, "rows": [["belt", "a", 0, 0, 0, "", 1, 100, ""]]},
	]:
		assert_null(FactoryBlueprint.from_dict(junk))
	var book: FactoryBlueprint.Book = FactoryBlueprint.Book.new()
	assert_true(book.set_slot(3, bp))
	assert_false(book.set_slot(32, bp))
	assert_null(book.get_slot(-1))
	var book2: FactoryBlueprint.Book = FactoryBlueprint.Book.from_array(
		JSON.parse_string(JSON.stringify(book.to_array()))
	)
	assert_eq(book2.get_slot(3).rows, bp.rows)
	assert_null(book2.get_slot(2))
	assert_eq(FactoryBlueprint.Book.from_array(7).slots.size(), FactoryBlueprint.SLOTS)


func test_blueprint_commands_paste_is_all_or_nothing() -> void:
	_small_plant()
	var book: FactoryBlueprint.Book = FactoryBlueprint.Book.new()
	var land: FactoryMap.LandCtx = FactoryMap.LandCtx.flat()
	var save: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(
		fd, m, FactoryBuildCmds.blueprint_save(0, 0, 4, 5, 0, 1, "Werk"), land, INF, book
	)
	assert_true(save.ok, save.reason)
	assert_not_null(book.get_slot(1))
	var no_slot: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(
		fd, m, FactoryBuildCmds.blueprint_save(0, 0, 4, 5, 0, 40, "x"), land, INF, book
	)
	assert_eq(no_slot.reason, FactoryBlueprint.BAD_SLOT)
	var before: PackedStringArray = _sig(m)
	var clash: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(
		fd, m, FactoryBuildCmds.blueprint_paste(1, -1, 0, 0, 0), land, INF, book
	)
	assert_false(clash.ok)
	assert_eq(clash.reason, FactoryMap.OCCUPIED)
	assert_ne(clash.index, -1)
	assert_eq(_sig(m), before)
	var pricey: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(
		fd, m, FactoryBuildCmds.blueprint_paste(1, 30, 30, 0, 2), land, 100.0, book
	)
	assert_eq(pricey.reason, FactoryMap.TOO_EXPENSIVE)
	var empty: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(
		fd, m, FactoryBuildCmds.blueprint_paste(5, 30, 30, 0, 2), land, INF, book
	)
	assert_eq(empty.reason, FactoryBlueprint.BAD_SLOT)
	var ok: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(
		fd, m, FactoryBuildCmds.blueprint_paste(1, 30, 30, 0, 1), land, INF, book
	)
	assert_true(ok.ok, ok.reason)
	assert_eq(ok.placed.size(), 5)
	assert_gt(ok.spent, 0.0)
	# Undo der Blaupause = Abriss der gesetzten IDs.
	for u: Dictionary in FactoryBuildCmds.undo_of([ok.record]):
		assert_true(FactoryBuildCmds.apply(fd, m, u, land).ok)
	assert_eq(_sig(m), before)
	var nobook: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(
		fd, m, FactoryBuildCmds.blueprint_paste(1, 30, 30, 0, 1), land
	)
	assert_eq(nobook.reason, FactoryBlueprint.BAD_SLOT)


func test_blueprint_foundations_come_first() -> void:
	_put("foundation", 0, 0, 1)
	_put("belt", 0, 0, 1)
	_put("belt", 1, 0, 1)
	var bp: FactoryBlueprint = FactoryBlueprint.capture(fd, m, 0, 0, 1, 1, 1, "Platte")
	assert_eq(bp.rows.size(), 3)
	var parts: Array[FactoryMap.Part] = bp.to_parts(fd, 10, 10, 1)
	assert_eq(parts[0].type, "foundation")
	var target: FactoryMap = FactoryMap.new(fd)
	assert_eq(target.can_place(fd, parts[1], FactoryMap.LandCtx.flat()), FactoryMap.NO_LAND)
	assert_ne(target.add(parts[0]), -1)
	assert_eq(target.can_place(fd, parts[1], FactoryMap.LandCtx.flat()), FactoryMap.OK)
