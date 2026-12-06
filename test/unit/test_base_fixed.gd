extends GutTest
## Fester Schacht im Startraum (Paket B8, [BaseFixed]): Teil steht von Anfang an auf seinem festen
## Rechteck, lässt sich nicht abreißen, übersteht Speichern/Laden und fehlt ohne Raumzwang.

const OpenDefs := preload("res://test/helpers/open_defs.gd")

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session(d: Defs = null) -> GameSession:
	var use: Defs = d if d != null else defs
	var st: GameState = GameState.new_game(use)
	return GameSession.new(use, st, 3)


func _chute_ids(s: GameSession) -> Array[int]:
	var ids: Array[int] = []
	for p: FactoryMap.Part in s.state.works.map.parts_sorted():
		if p.type == BaseFixed.CHUTE:
			ids.append(p.id)
	return ids


func test_chute_stands_from_the_start_on_its_fixed_rect() -> void:
	var s: GameSession = _session()
	var ids: Array[int] = _chute_ids(s)
	assert_eq(ids.size(), 1, "genau ein Schacht")
	var part: FactoryMap.Part = s.state.works.map.part(ids[0])
	var r: Rect2i = BaseFixed.fixed_rect(defs.base, BaseFixed.CHUTE)
	assert_true(r.has_area())
	assert_eq(Vector2i(part.cx, part.cz), r.position)
	assert_eq(BaseFixed.chute_cell(defs), r.position)
	assert_true(s.state.works.map.fixed_ids.has(part.id))


func test_chute_cannot_be_removed() -> void:
	var s: GameSession = _session()
	var id: int = _chute_ids(s)[0]
	var res: CommandResult = s.apply(GameCommand.f3_remove(id))
	assert_false(res.ok)
	assert_eq(res.reason, BaseFixed.FIXED)
	assert_eq(_chute_ids(s).size(), 1, "Schacht bleibt")


func test_chute_survives_save_and_load_once() -> void:
	var s: GameSession = _session()
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.state.to_dict())) as Dictionary
	var back: GameSession = GameSession.new(defs, GameState.from_dict(d), 3)
	assert_eq(_chute_ids(back).size(), 1, "kein zweiter Schacht nach dem Laden")
	var id: int = _chute_ids(back)[0]
	assert_true(back.state.works.map.fixed_ids.has(id), "wieder als fest gemerkt")


func test_no_chute_without_room_rule() -> void:
	var open: Defs = OpenDefs.load_open()
	var s: GameSession = _session(open)
	assert_true(s.state.works == null or _chute_ids(s).is_empty())
