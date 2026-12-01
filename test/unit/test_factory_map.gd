extends GutTest
## Teile im 2-m-Weltraster (M5.9 Teil 1, Paket A): IDs, Kollision, Gründe von can_place, Ebenen und
## Fundamente, Chunk-Index, Einstellungen, Spielstand-Rundreise, Aufräumen.

var defs: Defs
var fd: DefsFactory3.Factory3Def


func before_each() -> void:
	defs = Defs.load_file()
	fd = defs.factory3


func _map() -> FactoryMap:
	return FactoryMap.new(fd)


func _flat() -> FactoryMap.LandCtx:
	return FactoryMap.LandCtx.flat()


func _json_round(m: FactoryMap) -> FactoryMap:
	var text: String = JSON.stringify(m.to_dict())
	return FactoryMap.from_dict(JSON.parse_string(text), fd)


# --- Teil, Geometrie -------------------------------------------------------------------------


func test_part_roundtrip_and_flags() -> void:
	var p: FactoryMap.Part = FactoryMap.Part.make("sawmill", 4, -3, 0, 1, "saw", 1, 150)
	p.id = 7
	var q: FactoryMap.Part = FactoryMap.Part.from_array(p.to_array())
	assert_true(p.same_as(q))
	var c: FactoryMap.Part = p.clone()
	assert_true(c.same_as(p))
	c.rot = 2
	assert_false(c.same_as(p))
	assert_false(p.same_as(null))
	p.filters = PackedStringArray(["chips|bark", "*", ""])
	var r: FactoryMap.Part = FactoryMap.Part.from_array(
		JSON.parse_string(JSON.stringify(p.to_array()))
	)
	assert_eq(r.filters, p.filters)
	assert_eq(r.to_array().size(), 10)
	assert_null(FactoryMap.Part.from_array([1, 2]), "zu kurz")
	assert_null(FactoryMap.Part.from_array("x"))
	assert_null(FactoryMap.Part.from_array([1, "a", 0.5, 0, 0, 0, "", 1, 100]), "Bruch")
	assert_null(FactoryMap.Part.from_array([1, 5, 0, 0, 0, 0, "", 1, 100]), "Typ kein Text")
	assert_not_null(FactoryMap.Part.from_array([1, "belt", 0, 0, 0, 0, "", 1, 100]), "9 Werte")


func test_rotation_and_geometry() -> void:
	assert_eq(FactoryMap.rotate(Vector2i(0, 1), 0), Vector2i(0, 1))
	assert_eq(FactoryMap.rotate(Vector2i(0, 1), 1), Vector2i(-1, 0))
	assert_eq(FactoryMap.rotate(Vector2i(0, 1), 2), Vector2i(0, -1))
	assert_eq(FactoryMap.rotate(Vector2i(0, 1), 3), Vector2i(1, 0))
	assert_eq(FactoryMap.rotate(Vector2i(0, 1), 5), Vector2i(-1, 0), "modulo 4")
	var deb: DefsFactory3.PartDef = fd.part("debarker")
	assert_eq(FactoryMap.rotated_size(deb, 0), Vector2i(1, 2))
	assert_eq(FactoryMap.rotated_size(deb, 1), Vector2i(2, 1))
	var p: FactoryMap.Part = FactoryMap.Part.make("debarker", 3, 5, 0, 1)
	assert_eq(FactoryMap.center_m(deb, p), Vector2i(2 * 3 + 2, 2 * 5 + 1))
	assert_eq(FactoryMap.chunk_of(0, 0, 32), Vector2i(0, 0))
	assert_eq(FactoryMap.chunk_of(31, 32, 32), Vector2i(0, 1))
	assert_eq(FactoryMap.chunk_of(-1, -32, 32), Vector2i(-1, -1))
	assert_eq(FactoryMap.chunk_of(-33, 64, 32), Vector2i(-2, 2))
	assert_eq(FactoryMap.as_int(5.0), 5)
	assert_eq(FactoryMap.as_int(5.5), FactoryMap.BAD_INT)
	assert_eq(FactoryMap.as_int("5"), FactoryMap.BAD_INT)
	assert_eq(FactoryMap.as_int(1.0e12), FactoryMap.BAD_INT)


