extends GutTest
## Band-Vorschau mit Auto-Pfad (Kette 2): U-Bogen, Port-Einrasten vor dem Port, rote Vorschau mit
## [member BuildPreview.Result.bad_index], Preis, Koop-Digest und die Kante im Netz.

const T0: float = 1_795_000_000.0
const CX: int = 60
const CZ: int = -38

var defs: Defs
var s: GameSession
var tool: BuildTool


func before_all() -> void:
	defs = Defs.load_file()


func before_each() -> void:
	s = _session()
	tool = BuildTool.new()
	tool.setup(s, func(cmd: Dictionary) -> CommandResult: return s.apply(cmd))
	assert_true(tool.select_type("belt"))


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	st.refinement_level = 1
	st.last_saved_unix = T0
	return GameSession.new(defs, st, 5)


func _works(sess: GameSession = null) -> FactoryWorks:
	return FactoryWorks.ensure(defs, (sess if sess != null else s).state)


func _place(type: String, cx: int, cz: int, rot: int = 0, sess: GameSession = null) -> int:
	var why: Array[String] = []
	var id: int = FactoryChain.place(sess if sess != null else s, type, cx, cz, rot, "", why)
	assert_gt(id, 0, "%s: %s" % [type, why])
	return id


func _preview(
	a: Vector3i, b: Vector3i, corner: int = FactoryBuild.CORNER_AUTO
) -> BuildPreview.Result:
	return BuildPreview.belt(s, _works(), a, b, 0, corner)


func _free_port(id: int, want_input: bool) -> FactoryNet.Port:
	var p: FactoryMap.Part = _works().map.part(id)
	for port: FactoryNet.Port in FactoryNet.ports_of(defs.factory3, p):
		if port.is_input == want_input:
			return port
	return null


func test_saw_output_south_reaches_a_store_to_the_north() -> void:
	# Sägewerk-Ausgang zeigt nach Süden (Drehung 0: Ausgang bei +y), das Lager liegt nördlich.
	var saw: int = _place("sawmill", CX, CZ + 12, 0)
	var store: int = _place("storage_s", CX + 2, CZ, 0)
	var out: FactoryNet.Port = _free_port(saw, false)
	assert_not_null(out)
	var pv: BuildPreview.Result = _preview(Vector3i(CX, CZ + 12, 0), Vector3i(CX + 2, CZ, 0))
	assert_true(pv.ok, pv.reason)
	assert_gt(pv.parts.size(), 3)
	assert_eq(pv.bad_index, -1)
	var net_id: int = store
	assert_gt(net_id, 0)


func test_red_preview_names_the_first_bad_part() -> void:
	_place("sawmill", CX, CZ, 0)
	var wall: Array[Vector2i] = []
	# Ziel ringsum zugemauert: Bänder statt Mauer.
	for p: Vector2i in [
		Vector2i(CX + 12, CZ),
		Vector2i(CX + 14, CZ),
		Vector2i(CX + 13, CZ + 1),
		Vector2i(CX + 13, CZ - 1)
	]:
		wall.append(p)
		_place("belt", p.x, p.y, 0)
	var pv: BuildPreview.Result = _preview(Vector3i(CX + 8, CZ + 6, 0), Vector3i(CX + 13, CZ, 0))
	assert_false(pv.ok)
	assert_ne(pv.reason, "")
	assert_false(pv.parts.is_empty(), "Ersatzpfad als Ghost")
	assert_gte(pv.bad_index, 0)
	assert_lt(pv.bad_index, pv.parts.size())


func test_price_is_cells_times_belt_price() -> void:
	var pv: BuildPreview.Result = _preview(Vector3i(CX, CZ, 0), Vector3i(CX + 5, CZ, 0))
	assert_true(pv.ok, pv.reason)
	assert_eq(pv.parts.size(), 6)
	var one: BuildPreview.Result = _preview(Vector3i(CX, CZ, 0), Vector3i(CX, CZ, 0))
	assert_almost_eq(pv.price, one.price * 6.0, 0.001)


