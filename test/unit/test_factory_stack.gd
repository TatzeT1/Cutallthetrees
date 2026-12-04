extends GutTest
## Plattformen und Rampen stapeln (Paket W1): Platte auf Platte, Rampe auf Platte, Rampe an Rampe
## bis zur nächsten Ebene, hängende Platten, Abriss von oben nach unten, Spielstand, Undo, Reihe
## als Rampenturm, Einrasten, begehbare Flächen und Bänder auf den oberen Ebenen.

var defs: Defs
var fd: DefsFactory3.Factory3Def


func before_all() -> void:
	defs = Defs.load_file()
	fd = defs.factory3


func _flat() -> FactoryMap.LandCtx:
	return FactoryMap.LandCtx.flat()


func _p(type: String, cx: int, cz: int, lvl: int = 0, rot: int = 0, mk: int = 1) -> FactoryMap.Part:
	return FactoryMap.Part.make(type, cx, cz, lvl, rot, "", mk)


## Rampe der Ebene [param lvl] und Stufe [param step] (mk = 1 + Stufe).
func _ramp(cx: int, cz: int, lvl: int, step: int, rot: int = 3) -> FactoryMap.Part:
	return _p("ramp", cx, cz, lvl, rot, 1 + step)


func _add(m: FactoryMap, p: FactoryMap.Part) -> int:
	var why: String = m.can_place(fd, p, _flat())
	assert_eq(why, FactoryMap.OK, "%s (%d,%d) E%d mk%d" % [p.type, p.cx, p.cz, p.lvl, p.mk])
	return m.add(p)


## Rampenstrecke Richtung +x (rot 3) ab Block (cx, cz): Stücke i = 0 … n−1, Höhe = Boden + i m.
func _climb(m: FactoryMap, cx: int, cz: int, n: int) -> Array[int]:
	var ids: Array[int] = []
	for i: int in n:
		var ls: Vector2i = FactoryStack.level_step(fd, i * 100)
		ids.append(_add(m, _ramp(cx + 2 * i, cz, ls.x, ls.y)))
	return ids


# --- Platte auf Platte -----------------------------------------------------------------------


func test_data_matches_the_model() -> void:
	assert_eq(FactoryStack.steps(fd), 5, "fünf Rampen je Etage")
	assert_eq(FactoryStack.level_step(fd, 0), Vector2i(0, 0))
	assert_eq(FactoryStack.level_step(fd, 100), Vector2i(1, 0), "1 m = Ebene 1")
	assert_eq(FactoryStack.level_step(fd, 400), Vector2i(1, 3))
	assert_eq(FactoryStack.level_step(fd, 600), Vector2i(2, 0), "6 m = Ebene 2")


func test_slab_stacks_on_slab_and_needs_support() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	assert_eq(m.can_place(fd, _p("foundation", 0, 0, 2), _flat()), FactoryMap.NO_LAND, "Luft")
	_add(m, _p("foundation", 0, 0, 1))
	_add(m, _p("foundation", 0, 0, 2))
	_add(m, _p("foundation", 0, 0, 3))
	assert_eq(m.can_place(fd, _p("foundation", 0, 0, 3), _flat()), FactoryMap.OCCUPIED)
	assert_eq(m.can_place(fd, _p("foundation", 4, 0, 2), _flat()), FactoryMap.NO_LAND, "daneben")
	# Eine Platte der Ebene 2 neben einer gestapelten (gleiche Ebene) hängt an ihr.
	assert_eq(m.can_place(fd, _p("foundation", 2, 0, 2), _flat()), FactoryMap.OK, "Nachbarplatte")


func test_machine_and_belt_stand_on_the_upper_slab() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_add(m, _p("foundation", 0, 0, 1))
	_add(m, _p("foundation", 0, 0, 2))
	assert_eq(m.can_place(fd, _p("sawmill", 0, 0, 2), _flat()), FactoryMap.OK)
	assert_eq(m.can_place(fd, _p("belt", 0, 0, 2), _flat()), FactoryMap.OK)
	assert_eq(m.can_place(fd, _p("belt", 8, 8, 2), _flat()), FactoryMap.NO_LAND)