func test_cells_and_base_height() -> void:
	var m: FactoryMap = _map()
	var id: int = m.add(FactoryMap.Part.make("sawmill", 2, 3))
	var cells: Array[Vector3i] = m.cells_of(m.part(id))
	assert_eq(cells.size(), 4)
	assert_true(cells.has(Vector3i(2, 3, 0)) and cells.has(Vector3i(3, 4, 0)))
	var lift: int = m.add(FactoryMap.Part.make("belt_lift", 10, 10, 1))
	assert_eq(m.cells_of(m.part(lift)).size(), 2, "Lift belegt zwei Ebenen")
	assert_eq(m.cells_of(FactoryMap.Part.make("nope", 0, 0)).size(), 0)
	assert_eq(m.base_height_cm(m.part(lift)), 100)
	assert_eq(m.base_height_cm(m.part(id)), 0)
	var rot: int = m.add(FactoryMap.Part.make("debarker", 20, 20, 0, 1))
	assert_eq(m.cells_of(m.part(rot)).size(), 2)
	assert_true(m.cells_of(m.part(rot)).has(Vector3i(21, 20, 0)), "gedreht 2 × 1")


# --- Setzen und Entfernen --------------------------------------------------------------------


func test_add_assigns_ascending_ids_and_default_recipe() -> void:
	var m: FactoryMap = _map()
	var a: int = m.add(FactoryMap.Part.make("sawmill", 0, 0))
	var b: int = m.add(FactoryMap.Part.make("belt", 5, 5))
	assert_eq(a, 1)
	assert_eq(b, 2)
	assert_eq(m.part(a).recipe, "saw", "Standardrezept")
	assert_eq(m.part(b).recipe, "")
	assert_eq(m.next_id, 3)
	assert_eq(m.count(), 2)
	assert_eq(m.ids(), PackedInt32Array([1, 2]))
	assert_eq(m.parts_sorted().size(), 2)
	assert_eq(m.count_type("belt"), 1)
	assert_eq(m.count_group("machines"), 1)
	assert_eq(m.count_group("nodes"), 0)
	assert_eq(m.rev, 2)


func test_add_rejects_overlap_and_unknown() -> void:
	var m: FactoryMap = _map()
	assert_eq(m.add(FactoryMap.Part.make("sawmill", 0, 0)), 1)
	assert_eq(m.add(FactoryMap.Part.make("belt", 1, 1)), -1, "belegt")
	assert_eq(m.add(FactoryMap.Part.make("zauberei", 9, 9)), -1)
	assert_eq(m.add(FactoryMap.Part.make("belt", 2, 0)), 2, "daneben")
	assert_eq(m.next_id, 3, "abgelehnte brauchen keine ID")


func test_part_at_and_remove_never_reuse_ids() -> void:
	var m: FactoryMap = _map()
	var a: int = m.add(FactoryMap.Part.make("sawmill", 0, 0))
	assert_eq(m.part_at(1, 1).id, a)
	assert_null(m.part_at(2, 0))
	assert_null(m.part_at(1, 1, 1), "andere Ebene")
	var rev: int = m.rev
	assert_true(m.remove(a))
	assert_gt(m.rev, rev)
	assert_null(m.part_at(1, 1))
	assert_null(m.part(a))
	assert_false(m.remove(a))
	assert_eq(m.count(), 0)
	assert_eq(m.count_type("sawmill"), 0)
	var b: int = m.add(FactoryMap.Part.make("sawmill", 0, 0))
	assert_eq(b, 2, "ID nie wiederverwendet")


func test_clear_keeps_next_id() -> void:
	var m: FactoryMap = _map()
	m.add(FactoryMap.Part.make("belt", 0, 0))
	m.add(FactoryMap.Part.make("belt", 1, 0))
	m.clear()
	assert_eq(m.count(), 0)
	assert_eq(m.next_id, 3)
	assert_eq(m.chunk_parts(0, 0).size(), 0)


# --- can_place -------------------------------------------------------------------------------


