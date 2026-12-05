extends GutTest
## Bänder Klick → Klick mit Kurve am Bandende, Zusammenführung bei seitlichem Auftreffen und
## Verteiler beim seitlichen Start (Fabrik-Umbau Paket A, `docs/PLAN_FABRIK_UMBAU.md` 2.1/2.4):
## [BuildBeltLink] und der Weg über [BuildTool]. Alles mit den vorhandenen Befehlen in einer
## Undo-Gruppe.

const OpenDefs := preload("res://test/helpers/open_defs.gd")
const T0: float = 1_795_000_000.0
## Feld im Betriebsgelände (immer Bauland).
const CX: int = 60
const CZ: int = -38

var defs: Defs
var s: GameSession
var tool: BuildTool


func before_all() -> void:
	defs = OpenDefs.load_open()


func before_each() -> void:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	st.refinement_level = 1
	st.last_saved_unix = T0
	s = GameSession.new(defs, st, 5)
	tool = BuildTool.new()
	tool.setup(s, func(cmd: Dictionary) -> CommandResult: return s.apply(cmd))
	assert_true(tool.select_type("belt"))


func _works() -> FactoryWorks:
	return FactoryWorks.ensure(defs, s.state)


func _net() -> FactoryNet:
	return FactoryNet.build(defs.factory3, _works().map)


## Klick auf das Feld: der erste setzt den Anfang, der zweite das Ende.
func _click(cx: int, cz: int) -> CommandResult:
	tool.set_aim(cx, cz)
	tool.refresh()
	var res: CommandResult = tool.press()
	if res == null:
		tool.release()
	return res


## Band von [param a] nach [param b] per Klick → Klick.
func _belt(a: Vector2i, b: Vector2i) -> CommandResult:
	assert_null(_click(a.x, a.y), "Anfang setzt noch nichts")
	return _click(b.x, b.y)


func _place(type: String, cx: int, cz: int, rot: int = 0) -> int:
	var why: Array[String] = []
	var id: int = FactoryChain.place(s, type, cx, cz, rot, "", why)
	assert_gt(id, 0, "%s: %s" % [type, why])
	return id


func _count(type: String) -> int:
	return _works().map.count_type(type)


func _belt_like() -> int:
	return _count("belt") + _count("belt_curve_l") + _count("belt_curve_r")


# --- (a) Port → Port -------------------------------------------------------------------------


func test_intake_output_to_sawmill_input_with_two_clicks_is_one_connected_segment() -> void:
	var store: int = _place("storage_s", CX, CZ)
	var saw: int = _place("sawmill", CX, CZ + 10)
	_pick_preview_check(Vector2i(CX, CZ))
	var res: CommandResult = _belt(Vector2i(CX, CZ), Vector2i(CX, CZ + 10))
	assert_true(res.ok, res.reason)
	assert_eq(_belt_like(), 8, "ein Band von Port zu Port")
	var seg: FactoryNet.Segment = _net().segment_from(store, "out_main")
	assert_not_null(seg, "Lager-Ausgang hat ein Segment")
	assert_eq(seg.to_id, saw, "verbunden mit dem Sägewerk")
	assert_eq(seg.to_port, "in")
	assert_eq(tool.undo_groups, [1] as Array[int], "ein Befehl, eine Gruppe")


func _pick_preview_check(cell: Vector2i) -> void:
	tool.set_aim(cell.x, cell.y)
	var pv: BuildPreview.Result = tool.refresh()
	assert_eq(pv.kind, BuildPreview.KIND_BELT_START, "vor dem Klick: Band ab hier")
	assert_true(pv.ok, pv.reason)


# --- (b) Bandende → Kurve ---------------------------------------------------------------------


func test_continuing_at_an_open_belt_end_makes_a_curve_not_a_stub() -> void:
	assert_true(_belt(Vector2i(CX, CZ), Vector2i(CX + 4, CZ)).ok)
	assert_eq(_belt_like(), 5)
	var res: CommandResult = _belt(Vector2i(CX + 4, CZ), Vector2i(CX + 4, CZ + 4))
	assert_true(res.ok, res.reason)
	var end: FactoryMap.Part = _works().map.part_at(CX + 4, CZ)
	assert_true(end.type.begins_with("belt_curve"), "das Endstück wurde zur Kurve: %s" % end.type)
	assert_eq(_belt_like(), 9, "5 + 4 neue Felder, das Endstück wurde ersetzt (kein Stummel)")
	var first: FactoryMap.Part = _works().map.part_at(CX, CZ)
	var seg: FactoryNet.Segment = _net().segment_of_belt(first.id)
	assert_not_null(seg)
	assert_eq(seg.belts.size(), 9, "ein einziges Segment über die Ecke")
	var last_group: int = tool.undo_groups.back()
	assert_eq(last_group, 2, "Abriss des Endstücks + neues Band = eine Gruppe")
	assert_true(tool.undo().ok)
	assert_eq(_belt_like(), 5, "ein Undo stellt das alte Endstück wieder her")
	assert_eq(_works().map.part_at(CX + 4, CZ).type, "belt")