# --- Rampe auf Platte und Rampe an Rampe -----------------------------------------------------


func test_ramp_on_a_platform_and_on_the_ground() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	assert_eq(m.can_place(fd, _ramp(0, 0, 1, 0), _flat()), FactoryMap.NO_LAND, "ohne Platte")
	assert_eq(m.can_place(fd, _ramp(0, 0, 0, 1), _flat()), FactoryMap.INVALID, "Boden: Stufe 0")
	assert_eq(m.can_place(fd, _ramp(1, 0, 1, 0), _flat()), FactoryMap.INVALID, "4-m-Raster")
	_add(m, _p("foundation", 0, 0, 1))
	assert_eq(m.can_place(fd, _ramp(0, 0, 1, 0), _flat()), FactoryMap.OK, "Rampe auf der Platte")
	assert_eq(m.can_place(fd, _ramp(0, 0, 1, 1), _flat()), FactoryMap.NO_LAND, "Stufe 1 hängt")


func test_ramps_chain_level_by_level_up_to_a_platform() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	# Boden → Ebene 1 (Platte), von dort fünf Rampen zur Ebene 2 (6 m).
	_add(m, _ramp(0, 0, 0, 0))
	_add(m, _p("foundation", 2, 0, 1))
	_add(m, _p("foundation", 4, 0, 1))
	var ids: Array[int] = []
	for i: int in 5:
		ids.append(_add(m, _ramp(6 + 2 * i, 0, 1, i)))
	assert_eq(m.part(ids[4]).mk, 5)
	# Platte der Ebene 2 am Ende der Kette: hängt am hohen Ende der fünften Rampe.
	assert_eq(m.can_place(fd, _p("foundation", 16, 0, 2), _flat()), FactoryMap.OK, "Plattform oben")
	assert_eq(m.can_place(fd, _p("foundation", 16, 0, 3), _flat()), FactoryMap.NO_LAND)
	_add(m, _p("foundation", 16, 0, 2))
	_add(m, _p("sawmill", 16, 0, 2))


func test_ramp_needs_a_chain_neighbour_at_the_right_height() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_add(m, _ramp(0, 0, 0, 0))
	# Folgerampe: Ebene 1 Stufe 0 passt (Höhe 1 m), Stufe 1 nicht (2 m).
	assert_eq(m.can_place(fd, _ramp(2, 0, 1, 0), _flat()), FactoryMap.OK)
	assert_eq(m.can_place(fd, _ramp(2, 0, 1, 1), _flat()), FactoryMap.NO_LAND, "zu hoch")
	assert_eq(m.can_place(fd, _ramp(2, 0, 1, 0, 0), _flat()), FactoryMap.NO_LAND, "andere Richtung")
	assert_eq(m.can_place(fd, _ramp(4, 0, 1, 0), _flat()), FactoryMap.NO_LAND, "Lücke")


func test_clearance_under_slabs_and_between_ramps() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_climb(m, 0, 0, 6)
	# Block 1 trägt Ebene 1/Stufe 0 (1 m … 2 m): 3 m Kopffreiheit unter der Platte reichen gerade.
	assert_ne(m.can_place(fd, _p("foundation", 2, 0, 2), _flat()), FactoryMap.OCCUPIED)
	# Block 2 trägt Stufe 1 (2 m … 3 m): die Platte der Ebene 2 (Unterkante 5 m) wäre zu tief.
	assert_eq(
		m.can_place(fd, _p("foundation", 4, 0, 2), _flat()), FactoryMap.OCCUPIED, "Rampe darunter"
	)
	# Zwei Rampen übereinander auf einem Block: Kopffreiheit fehlt.
	assert_eq(m.can_place(fd, _ramp(0, 0, 1, 2), _flat()), FactoryMap.OCCUPIED)
	# Platte der Ebene 2 über einer Rampe der Ebene 0 würde in sie ragen.
	var m2: FactoryMap = FactoryMap.new(fd)
	_add(m2, _p("foundation", 4, 0, 1))
	_add(m2, _ramp(0, 0, 0, 0))
	assert_eq(m2.can_place(fd, _p("foundation", 0, 0, 1), _flat()), FactoryMap.OCCUPIED)