func test_can_place_ok_and_occupied() -> void:
	var m: FactoryMap = _map()
	var land: FactoryMap.LandCtx = _flat()
	assert_eq(m.can_place(fd, FactoryMap.Part.make("sawmill", 0, 0), land), FactoryMap.OK)
	m.add(FactoryMap.Part.make("sawmill", 0, 0))
	assert_eq(m.can_place(fd, FactoryMap.Part.make("belt", 1, 1), land), FactoryMap.OCCUPIED)
	assert_eq(m.can_place(fd, FactoryMap.Part.make("belt", 2, 1), land), FactoryMap.OK)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("belt", 1, 1, 0, 0, "", 1), null),
		FactoryMap.OCCUPIED,
		"ohne Gelände"
	)


func test_can_place_no_land_and_uneven() -> void:
	var m: FactoryMap = _map()
	var land: FactoryMap.LandCtx = FactoryMap.LandCtx.new()
	land.is_clear = func(cx: int, _cz: int) -> bool: return cx != 3
	land.height = func(cx: int, cz: int) -> int: return 0 if cx < 10 else cz * 40
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("sawmill", 2, 0), land),
		FactoryMap.NO_LAND,
		"Feld 3 gesperrt"
	)
	assert_eq(m.can_place(fd, FactoryMap.Part.make("sawmill", 4, 0), land), FactoryMap.OK)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("sawmill", 10, 0), land), FactoryMap.OK, "Δ 40 cm"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("carpentry", 10, 1), land), FactoryMap.OK, "Δ 40 cm"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("storage_l", 10, 0), land),
		FactoryMap.UNEVEN,
		"Δ 120 cm"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("belt", 4000000, 0), land),
		FactoryMap.NO_LAND,
		"zu weit"
	)


func test_can_place_limit_locked_expensive() -> void:
	var m: FactoryMap = _map()
	var land: FactoryMap.LandCtx = _flat()
	land.unlocked = func(type: String, mk: int) -> bool: return type != "sorter" and mk < 3
	land.affordable = func(type: String) -> bool: return type != "chipper"
	assert_eq(m.can_place(fd, FactoryMap.Part.make("sorter", 0, 0), land), FactoryMap.LOCKED)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("belt", 0, 0, 0, 0, "", 3), land),
		FactoryMap.LOCKED,
		"Bandstufe"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("chipper", 0, 0), land), FactoryMap.TOO_EXPENSIVE
	)
	assert_eq(m.can_place(fd, FactoryMap.Part.make("belt", 0, 0, 0, 0, "", 2), land), FactoryMap.OK)
	fd.limits[DefsFactory3.LIMIT_KEYS.find("machines")] = 2
	m.add(FactoryMap.Part.make("sawmill", 0, 0))
	m.add(FactoryMap.Part.make("sawmill", 4, 0))
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("sawmill", 8, 0), _flat()),
		FactoryMap.LIMIT,
		"Gruppe machines"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("belt", 8, 0), _flat()),
		FactoryMap.OK,
		"Bänder zählen nicht dazu"
	)
	fd.limits[DefsFactory3.LIMIT_KEYS.find("parts")] = 2
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("belt", 8, 0), _flat()), FactoryMap.LIMIT, "Gesamtzahl"
	)


func test_can_place_invalid() -> void:
	var m: FactoryMap = _map()
	var land: FactoryMap.LandCtx = _flat()
	assert_eq(m.can_place(fd, FactoryMap.Part.make("zauberei", 0, 0), land), FactoryMap.INVALID)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("sawmill", 0, 0, 0, 4), land),
		FactoryMap.INVALID,
		"Drehung"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("sawmill", 0, 0, 9), land), FactoryMap.INVALID, "Ebene"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("sawmill", 0, 0, 0, 0, "chair"), land),
		FactoryMap.INVALID
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("sawmill", 0, 0, 0, 0, "", 1, 120), land),
		FactoryMap.INVALID
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("belt", 0, 0, 0, 0, "", 5), land),
		FactoryMap.INVALID,
		"Mk5"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("sawmill", 0, 0, 0, 0, "", 2), land),
		FactoryMap.INVALID
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("belt", 0, 0, 0, 0, "saw"), land), FactoryMap.INVALID
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("foundation", 1, 0, 1), land),
		FactoryMap.INVALID,
		"ungerade"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("foundation", 0, 0, 0), land),
		FactoryMap.INVALID,
		"Ebene 0"
	)
	var s: FactoryMap.Part = FactoryMap.Part.make("sorter", 0, 0)
	s.filters = PackedStringArray(["chips"])
	assert_eq(m.can_place(fd, s, land), FactoryMap.INVALID, "Filter braucht drei Einträge")
	s.filters = PackedStringArray(["chips|bark|log|planks|glue", "", ""])
	assert_eq(m.can_place(fd, s, land), FactoryMap.INVALID, "höchstens vier Güter")
	s.filters = PackedStringArray(["chips|bark", "*", "!"])
	assert_eq(m.can_place(fd, s, land), FactoryMap.OK)