func test_aiming_in_front_of_an_input_snaps_to_it() -> void:
	var saw: int = _place("sawmill", CX, CZ, 0)
	var inp: FactoryNet.Port = _free_port(saw, true)
	var front: Vector2i = FactoryBuild.outside_cell(inp)
	var pv: BuildPreview.Result = _preview(
		Vector3i(front.x - 8, front.y - 8, 0), Vector3i(front.x, front.y, 0)
	)
	assert_true(pv.ok, pv.reason)
	assert_eq(pv.snaps.size(), 1, "Ende ist am Eingang eingerastet")
	var sn: Dictionary = pv.snaps[0]
	var sn_id: int = sn["id"]
	var sn_in: bool = sn["input"]
	assert_eq(sn_id, saw)
	assert_true(sn_in)


func test_aiming_next_to_the_machine_snaps_to_the_nearest_free_port() -> void:
	var saw: int = _place("sawmill", CX, CZ, 0)
	var inp: FactoryNet.Port = _free_port(saw, true)
	var front: Vector2i = FactoryBuild.outside_cell(inp)
	var snap: Dictionary = BuildPick.port_snap(
		defs.factory3, _works().map, front + Vector2i(1, 0), 0, false
	)
	var snap_ok: bool = snap["ok"]
	var snap_id: int = snap["part_id"]
	var snap_cell: Vector2i = snap["cell"]
	assert_true(snap_ok, "ein Feld daneben rastet noch ein")
	assert_eq(snap_id, saw)
	assert_eq(snap_cell, front)
	var far: Dictionary = BuildPick.port_snap(
		defs.factory3, _works().map, front + Vector2i(4, 0), 0, false
	)
	var far_ok: bool = far["ok"]
	assert_false(far_ok, "vier Felder daneben nicht")


func test_coop_both_sessions_compute_the_same_path() -> void:
	var s2: GameSession = _session()
	for sess: GameSession in [s, s2]:
		_place("sawmill", CX, CZ + 12, 0, sess)
		_place("storage_s", CX + 2, CZ, 0, sess)
	var cmd: Dictionary = GameCommand.f3_belt(
		CX, CZ + 14, CX + 2, CZ - 3, FactoryBuild.CORNER_AUTO, 1, 0, 0, -1, 0
	)
	var r1: CommandResult = s.apply(cmd)
	var r2: CommandResult = s2.apply(cmd)
	assert_eq(r1.ok, r2.ok)
	assert_eq(_sig(_works(s)), _sig(_works(s2)), "gleiche Teile in beiden Sitzungen")


func _sig(w: FactoryWorks) -> PackedStringArray:
	var out: PackedStringArray = []
	for p: FactoryMap.Part in w.map.parts_sorted():
		var row: Array = p.to_array()
		row.remove_at(0)
		out.append(str(row))
	out.sort()
	return out


func test_saw_to_store_creates_a_net_edge() -> void:
	var saw: int = _place("sawmill", CX, CZ + 12, 0)
	var store: int = _place("storage_s", CX + 2, CZ, 0)
	var out: FactoryNet.Port = _free_port(saw, false)
	var inp: FactoryNet.Port = _free_port(store, true)
	var a: Vector2i = FactoryBuild.outside_cell(out)
	var b: Vector2i = FactoryBuild.outside_cell(inp)
	var cmd: Dictionary = GameCommand.f3_belt(
		a.x,
		a.y,
		b.x,
		b.y,
		FactoryBuild.CORNER_AUTO,
		1,
		0,
		FactoryBuild.rot_of(out.normal),
		FactoryBuild.rot_of(-inp.normal),
		0
	)
	var res: CommandResult = s.apply(cmd)
	assert_true(res.ok, res.reason)
	var net: FactoryNet = FactoryNet.build(defs.factory3, _works().map)
	var seg: FactoryNet.Segment = net.segment_from(saw, out.name)
	assert_not_null(seg)
	assert_eq(seg.to_id, store)