# --- Abriss: obere Ebene zuerst --------------------------------------------------------------


func _cmd_remove(m: FactoryMap, id: int) -> FactoryBuildCmds.Outcome:
	return FactoryBuildCmds.apply(fd, m, FactoryBuildCmds.remove_id(id), _flat())


func test_demolish_top_first() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_add(m, _p("foundation", 0, 0, 1))
	_add(m, _p("foundation", 0, 0, 2))
	var low: int = m.floor_at(0, 0, 1).id
	var up: int = m.floor_at(0, 0, 2).id
	assert_eq(_cmd_remove(m, low).reason, FactoryBuildCmds.LOADED, "Platte trägt Platte")
	assert_true(_cmd_remove(m, up).ok)
	assert_true(_cmd_remove(m, low).ok)


func test_ramp_chain_is_demolished_from_the_top() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var ids: Array[int] = _climb(m, 0, 0, 4)
	var r: FactoryBuildCmds.Outcome = _cmd_remove(m, ids[1])
	assert_false(r.ok)
	assert_eq(r.reason, FactoryBuildCmds.CARRIES, "mittlere Rampe trägt die folgende")
	assert_eq(m.count(), 4)
	for k: int in range(3, -1, -1):
		assert_true(_cmd_remove(m, ids[k]).ok, "Rampe %d" % k)
	assert_eq(m.count(), 0)


func test_slab_hanging_on_a_ramp_keeps_the_ramp() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_add(m, _p("foundation", 0, 0, 1))
	var ids: Array[int] = []
	for i: int in 5:
		ids.append(_add(m, _ramp(2 + 2 * i, 0, 1, i)))
	var top: int = _add(m, _p("foundation", 12, 0, 2))
	var r: FactoryBuildCmds.Outcome = _cmd_remove(m, ids[4])
	assert_eq(r.reason, FactoryBuildCmds.CARRIES, "letzte Rampe trägt die obere Platte")
	assert_eq(_cmd_remove(m, top).ok, true)
	assert_true(_cmd_remove(m, ids[4]).ok)


func test_two_hanging_slabs_cannot_carry_each_other() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_add(m, _p("foundation", 0, 0, 1))
	var ids: Array[int] = []
	for i: int in 5:
		ids.append(_add(m, _ramp(2 + 2 * i, 0, 1, i)))
	_add(m, _p("foundation", 12, 0, 2))
	_add(m, _p("foundation", 14, 0, 2))
	# Nur die letzte Rampe hält die beiden Platten; sie bleibt, solange eine davon hängt.
	assert_eq(_cmd_remove(m, ids[4]).reason, FactoryBuildCmds.CARRIES)


func test_undo_restores_a_chain_in_building_order() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var ids: Array[int] = _climb(m, 0, 0, 3)
	var rows: Array[Array] = []
	for k: int in range(2, -1, -1):
		var o: FactoryBuildCmds.Outcome = _cmd_remove(m, ids[k])
		assert_true(o.ok)
		rows.append(o.record["removed"][0])
	var records: Array = []
	for k: int in rows.size():
		records.append({"cmd": FactoryBuildCmds.remove_id(1), "placed": [], "removed": [rows[k]]})
	for cmd: Dictionary in FactoryBuildCmds.undo_of(records):
		var u: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(fd, m, cmd, _flat())
		assert_true(u.ok, str(cmd))
	assert_eq(m.count(), 3)


# --- Spielstand ------------------------------------------------------------------------------