# --- Ebenen und Fundamente -------------------------------------------------------------------


func test_foundations_levels() -> void:
	var m: FactoryMap = _map()
	var land: FactoryMap.LandCtx = _flat()
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("belt", 0, 0, 1), land),
		FactoryMap.NO_LAND,
		"kein Fundament"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("foundation", 0, 0, 2), land),
		FactoryMap.NO_LAND,
		"keine Ebene 1"
	)
	var f1: int = m.add(FactoryMap.Part.make("foundation", 0, 0, 1))
	assert_gt(f1, 0)
	assert_eq(m.count_group("foundations"), 1)
	assert_eq(m.floor_at(1, 1, 1).id, f1)
	assert_null(m.floor_at(1, 1, 2))
	assert_null(m.part_at(1, 1, 0), "Fundamente stehen nicht im Teile-Raster")
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("belt", 1, 1, 1), land),
		FactoryMap.OK,
		"steht auf Fundament"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("belt", 2, 0, 1), land), FactoryMap.NO_LAND, "daneben"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("belt", 1, 1, 0), land),
		FactoryMap.OCCUPIED,
		"darunter"
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("foundation", 0, 0, 1), land), FactoryMap.OCCUPIED
	)
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("foundation", 0, 0, 2), land), FactoryMap.OK, "Etage 2"
	)
	assert_false(m.has_load(f1))
	var b: int = m.add(FactoryMap.Part.make("belt", 1, 1, 1))
	assert_true(m.has_load(f1))
	m.remove(b)
	var f2: int = m.add(FactoryMap.Part.make("foundation", 0, 0, 2))
	assert_true(m.has_load(f1), "Etage darüber")
	assert_false(m.has_load(f2))
	assert_false(m.has_load(99))
	assert_false(m.has_load(m.add(FactoryMap.Part.make("belt", 9, 9))), "kein Fundament")


func test_foundation_on_ground_needs_free_clear_land() -> void:
	var m: FactoryMap = _map()
	m.add(FactoryMap.Part.make("belt", 1, 1, 0))
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("foundation", 0, 0, 1), _flat()), FactoryMap.OCCUPIED
	)
	var land: FactoryMap.LandCtx = FactoryMap.LandCtx.new()
	land.height = func(cx: int, _cz: int) -> int: return cx * 100
	assert_eq(
		m.can_place(fd, FactoryMap.Part.make("foundation", 4, 4, 1), land),
		FactoryMap.OK,
		"bis 2 m Hang"
	)
	land.height = func(cx: int, _cz: int) -> int: return cx * 300
	assert_eq(m.can_place(fd, FactoryMap.Part.make("foundation", 4, 4, 1), land), FactoryMap.UNEVEN)


# --- Chunk-Index -----------------------------------------------------------------------------