func test_curve_at_the_end_keeps_the_full_refund_net_price_zero_for_the_replaced_piece() -> void:
	assert_true(_belt(Vector2i(CX, CZ), Vector2i(CX + 4, CZ)).ok)
	var money: float = s.state.capital
	tool.set_aim(CX + 4, CZ)
	assert_null(tool.press())
	tool.release()
	tool.set_aim(CX + 4, CZ + 4)
	var pv: BuildPreview.Result = tool.refresh()
	assert_true(pv.ok, pv.reason)
	assert_gt(pv.refund, 0.0, "das ersetzte Endstück wird erstattet")
	assert_true(pv.notes.has(BuildBeltLink.NOTE_CONTINUE))
	assert_eq(pv.removed.size(), 1)
	assert_true(tool.press().ok)
	assert_almost_eq(money - s.state.capital, pv.price, 1e-6, "Vorschau = bezahlter Netto-Preis")


# --- Anfang aus einem Bandstück: Verteiler, Ende auf einen Bandanfang: anschließen ------------


func test_joining_two_open_belts_makes_one_segment() -> void:
	assert_true(_belt(Vector2i(CX, CZ), Vector2i(CX + 4, CZ)).ok)
	assert_true(_belt(Vector2i(CX + 8, CZ), Vector2i(CX + 12, CZ)).ok)
	var res: CommandResult = _belt(Vector2i(CX + 4, CZ), Vector2i(CX + 8, CZ))
	assert_true(res.ok, res.reason)
	assert_eq(_belt_like(), 13, "alle 13 Felder belegt, nichts doppelt")
	var first: FactoryMap.Part = _works().map.part_at(CX, CZ)
	assert_eq(_net().segment_of_belt(first.id).belts.size(), 13, "ein Segment")


func test_side_start_installs_a_splitter() -> void:
	assert_true(_belt(Vector2i(CX, CZ), Vector2i(CX + 6, CZ)).ok)
	tool.set_aim(CX + 3, CZ)
	assert_true(tool.refresh().ok, "gerades Band: Anfang möglich (Verteiler)")
	var res: CommandResult = _belt(Vector2i(CX + 3, CZ), Vector2i(CX + 3, CZ + 5))
	assert_true(res.ok, res.reason)
	assert_eq(_count("splitter"), 1, "Verteiler eingesetzt")
	var sp: FactoryMap.Part = _works().map.part_at(CX + 3, CZ)
	assert_eq(sp.type, "splitter")
	var net: FactoryNet = _net()
	var side: bool = (
		net.segment_from(sp.id, "out_side") != null or net.segment_from(sp.id, "out_left") != null
	)
	assert_true(side, "ein Seitenausgang führt ins neue Band")
	assert_not_null(net.segment_from(sp.id, "out_main"), "der alte Lauf geht weiter")
	assert_true(tool.undo().ok)
	assert_eq(_count("splitter"), 0)
	assert_eq(_belt_like(), 7)


# --- (c) Seite → Zusammenführung -------------------------------------------------------------


func test_side_hit_on_a_straight_belt_installs_a_merger_with_one_undo_group() -> void:
	assert_true(_belt(Vector2i(CX, CZ), Vector2i(CX + 6, CZ)).ok)
	var groups: int = tool.undo_groups.size()
	var res: CommandResult = _belt(Vector2i(CX + 3, CZ + 6), Vector2i(CX + 3, CZ))
	assert_true(res.ok, res.reason)
	assert_eq(_count("merger"), 1, "Zusammenführung eingesetzt")
	var m: FactoryMap.Part = _works().map.part_at(CX + 3, CZ)
	assert_eq(m.type, "merger")
	var net: FactoryNet = _net()
	var side: bool = (
		net.segment_into(m.id, "in_side") != null or net.segment_into(m.id, "in_left") != null
	)
	assert_true(side, "das neue Band endet am Seiteneingang")
	assert_not_null(net.segment_into(m.id, "in"), "der alte Lauf kommt hinten an")
	assert_not_null(net.segment_from(m.id, "out_main"), "und geht vorn weiter")
	assert_eq(tool.undo_groups.size(), groups + 1, "eine Aktion, eine Gruppe")
	assert_true(tool.undo().ok)
	assert_eq(_count("merger"), 0, "ein Strg+Z nimmt alles zurück")
	assert_eq(_belt_like(), 7, "das gerade Band ist wieder ganz")