func test_stack_roundtrips_through_json() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_add(m, _p("foundation", 0, 0, 1))
	_add(m, _p("foundation", 0, 0, 2))
	_add(m, _ramp(2, 0, 1, 0))
	_add(m, _ramp(4, 0, 1, 1))
	_add(m, _ramp(6, 0, 1, 2))
	_add(m, _p("foundation", 0, 2, 2))
	_add(m, _p("sawmill", 0, 0, 2))
	var text: String = JSON.stringify(m.to_dict())
	var back: FactoryMap = FactoryMap.from_dict(JSON.parse_string(text), fd)
	assert_eq(back.dropped.size(), 0, "nichts verworfen")
	assert_eq(back.count(), m.count())
	assert_eq(JSON.stringify(back.to_dict()), text, "bitgleich")
	var r: FactoryMap.Part = back.part_at(4, 0, 1)
	assert_not_null(r)
	assert_eq(FactoryStack.step_of(fd, r), 1)
	assert_not_null(back.floor_at(0, 0, 2))


func test_load_drops_ramps_with_invalid_steps() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var d: Dictionary = {
		"rev": 1,
		"next_id": 3,
		"parts": [[1, "ramp", 0, 0, 0, 3, "", 2, 100, ""], [2, "ramp", 0, 4, 1, 3, "", 9, 100, ""]]
	}
	m = FactoryMap.from_dict(d, fd)
	assert_eq(m.count(), 0, "Stufe 1 am Boden und Stufe 8 sind ungültig")
	assert_eq(m.dropped.size(), 2)


func test_command_roundtrip_carries_the_step() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_add(m, _ramp(0, 0, 0, 0))
	var cmd: Dictionary = FactoryBuildCmds.place(_ramp(2, 0, 1, 0))
	var o: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(fd, m, cmd, _flat())
	assert_true(o.ok, o.reason)
	var cmd2: Dictionary = FactoryBuildCmds.place(_ramp(4, 0, 1, 1))
	assert_true(FactoryBuildCmds.apply(fd, m, cmd2, _flat()).ok)
	assert_eq(m.part_at(4, 0, 1).mk, 2)


# --- Reihe und Einrasten ---------------------------------------------------------------------


func test_row_of_ramps_climbs_block_by_block() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var row: Array[FactoryMap.Part] = FactoryBuild.row_n(
		fd, "ramp", Vector3i(0, 0, 0), Vector2i(1, 0), 8, 3
	)
	assert_eq(row.size(), 8)
	assert_eq(Vector2i(row[0].lvl, row[0].mk), Vector2i(0, 1))
	assert_eq(Vector2i(row[1].lvl, row[1].mk), Vector2i(1, 1), "1 m")
	assert_eq(Vector2i(row[5].lvl, row[5].mk), Vector2i(1, 5), "5 m")
	assert_eq(Vector2i(row[6].lvl, row[6].mk), Vector2i(2, 1), "6 m = Ebene 2")
	var chk: FactoryBuild.Check = FactoryBuild.check_all(
		fd, m, row, _flat(), PackedInt32Array(), 1.0e9
	)
	assert_true(chk.ok, "%s @%d" % [chk.reason, chk.index])
	# Gegen die Front gezogen fällt die Reihe; nach unten ist am Boden Schluss.
	var down: Array[FactoryMap.Part] = FactoryBuild.row_n(
		fd, "ramp", Vector3i(0, 0, 1), Vector2i(-1, 0), 4, 3, 0, "", 2
	)
	assert_eq(down.size(), 3, "von 2 m Höhe: 2 m, 1 m, Boden")
	assert_eq(Vector2i(down[2].lvl, down[2].mk), Vector2i(0, 1))


func test_row_with_gap_stays_flat() -> void:
	var row: Array[FactoryMap.Part] = FactoryBuild.row_n(
		fd, "ramp", Vector3i(0, 0, 0), Vector2i(1, 0), 3, 3, 1
	)
	for p: FactoryMap.Part in row:
		assert_eq(Vector2i(p.lvl, p.mk), Vector2i(0, 1))