func test_chunk_index() -> void:
	var m: FactoryMap = _map()
	var a: int = m.add(FactoryMap.Part.make("sawmill", 0, 0))
	var b: int = m.add(FactoryMap.Part.make("sawmill", 31, 10))
	var c: int = m.add(FactoryMap.Part.make("belt", -1, -1))
	var d: int = m.add(FactoryMap.Part.make("belt", 40, 40))
	assert_eq(_ids_of(m.chunk_parts(0, 0)), PackedInt32Array([a, b]), "b ragt über die Kante")
	assert_eq(_ids_of(m.chunk_parts(1, 0)), PackedInt32Array([b]))
	assert_eq(_ids_of(m.chunk_parts(-1, -1)), PackedInt32Array([c]))
	assert_eq(_ids_of(m.chunk_parts(1, 1)), PackedInt32Array([d]))
	assert_eq(m.chunk_parts(5, 5).size(), 0)
	m.remove(b)
	assert_eq(_ids_of(m.chunk_parts(0, 0)), PackedInt32Array([a]))
	assert_eq(m.chunk_parts(1, 0).size(), 0)


func _ids_of(list: Array[FactoryMap.Part]) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for p: FactoryMap.Part in list:
		out.append(p.id)
	return out


# --- Einstellungen ---------------------------------------------------------------------------


func test_configure() -> void:
	var m: FactoryMap = _map()
	var saw: int = m.add(FactoryMap.Part.make("sawmill", 0, 0))
	var belt: int = m.add(FactoryMap.Part.make("belt", 8, 0))
	var sorter: int = m.add(FactoryMap.Part.make("sorter", 10, 0))
	var rev: int = m.rev
	assert_true(m.configure(fd, saw, "recipe", "saw_round"))
	assert_eq(m.part(saw).recipe, "saw_round")
	assert_gt(m.rev, rev)
	assert_false(m.configure(fd, saw, "recipe", "chair"), "falsche Maschine")
	assert_false(m.configure(fd, saw, "recipe", 5), "falscher Typ")
	assert_true(m.configure(fd, saw, "shift", 150))
	assert_false(m.configure(fd, saw, "shift", 120))
	assert_true(m.configure(fd, belt, "mk", 3))
	assert_eq(m.part(belt).mk, 3)
	assert_false(m.configure(fd, belt, "mk", 5))
	assert_false(m.configure(fd, saw, "mk", 2))
	assert_true(m.configure(fd, sorter, "filters", PackedStringArray(["log", "*", "!"])))
	assert_eq(m.part(sorter).filters.size(), 3)
	assert_false(m.configure(fd, belt, "filters", PackedStringArray(["log", "*", "!"])))
	assert_false(m.configure(fd, saw, "farbe", "rot"))
	assert_false(m.configure(fd, 99, "shift", 100))
	rev = m.rev
	assert_true(m.configure(fd, saw, "shift", 150), "gleicher Wert")
	assert_eq(m.rev, rev, "ohne Änderung bleibt rev")


# --- Spielstand ------------------------------------------------------------------------------


func _sample() -> FactoryMap:
	var m: FactoryMap = _map()
	m.add(FactoryMap.Part.make("intake", 0, 0))
	m.add(FactoryMap.Part.make("belt", 0, 2, 0, 0, "", 2))
	m.add(FactoryMap.Part.make("sawmill", 5, 5, 0, 3, "saw_round", 1, 200))
	var s: FactoryMap.Part = FactoryMap.Part.make("sorter", 9, 9)
	s.filters = PackedStringArray(["chips|bark", "*", ""])
	m.add(s)
	m.add(FactoryMap.Part.make("foundation", 20, 20, 1))
	m.add(FactoryMap.Part.make("belt", 21, 21, 1))
	m.remove(2)
	return m


func test_json_roundtrip_identical_string() -> void:
	var m: FactoryMap = _sample()
	var text: String = JSON.stringify(m.to_dict())
	var back: FactoryMap = FactoryMap.from_dict(JSON.parse_string(text), fd)
	assert_eq(JSON.stringify(back.to_dict()), text)
	assert_eq(back.dropped.size(), 0)
	assert_eq(back.next_id, m.next_id)
	assert_eq(back.rev, m.rev)
	assert_eq(back.count(), m.count())
	assert_eq(back.part(4).filters, PackedStringArray(["chips|bark", "*", ""]))
	assert_eq(back.part_at(21, 21, 1).type, "belt")
	var again: FactoryMap = FactoryMap.from_dict(JSON.parse_string(text), fd)
	assert_eq(JSON.stringify(again.to_dict()), text, "wiederholbar")