# --- (d) gesperrt ---------------------------------------------------------------------------


func test_locked_merger_gives_locked_with_the_unlocking_node() -> void:
	assert_true(_belt(Vector2i(CX, CZ), Vector2i(CX + 6, CZ)).ok)
	var def: DefsFactory3.PartDef = defs.factory3.part("merger")
	var old: String = def.unlock
	def.unlock = "sorter"
	assert_null(_click(CX + 3, CZ + 6))
	tool.set_aim(CX + 3, CZ)
	var pv: BuildPreview.Result = tool.refresh()
	assert_false(pv.ok)
	assert_eq(pv.reason, FactoryMap.LOCKED, "kein „Crossing not permitted“")
	assert_eq(pv.unlock_id, "sorter")
	var before: int = _works().map.count()
	var res: CommandResult = tool.press()
	def.unlock = old
	assert_false(res.ok)
	assert_eq(res.reason, FactoryMap.LOCKED)
	assert_eq(tool.last_unlock, "sorter", "der Hinweis nennt den Knoten")
	assert_eq(_works().map.count(), before, "nichts verändert")


func test_a_part_without_a_free_port_cannot_start_a_belt() -> void:
	var store: int = _place("storage_s", CX, CZ)
	var part: FactoryMap.Part = _works().map.part(store)
	assert_true(BuildBeltLink.can_start(defs.factory3, _works().map, part))
	for port: FactoryNet.Port in FactoryNet.ports_of(defs.factory3, part):
		if not port.is_input:
			var out: Vector2i = FactoryBuild.outside_cell(port)
			assert_gt(_works().map.add(FactoryMap.Part.make("belt", out.x, out.y)), 0)
	assert_false(BuildBeltLink.can_start(defs.factory3, _works().map, part))
	assert_true(BuildBeltLink.can_start(defs.factory3, _works().map, null), "freies Feld geht")


func test_open_end_and_start_detection() -> void:
	assert_true(_belt(Vector2i(CX, CZ), Vector2i(CX + 2, CZ)).ok)
	var map: FactoryMap = _works().map
	var first: FactoryMap.Part = map.part_at(CX, CZ)
	var mid: FactoryMap.Part = map.part_at(CX + 1, CZ)
	var last: FactoryMap.Part = map.part_at(CX + 2, CZ)
	assert_true(BuildBeltLink.is_open_start(map, first))
	assert_false(BuildBeltLink.is_open_end(map, first))
	assert_false(BuildBeltLink.is_open_start(map, mid))
	assert_false(BuildBeltLink.is_open_end(map, mid))
	assert_true(BuildBeltLink.is_open_end(map, last))
	assert_eq(BuildBeltLink.out_dir(last), BuildBeltLink.in_dir(last), "gerade: gleiche Richtung")
	assert_null(
		BuildBeltLink.plan(
			s, _works(), Vector3i(CX, CZ + 5, 0), Vector3i(CX + 8, CZ + 5, 0), 0, 0, -1, -1
		),
		"kein Bandstück an Anfang oder Ende: Standardweg"
	)


func test_belt_start_preview_directly_and_flat_belt_check() -> void:
	var pv: BuildPreview.Result = BuildPreview.belt_start(s, _works(), Vector3i(CX, CZ, 0), 0, 0)
	assert_eq(pv.kind, BuildPreview.KIND_BELT_START)
	assert_true(pv.ok, pv.reason)
	assert_true(pv.commands.is_empty(), "der erste Klick sendet nichts")
	assert_true(_belt(Vector2i(CX, CZ), Vector2i(CX + 2, CZ)).ok)
	var first: FactoryMap.Part = _works().map.part_at(CX, CZ)
	assert_true(BuildBeltLink.is_flat_belt(first))
	assert_false(BuildBeltLink.is_flat_belt(null))
	var on_belt: BuildPreview.Result = BuildPreview.belt_start(
		s, _works(), Vector3i(CX + 2, CZ, 0), 0, 0
	)
	assert_true(on_belt.ok, "offenes Bandende: Anfang möglich")