func test_snap_continues_a_chain_and_climbs_onto_a_platform() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_add(m, _ramp(0, 0, 0, 0))
	var geo: FactoryMap.LandCtx = _flat()
	var cand: FactoryMap.Part = _p("ramp", 2, 0, 0, 3)
	assert_true(FactoryStack.snap_ramp(fd, m, cand, geo))
	assert_eq(Vector2i(cand.lvl, cand.mk), Vector2i(1, 1), "setzt die Kette fort")
	# Anderer Block, andere Richtung: bleibt eine Bodenrampe.
	var free: FactoryMap.Part = _p("ramp", 0, 8, 0, 3)
	assert_true(FactoryStack.snap_ramp(fd, m, free, geo))
	assert_eq(Vector2i(free.lvl, free.mk), Vector2i(0, 1))
	# Auf einer Platte (Ebene 1) bleibt die Rampe auf der Platte stehen.
	_add(m, _p("foundation", 8, 8, 1))
	var on: FactoryMap.Part = _p("ramp", 8, 8, 1, 3)
	assert_true(FactoryStack.snap_ramp(fd, m, on, geo))
	assert_eq(Vector2i(on.lvl, on.mk), Vector2i(1, 1))


func test_snap_turns_the_ramp_to_meet_a_chain() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_add(m, _ramp(0, 0, 0, 0))
	var cand: FactoryMap.Part = _p("ramp", 2, 0, 0, 0)
	assert_true(FactoryStack.snap_ramp(fd, m, cand, _flat()))
	# Ausgangszustand (Boden, Richtung +z) ist gültig und bleibt vor den Ketten anderer Richtung.
	assert_eq(cand.rot, 0)
	assert_eq(cand.lvl, 0)


func test_ghost_reasons_for_missing_support() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var def: DefsFactory3.PartDef = fd.part("ramp")
	assert_eq(
		BuildPreview.refine_reason(
			m, def, FactoryMap.NO_LAND, Vector3i(0, 0, 1), _ramp(0, 0, 1, 0)
		),
		BuildPreview.NO_SUPPORT
	)
	assert_eq(
		BuildPreview.refine_reason(m, fd.part("foundation"), FactoryMap.NO_LAND, Vector3i(0, 0, 2)),
		BuildPreview.NO_SUPPORT
	)
	assert_eq(
		BuildPreview.refine_reason(m, fd.part("foundation"), FactoryMap.NO_LAND, Vector3i(0, 0, 1)),
		FactoryMap.NO_LAND,
		"Ebene 1 ist Bauland-Frage"
	)
	assert_eq(BuildText.reason_key("no_support"), "BUILD_REASON_NO_SUPPORT")
	assert_eq(BuildText.reason_key("carries"), "BUILD_REASON_CARRIES")


# --- Begehbare Flächen -----------------------------------------------------------------------


func _flat_ground(_x: float, _z: float) -> float:
	return 0.0


func _top(res: FactoryFloors.Result, x: float, z: float) -> float:
	return WallBoxes.support(res.floors, Vector2(x, z), 0.05, 100.0)


func test_walkable_surfaces_follow_the_chain() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_climb(m, 0, 0, 3)
	_add(m, _p("foundation", 0, 4, 1))
	_add(m, _p("foundation", 0, 4, 2))
	var res: FactoryFloors.Result = FactoryFloors.build(fd, m, null, Callable(self, "_flat_ground"))
	# Rampen rot 3 (Front +x): Block i hat die Mitte (4 + 4 i, −2) im Weltrahmen; Mitte = Höhe i + 0,5.
	for i: int in 3:
		assert_almost_eq(_top(res, 2.0 + 4.0 * i, -2.0), float(i) + 0.5, 0.02, "Rampe %d" % i)
	# Obere Platte: Oberkante 6 m (Ebene 2), die untere 1 m.
	assert_almost_eq(_top(res, 2.0, -10.0), 6.0, 0.02)


func test_chain_surfaces_meet_at_the_seams() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_climb(m, 0, 0, 3)
	var res: FactoryFloors.Result = FactoryFloors.build(fd, m, null, Callable(self, "_flat_ground"))
	# Nahtstelle bei x = 4 (Welt): Ende der ersten Rampe = Anfang der zweiten = 1 m.
	assert_almost_eq(_top(res, 3.95, -2.0), 1.0, 0.07)
	assert_almost_eq(_top(res, 4.05, -2.0), 1.0, 0.07)
	assert_almost_eq(_top(res, 7.95, -2.0), 2.0, 0.07)