func test_from_dict_is_tolerant() -> void:
	assert_eq(FactoryMap.from_dict(null, fd).count(), 0)
	assert_eq(FactoryMap.from_dict("quatsch", fd).count(), 0)
	assert_eq(FactoryMap.from_dict({"parts": 5}, fd).count(), 0)
	var rows: Array = [
		[1, "belt", 0, 0, 0, 0, "", 1, 100, ""],
		[1, "belt", 5, 5, 0, 0, "", 1, 100, ""],
		"kaputt",
		[0, "belt", 7, 7, 0, 0, "", 1, 100, ""],
		[9, "belt", 3.0, 0, 0, 0, "", 1, 100],
	]
	var m: FactoryMap = FactoryMap.from_dict({"next_id": 2, "rev": 4, "parts": rows}, fd)
	assert_eq(m.ids(), PackedInt32Array([1, 9]), "doppelte und kaputte Zeilen entfallen")
	assert_eq(m.next_id, 10, "über der größten ID")
	assert_eq(m.rev, 4)


func test_sanitize_drops_invalid_and_overlapping() -> void:
	var rows: Array = [
		[1, "sawmill", 0, 0, 0, 0, "saw", 1, 100, ""],
		[2, "belt", 1, 1, 0, 0, "", 1, 100, ""],
		[3, "zauberei", 5, 5, 0, 0, "", 1, 100, ""],
		[4, "sawmill", 10, 0, 0, 0, "chair", 1, 100, ""],
		[5, "belt", 12, 12, 0, 7, "", 1, 100, ""],
		[6, "belt", 14, 14, 0, 0, "", 9, 100, ""],
		[7, "foundation", 3, 0, 1, 0, "", 1, 100, ""],
		[8, "belt", 30, 30, 0, 0, "", 1, 100, ""],
	]
	var m: FactoryMap = FactoryMap.from_dict({"parts": rows}, fd)
	assert_eq(m.ids(), PackedInt32Array([1, 8]))
	assert_eq(m.dropped.size(), 6)
	assert_eq(m.dropped[0].id, 2, "Überlappung: kleinere ID bleibt")
	assert_eq(m.sanitize(fd), 0, "zweiter Lauf räumt nichts mehr")
	assert_eq(m.dropped.size(), 0)


func test_sanitize_enforces_limits() -> void:
	fd.limits[DefsFactory3.LIMIT_KEYS.find("parts")] = 3
	var m: FactoryMap = _map()
	for i: int in 5:
		m.add(FactoryMap.Part.make("belt", i * 3, 0))
	assert_eq(m.count(), 5, "add prüft keine Grenzen")
	assert_eq(m.sanitize(fd), 2)
	assert_eq(m.ids(), PackedInt32Array([1, 2, 3]))
	assert_eq(m.dropped[0].id, 4)


func test_determinism_same_inputs_same_state() -> void:
	var a: FactoryMap = _sample()
	var b: FactoryMap = _sample()
	assert_eq(JSON.stringify(a.to_dict()), JSON.stringify(b.to_dict()))
	assert_eq(JSON.stringify(_json_round(a).to_dict()), JSON.stringify(a.to_dict()))


# --- LandCtx ---------------------------------------------------------------------------------


func test_land_ctx_defaults_and_callables() -> void:
	var c: FactoryMap.LandCtx = FactoryMap.LandCtx.new()
	assert_true(c.clear_at(1, 2))
	assert_eq(c.height_at(1, 2), 0)
	assert_true(c.is_unlocked("belt", 1))
	assert_true(c.can_afford("belt"))
	var f: FactoryMap.LandCtx = FactoryMap.LandCtx.flat(250)
	assert_true(f.clear_at(5, 5))
	assert_eq(f.height_at(5, 5), 250)
	f.is_clear = func(cx: int, _cz: int) -> bool: return cx > 0
	assert_false(f.clear_at(0, 0))
	f.unlocked = func(_t: String, mk: int) -> bool: return mk == 1
	assert_false(f.is_unlocked("belt", 2))
	f.affordable = func(t: String) -> bool: return t == "belt"
	assert_false(f.can_afford("sawmill"))