# --- Bänder auf den oberen Ebenen ------------------------------------------------------------


func _slab_block(m: FactoryMap, cx: int, cz: int, lvls: int) -> void:
	for l: int in range(1, lvls + 1):
		_add(m, _p("foundation", cx, cz, l))


func test_belt_router_runs_on_the_second_level() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	for x: int in range(0, 12, 2):
		_slab_block(m, x, 0, 2)
	var r: BeltRouter.Route = BeltRouter.route(
		fd, m, _flat(), Vector3i(0, 1, 2), Vector3i(10, 1, 2), 3, 3
	)
	assert_true(r.ok, r.reason)
	assert_eq(r.cells.size(), 11, "gerade über die Platten der Ebene 2")
	# Ein Sägewerk auf Ebene 2 steht im Weg; es gibt keine Platte zum Umgehen.
	m.add(_p("sawmill", 4, 0, 2))
	var blocked: BeltRouter.Route = BeltRouter.route(
		fd, m, _flat(), Vector3i(0, 1, 2), Vector3i(10, 1, 2), 3, 3
	)
	assert_false(blocked.ok)


func test_belt_changes_between_stacked_levels() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	for x: int in range(0, 10, 2):
		_slab_block(m, x, 0, 1 if x < 4 else 2)
	var plan: FactoryBuild.BeltPlan = FactoryBuild.plan_belt_ex(
		fd, m, Vector3i(0, 0, 1), Vector3i(8, 0, 2), 1, 0, _flat()
	)
	assert_true(plan.ok, plan.reason)
	assert_false(plan.parts.is_empty())
	var seen_levels: Dictionary[int, bool] = {}
	for p: FactoryMap.Part in plan.parts:
		seen_levels[p.lvl] = true
	assert_true(seen_levels.has(1) and seen_levels.has(2), "Band läuft über beide Ebenen")


func test_helper_functions_of_the_graph() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var a: int = _add(m, _ramp(0, 0, 0, 0))
	var b: int = _add(m, _ramp(2, 0, 1, 0))
	var c: int = _add(m, _ramp(4, 0, 1, 1))
	var ra: FactoryMap.Part = m.part(a)
	var rb: FactoryMap.Part = m.part(b)
	var rc: FactoryMap.Part = m.part(c)
	assert_true(FactoryStack.is_ramp(fd.part("ramp")))
	assert_false(FactoryStack.is_ramp(fd.part("stairs")))
	assert_eq(FactoryStack.step_cm(fd, rc), 100)
	assert_eq(FactoryStack.low_cm(fd, rc), 200)
	assert_eq(FactoryStack.high_cm(fd, rc), 300)
	assert_eq(FactoryStack.slab_span(fd, 1), Vector2i(0, 100), "Ebene 1 reicht bis zum Boden")
	assert_eq(FactoryStack.slab_span(fd, 2), Vector2i(500, 600))
	assert_true(FactoryStack.is_root(fd, ra))
	assert_false(FactoryStack.is_root(fd, rb))
	assert_eq(FactoryStack.links(fd, m, rb).size(), 2, "Vorgänger und Nachfolger")
	assert_true(FactoryStack.anchored(fd, m, rc))
	assert_false(FactoryStack.anchored(fd, m, rc, a), "ohne die Bodenrampe hängt die Kette")
	assert_true(FactoryStack.supported(fd, m, _ramp(6, 0, 1, 2)))
	assert_false(FactoryStack.supported(fd, m, _ramp(8, 0, 1, 2)))
	assert_true(FactoryStack.carries(fd, m, ra))
	assert_false(FactoryStack.carries(fd, m, rc), "das letzte Stück trägt nichts")
	assert_false(FactoryStack.clash(fd, m, rc))


# --- Review R1: Hängen, Maschinen unter Rampen, Abriss-Planung --------------------------------


## Platte der Ebene 1 bei (0, 0) mit fünf Rampen und einer Platte der Ebene 2 bei (12, 0) daran.
func _tower_with_top() -> FactoryMap:
	var m: FactoryMap = FactoryMap.new(fd)
	_add(m, _p("foundation", 0, 0, 1))
	for i: int in 5:
		_add(m, _ramp(2 + 2 * i, 0, 1, i))
	_add(m, _p("foundation", 12, 0, 2))
	return m


func test_hanging_slab_needs_clear_land_below() -> void:
	var m: FactoryMap = _tower_with_top()
	var land: FactoryMap.LandCtx = _flat()
	assert_eq(m.can_place(fd, _p("foundation", 14, 0, 2), land), FactoryMap.OK)
	land.is_clear = func(cx: int, _cz: int) -> bool: return cx < 14
	assert_eq(m.can_place(fd, _p("foundation", 14, 0, 2), land), FactoryMap.NO_LAND, "Wald/Wasser")
	assert_eq(m.can_place(fd, _p("foundation", 12, 2, 2), land), FactoryMap.OK, "Land bleibt frei")


func test_hanging_slab_follows_the_ground_at_its_anchor() -> void:
	var m: FactoryMap = _tower_with_top()
	var land: FactoryMap.LandCtx = _flat()
	land.height = func(cx: int, _cz: int) -> int: return 0 if cx < 14 else 400
	assert_eq(m.can_place(fd, _p("foundation", 14, 0, 2), land), FactoryMap.UNEVEN, "4 m Versatz")
	land.height = func(cx: int, _cz: int) -> int: return 0 if cx < 14 else 40
	assert_eq(m.can_place(fd, _p("foundation", 14, 0, 2), land), FactoryMap.OK)


func test_machine_under_a_ramp_clashes_in_both_directions() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	_add(m, _p("foundation", 0, 0, 1))
	# Rampe der Ebene 1 Stufe 1 (2 … 3 m) über dem Boden daneben, Maschine darunter.
	var ramp: FactoryMap.Part = _ramp(4, 0, 1, 1)
	_add(m, _ramp(2, 0, 1, 0))
	assert_eq(m.can_place(fd, _p("sawmill", 4, 0, 0), _flat()), FactoryMap.OK, "vor der Rampe")
	assert_eq(m.can_place(fd, ramp, _flat()), FactoryMap.OK)
	_add(m, ramp)
	assert_eq(
		m.can_place(fd, _p("sawmill", 4, 0, 0), _flat()),
		FactoryMap.OCCUPIED,
		"Maschine ragt in die Rampe"
	)
	var m2: FactoryMap = FactoryMap.new(fd)
	_add(m2, _p("foundation", 0, 0, 1))
	_add(m2, _ramp(2, 0, 1, 0))
	_add(m2, _p("sawmill", 4, 0, 0))
	assert_eq(
		m2.can_place(fd, _ramp(4, 0, 1, 1), _flat()), FactoryMap.OCCUPIED, "Rampe über Maschine"
	)


func test_remove_plan_keeps_carriers_with_reason() -> void:
	var m: FactoryMap = _tower_with_top()
	var top: FactoryMap.Part = m.floor_at(12, 0, 2)
	var rest: Array[FactoryMap.Part] = []
	for p: FactoryMap.Part in m.parts_sorted():
		if p.id != top.id:
			rest.append(p)
	var plan: FactoryBuildCmds.RemovePlan = FactoryBuildCmds.plan_remove(fd, m, rest)
	assert_true(plan.free.is_empty(), "alles unter der hängenden Platte bleibt")
	assert_eq(plan.reason, FactoryBuildCmds.CARRIES)
	rest.append(top)
	var all: FactoryBuildCmds.RemovePlan = FactoryBuildCmds.plan_remove(fd, m, rest)
	assert_eq(all.free.size(), rest.size(), "mit der oberen Platte darf alles weg")
	assert_eq(all.reason, "")
	var first: Array[FactoryMap.Part] = [m.part_at(2, 0, 1)] as Array[FactoryMap.Part]
	var p2: FactoryBuildCmds.RemovePlan = FactoryBuildCmds.plan_remove(fd, m, first)
	assert_true(p2.free.is_empty(), "erste Rampe trägt die Kette")
	assert_eq(p2.reason, FactoryBuildCmds.CARRIES)
