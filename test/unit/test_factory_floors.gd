extends GutTest
## Fundamente, Etagen, Planieren (M5.11 Teil 3): Regeln für Rampe, Treppe, Etagentreppe und
## Geländer, begehbare Flächen ([FactoryFloors]), planierte Flächen ([FactoryPads]), geräumte
## Flächen ([FactoryClearing]), die Befehle `terrain_level` und `terrain_clear`, Spielstand.

const T0: float = 1_795_000_000.0
const CX: int = 60
const CZ: int = -38

var defs: Defs
var fd: DefsFactory3.Factory3Def


func before_all() -> void:
	defs = Defs.load_file()
	fd = defs.factory3


func _flat() -> FactoryMap.LandCtx:
	return FactoryMap.LandCtx.flat()


func _part(type: String, cx: int, cz: int, lvl: int = 0, rot: int = 0) -> FactoryMap.Part:
	return FactoryMap.Part.make(type, cx, cz, lvl, rot)


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	st.refinement_level = 1
	st.last_saved_unix = T0
	return GameSession.new(defs, st, 5)


func _flat_ground(_x: float, _z: float) -> float:
	return 0.0


# --- Regeln ----------------------------------------------------------------------------------


func test_data_is_valid() -> void:
	assert_true(defs.is_valid(), str(defs.errors))
	for id: String in ["ramp", "stairs", "stairs_tall", "railing"]:
		assert_eq(fd.part(id).kind, DefsFactory3.KIND_PIECE, id)
		assert_true(DefsFactory3.PIECES.has(fd.part(id).piece), id)
	assert_eq(fd.part("stairs_tall").levels, 2)
	assert_eq(fd.part("railing").size, Vector2i(2, 1))
	assert_eq(fd.level_height_cm(2) - fd.level_height_cm(1), 500, "Etage 5 m")


func test_ramp_and_stairs_only_on_ground() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	assert_eq(m.can_place(fd, _part("ramp", 0, 0), _flat()), FactoryMap.OK)
	assert_eq(m.can_place(fd, _part("stairs", 0, 0), _flat()), FactoryMap.OK)
	assert_eq(m.can_place(fd, _part("ramp", 0, 0, 1), _flat()), FactoryMap.INVALID)
	assert_gt(m.add(_part("ramp", 0, 0)), 0)
	assert_eq(m.can_place(fd, _part("stairs", 0, 0), _flat()), FactoryMap.OCCUPIED)
	# Ein Fundament der Ebene 1 darf nicht auf die Rampe.
	assert_eq(m.can_place(fd, _part("foundation", 0, 0, 1), _flat()), FactoryMap.OCCUPIED)


func test_tall_stairs_need_floor_and_leave_a_hole() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	assert_eq(m.can_place(fd, _part("stairs_tall", 0, 0, 1), _flat()), FactoryMap.NO_LAND)
	assert_gt(m.add(_part("foundation", 0, 0, 1)), 0)
	assert_gt(m.add(_part("foundation", 0, 4, 1)), 0)
	assert_eq(m.can_place(fd, _part("stairs_tall", 0, 0, 1), _flat()), FactoryMap.OK)
	assert_eq(m.can_place(fd, _part("stairs_tall", 1, 0, 1), _flat()), FactoryMap.INVALID, "gerade")
	assert_eq(m.can_place(fd, _part("stairs_tall", 0, 0, 4), _flat()), FactoryMap.INVALID, "Dach")
	var id: int = m.add(_part("stairs_tall", 0, 0, 1))
	assert_gt(id, 0)
	# Treppenloch: darüber kein Fundament, daneben schon.
	assert_eq(m.can_place(fd, _part("foundation", 0, 0, 2), _flat()), FactoryMap.OCCUPIED)
	assert_eq(m.can_place(fd, _part("foundation", 0, 4, 2), _flat()), FactoryMap.OK)
	assert_true(m.has_load(m.floor_at(0, 0, 1).id), "Treppe belastet die Platte")
	assert_true(m.remove(id))
	assert_eq(m.can_place(fd, _part("foundation", 0, 0, 2), _flat()), FactoryMap.OK)


func test_railing_sits_on_foundation_edges() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	assert_eq(m.can_place(fd, _part("railing", 0, 1, 1, 0), _flat()), FactoryMap.NO_LAND, "leer")
	var f: int = m.add(_part("foundation", 0, 0, 1))
	# Vorderkante (Drehung 0): Streifen in der oberen Zellreihe; falsche Lage ist ungültig.
	assert_eq(m.can_place(fd, _part("railing", 0, 1, 1, 0), _flat()), FactoryMap.OK)
	assert_eq(m.can_place(fd, _part("railing", 0, 0, 1, 0), _flat()), FactoryMap.INVALID)
	for r: int in 4:
		var cx: int = 1 if r == 3 else 0
		var cz: int = 1 if r == 0 else 0
		assert_eq(
			m.can_place(fd, _part("railing", cx, cz, 1, r), _flat()), FactoryMap.OK, "r%d" % r
		)
	var rid: int = m.add(_part("railing", 0, 1, 1, 0))
	assert_gt(rid, 0)
	assert_eq(m.can_place(fd, _part("railing", 0, 1, 1, 0), _flat()), FactoryMap.OCCUPIED)
	assert_eq(m.edge_count(), 1)
	# Das Geländer blockiert keine Zelle, belastet aber die Platte (Abriss nur leer).
	assert_null(m.part_at(0, 1, 1))
	assert_true(m.has_load(f))
	assert_true(m.remove(rid))
	assert_false(m.has_load(f))
	assert_eq(m.edge_count(), 0)


func test_pieces_roundtrip_through_save() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	m.add(_part("foundation", 0, 0, 1))
	m.add(_part("railing", 0, 1, 1, 0))
	m.add(_part("stairs_tall", 0, 0, 1))
	m.add(_part("ramp", 4, 0))
	var back: FactoryMap = FactoryMap.from_dict(JSON.parse_string(JSON.stringify(m.to_dict())), fd)
	assert_eq(back.dropped.size(), 0)
	assert_eq(back.count(), 4)
	assert_eq(back.edge_count(), 1)


# --- Begehbare Flächen -----------------------------------------------------------------------


func _floors(m: FactoryMap, pads: FactoryPads = null) -> FactoryFloors.Result:
	return FactoryFloors.build(fd, m, pads, Callable(self, "_flat_ground"))


func _top(res: FactoryFloors.Result, x: float, z: float) -> float:
	return WallBoxes.support(res.floors, Vector2(x, z), 0.05, 100.0)


func test_foundation_and_ramp_surfaces() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	m.add(_part("foundation", 0, 0, 1))
	m.add(_part("ramp", 2, 0, 0, 0))
	var res: FactoryFloors.Result = _floors(m)
	# Fundament: Mitte (x 2, z −2 im Weltrahmen), Oberkante 1 m.
	assert_almost_eq(_top(res, 2.0, -2.0), 1.0, 1e-4)
	assert_eq(_top(res, -3.0, -2.0), -INF, "daneben nichts")
	# Rampe davor (Feld 2 … 3, Front −z): hohe Kante vorn, niedrige hinten; Front zeigt nach −z.
	var rc: Vector2 = Vector2(6.0, -2.0)
	assert_almost_eq(_top(res, rc.x, rc.y - 1.9), 0.975, 1e-3, "vorn hoch")
	assert_almost_eq(_top(res, rc.x, rc.y + 1.9), 0.025, 1e-3, "hinten tief")
	assert_almost_eq(_top(res, rc.x, rc.y), 0.5, 1e-3, "Mitte")


func test_ramp_rotation_follows_front() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	m.add(_part("ramp", 0, 0, 0, 1))
	var res: FactoryFloors.Result = _floors(m)
	# Drehung 1: Front −x im Kartenrahmen = −x in der Welt; Mitte (2, −2).
	assert_gt(_top(res, 0.1, -2.0), _top(res, 3.9, -2.0), "hoch bei kleinem x")
	assert_almost_eq(_top(res, 0.1, -2.0), 0.975, 1e-3)


func test_stairs_half_run_in_front() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	m.add(_part("stairs", 0, 0, 0, 0))
	var res: FactoryFloors.Result = _floors(m)
	# Lauf in der vorderen Hälfte (z −4 … −2), hinten frei.
	assert_almost_eq(_top(res, 2.0, -3.9), 0.95, 1e-3)
	assert_almost_eq(_top(res, 2.0, -2.1), 0.05, 1e-3)
	assert_eq(_top(res, 2.0, -0.5), -INF, "hintere Hälfte ohne Fläche")


func test_tall_stairs_reach_the_next_floor() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	m.add(_part("foundation", 0, 0, 1))
	m.add(_part("stairs_tall", 0, 0, 1))
	var res: FactoryFloors.Result = _floors(m)
	var foot: float = 1.0
	# Lauf links (Welt x 0 … 2): vorn unten, zum Podest 2,5 m höher.
	assert_almost_eq(_top(res, 1.0, -3.9), foot + 0.07, 0.08, "Einstieg vorn links")
	assert_almost_eq(_top(res, 1.0, -0.5), foot + 2.5 * (3.5 / 3.6), 0.08, "Lauf links hinten")
	assert_almost_eq(_top(res, 2.0, 0.0 - 0.1), foot + 2.5, 0.2, "Podest")
	# Lauf rechts (Welt x 2 … 4) endet vorn bündig mit der nächsten Ebene (+5 m).
	assert_almost_eq(_top(res, 3.0, -3.95), foot + 5.0, 0.1, "Ausstieg vorn rechts")
	assert_gt(_top(res, 3.0, -3.0), _top(res, 3.0, -1.0), "rechter Lauf fällt nach hinten")


func test_railing_is_a_bounded_wall() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	m.add(_part("foundation", 0, 0, 1))
	m.add(_part("railing", 0, 1, 1, 0))
	var res: FactoryFloors.Result = _floors(m)
	assert_eq(WallBoxes.count(res.walls), 1)
	assert_true(WallBoxes.is_bounded(res.walls, 0))
	var o: int = 6
	assert_almost_eq(res.walls[o], 1.0, 1e-4, "Unterkante auf der Platte")
	assert_almost_eq(res.walls[o + 1], 1.0 + FactoryFloors.RAIL_H, 1e-4)
	# Kante der Vorderseite (+y der Karte = −z der Welt): bei z = −4.
	assert_almost_eq(res.walls[1], -4.0, 1e-4)


func test_pad_is_walkable_with_a_skirt() -> void:
	var pads: FactoryPads = FactoryPads.new()
	pads.add(0, 0, 1, 1, 150)
	var res: FactoryFloors.Result = _floors(FactoryMap.new(fd), pads)
	assert_almost_eq(_top(res, 2.0, -2.0), 1.5, 1e-4)
	var edge: float = _top(res, -1.0, -2.0)
	assert_lt(edge, 1.5, "Böschung fällt nach außen")
	assert_gt(edge, 0.0)
	assert_eq(FactoryFloors.ground_at(pads, Callable(self, "_flat_ground"), 2.0, -2.0), 1.5)
	assert_eq(FactoryFloors.ground_at(pads, Callable(self, "_flat_ground"), 9.0, -2.0), 0.0)


# --- Planieren und Räumen --------------------------------------------------------------------


func test_pads_and_clearing_roundtrip() -> void:
	var pads: FactoryPads = FactoryPads.new()
	assert_true(pads.add(3, 1, 1, 0, 120))
	assert_eq(pads.rows[0], PackedInt32Array([1, 0, 3, 1, 120]), "Ecken sortiert")
	assert_eq(pads.height_cm(2, 1), 120)
	assert_eq(pads.height_cm(4, 1), FactoryPads.NONE)
	pads.add(2, 1, 2, 1, 200)
	assert_eq(pads.height_cm(2, 1), 200, "spätere Fläche überdeckt")
	var back: FactoryPads = FactoryPads.from_array(
		JSON.parse_string(JSON.stringify(pads.to_array()))
	)
	assert_eq(back.rows, pads.rows)
	assert_eq(FactoryPads.from_array([[1, 2], "x", [0, 0, -1, 0, 5]]).count(), 0, "kaputt")
	var c: FactoryClearing = FactoryClearing.new()
	c.add(5, 5, 3, 4)
	assert_true(c.has_cell(4, 4))
	assert_false(c.has_cell(6, 4))
	var cb: FactoryClearing = FactoryClearing.from_array(
		JSON.parse_string(JSON.stringify(c.to_array()))
	)
	assert_eq(cb.rows, c.rows)


func test_clearing_covers_parts_and_cleared_cells() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	var c: FactoryClearing = FactoryClearing.new()
	assert_false(c.covers_cell(m, 0, 0))
	m.add(_part("belt", 0, 0))
	m.add(_part("foundation", 4, 4, 1))
	assert_true(c.covers_cell(m, 0, 0), "unter dem Band")
	assert_true(c.covers_cell(m, 5, 5), "unter dem Fundament")
	c.add(10, 10, 11, 11)
	assert_true(c.covers_world(m, 21.0, -21.0), "Feld (10, 10): Welt-z = −y")
	var snap: Dictionary = c.make_snapshot(m)
	assert_true(snap.has(Vector2i(0, 0)))
	assert_true(snap.has(Vector2i(11, 11)))
	assert_false(snap.has(Vector2i(20, 20)))


func test_terrain_level_command() -> void:
	var s: GameSession = _session()
	assert_eq(
		s.apply(GameCommand.terrain_level(CX, CZ, CX + 3, CZ + 3, 500)).reason, FactoryMap.LOCKED
	)
	assert_true(s.apply(GameCommand.buy_node("foundations")).ok)
	var w: FactoryWorks = FactoryWorks.ensure(defs, s.state)
	var top: int = FactoryPadCmds.target_cm(s, w, CX, CZ, CX + 3, CZ + 3)
	var cap: float = s.state.capital
	var low: CommandResult = s.apply(GameCommand.terrain_level(CX, CZ, CX + 3, CZ + 3, top - 20))
	assert_eq(low.reason, FactoryMap.UNEVEN, "nie unter dem Gelände")
	var big: CommandResult = s.apply(GameCommand.terrain_level(CX, CZ, CX + 40, CZ, top))
	assert_eq(big.reason, FactoryPads.TOO_BIG)
	var res: CommandResult = s.apply(GameCommand.terrain_level(CX, CZ, CX + 3, CZ + 3, top + 30))
	assert_true(res.ok, str(res.reason))
	assert_almost_eq(cap - s.state.capital, 16.0 * fd.level_cost, 1e-9, "Preis je Feld")
	assert_eq(w.pads.count(), 1)
	assert_eq(w.clearing.count(), 1, "Planieren räumt auch")
	assert_eq(
		FactoryLand.height_cm(Terrain.shared(s.state.world_seed), w, CX + 1, CZ + 1), top + 30
	)
	# Auf der Fläche steht alles eben; belegte Felder lassen sich nicht planieren.
	assert_true(s.apply(GameCommand.f3_place("foundation", CX, CZ, 0, "", 1, 1)).ok)
	assert_eq(
		s.apply(GameCommand.terrain_level(CX, CZ, CX + 1, CZ + 1, top + 30)).reason,
		FactoryMap.OCCUPIED
	)
	# Spielstand: Fläche und geräumte Rechtecke überleben die Rundreise.
	var back: FactoryWorks = FactoryWorks.from_block(
		fd, JSON.parse_string(JSON.stringify(w.to_block()))
	)
	assert_eq(back.pads.rows, w.pads.rows)
	assert_eq(back.clearing.rows, w.clearing.rows)


func test_terrain_clear_command() -> void:
	var s: GameSession = _session()
	assert_eq(s.apply(GameCommand.terrain_clear(CX, CZ, CX + 1, CZ + 1)).reason, FactoryMap.LOCKED)
	assert_true(s.apply(GameCommand.buy_node("foundations")).ok)
	var w: FactoryWorks = FactoryWorks.ensure(defs, s.state)
	var cap: float = s.state.capital
	var res: CommandResult = s.apply(GameCommand.terrain_clear(CX, CZ, CX + 2, CZ + 1))
	assert_true(res.ok, str(res.reason))
	assert_almost_eq(cap - s.state.capital, 6.0 * fd.clear_cost, 1e-9)
	assert_true(w.clearing.has_cell(CX + 2, CZ + 1))
	assert_eq(s.apply(GameCommand.terrain_clear(CX, CZ, CX + 40, CZ)).reason, FactoryPads.TOO_BIG)
	var poor: GameSession = _session()
	assert_true(poor.apply(GameCommand.buy_node("foundations")).ok)
	poor.state.capital = 0.0
	assert_eq(
		poor.apply(GameCommand.terrain_clear(CX, CZ, CX + 1, CZ + 1)).reason,
		FactoryMap.TOO_EXPENSIVE
	)


func test_palette_lists_pieces_and_ground_tools() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.buy_node("foundations")).ok)
	var w: FactoryWorks = FactoryWorks.ensure(defs, s.state)
	var list: Array[BuildPalette.Entry] = BuildPalette.entries(defs, s.state, w, 7)
	var types: PackedStringArray = []
	for e: BuildPalette.Entry in list:
		types.append(e.type)
	assert_eq(
		types,
		PackedStringArray(
			["foundation", "ramp", "stairs", "stairs_tall", "railing", "@level", "@clear"]
		)
	)
	var level: BuildPalette.Entry = list[BuildPalette.index_of(list, "@level")]
	assert_true(level.unlocked)
	assert_eq(level.name_key, "PART_LEVEL_NAME")
	assert_false(list[BuildPalette.index_of(list, "stairs_tall")].unlocked, "Etagenbau fehlt")


func test_tool_previews_and_commit() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.buy_node("foundations")).ok)
	var w: FactoryWorks = FactoryWorks.ensure(defs, s.state)
	var pv: BuildPreview.Result = BuildPreviewGround.preview(
		s, w, "@clear", Vector2i(CX, CZ), Vector2i(CX + 1, CZ + 1)
	)
	assert_eq(pv.kind, BuildPreviewGround.KIND_CLEAR)
	assert_true(pv.ok, pv.reason)
	assert_eq(pv.commands.size(), 1)
	assert_almost_eq(pv.price, 4.0 * fd.clear_cost, 1e-9)
	var lv: BuildPreview.Result = BuildPreviewGround.preview(
		s, w, "@level", Vector2i(CX, CZ), Vector2i(CX + 3, CZ + 1)
	)
	assert_eq(lv.kind, BuildPreviewGround.KIND_LEVEL)
	assert_true(lv.ok, lv.reason)
	assert_eq(lv.rect.size, Vector2i(4, 2))
	assert_true(s.apply(lv.commands[0]).ok)
	var too_big: BuildPreview.Result = BuildPreviewGround.preview(
		s, w, "@level", Vector2i(CX, CZ), Vector2i(CX + 30, CZ)
	)
	assert_false(too_big.ok)
	assert_eq(too_big.reason, FactoryPads.TOO_BIG)


# --- Zu Fuß ----------------------------------------------------------------------------------


func _walk(m: PlayerMotion, res: FactoryFloors.Result, target: Vector2, frames: int = 900) -> bool:
	for _i: int in frames:
		var d: Vector2 = target - Vector2(m.pos.x, m.pos.z)
		if d.length() < 0.12:
			return true
		var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
		it.move = Vector2(0.0, 1.0)
		it.yaw = atan2(-d.x, -d.y)
		m.step(it, 1.0 / 60.0, PackedVector3Array(), res.walls, res.floors)
	return false


func test_player_walks_up_the_ramp_onto_the_foundation() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	m.add(_part("foundation", 0, 0, 1))
	m.add(_part("ramp", -2, 0, 0, 3))
	var res: FactoryFloors.Result = _floors(m)
	var p: PlayerMotion = PlayerMotion.new()
	p.pos = Vector3(-3.6, 0.0, -2.0)
	assert_true(_walk(p, res, Vector2(2.0, -2.0)), "oben angekommen")
	assert_almost_eq(p.pos.y, 1.0, 0.02, "auf der Platte")
	# Ohne Rampe hält die Kante (1 m) den Spieler auf: nur springen hilft.
	var bare: FactoryMap = FactoryMap.new(fd)
	bare.add(_part("foundation", 0, 0, 1))
	var res2: FactoryFloors.Result = _floors(bare)
	var q: PlayerMotion = PlayerMotion.new()
	q.pos = Vector3(-3.6, 0.0, -2.0)
	_walk(q, res2, Vector2(2.0, -2.0), 240)
	assert_lt(q.pos.y, 0.2, "ohne Rampe nicht hinauf")
	assert_lt(q.pos.x, 0.2, "steht vor der Kante")


func test_player_climbs_to_the_second_floor_on_tall_stairs() -> void:
	var m: FactoryMap = FactoryMap.new(fd)
	m.add(_part("foundation", 0, 0, 1))
	m.add(_part("foundation", 0, 2, 1))
	m.add(_part("stairs_tall", 0, 0, 1))
	m.add(_part("foundation", 0, 2, 2))
	var res: FactoryFloors.Result = _floors(m)
	var p: PlayerMotion = PlayerMotion.new()
	p.pos = Vector3(1.0, 1.0, -5.6)
	p.on_floor_surface = true
	for wp: Vector2 in [
		Vector2(1.0, -3.8),
		Vector2(1.0, -0.4),
		Vector2(2.0, -0.2),
		Vector2(3.0, -0.4),
		Vector2(3.0, -3.8)
	]:
		assert_true(_walk(p, res, wp), "Wegpunkt %s" % wp)
	assert_gt(p.pos.y, 5.7, "oben auf der Ebene der zweiten Etage")
	assert_true(_walk(p, res, Vector2(3.0, -6.0)), "auf die obere Platte")
	assert_almost_eq(p.pos.y, 6.0, 0.05)


func test_railing_can_be_demolished_by_cell_and_rectangle() -> void:
	var s: GameSession = _session()
	assert_true(s.apply(GameCommand.buy_node("foundations")).ok)
	var w: FactoryWorks = FactoryWorks.ensure(defs, s.state)
	assert_true(s.apply(GameCommand.f3_place("foundation", CX, CZ, 0, "", 1, 1)).ok)
	assert_true(s.apply(GameCommand.f3_place("railing", CX, CZ + 1, 0, "", 1, 1)).ok)
	assert_eq(w.map.edges_at_cell(CX + 1, CZ + 1, 1).size(), 1, "Streifen deckt zwei Felder")
	assert_eq(w.map.edges_at_cell(CX, CZ, 1).size(), 0)
	var pv: BuildPreview.Result = BuildPreview.demolish(
		s, w, Vector2i(CX, CZ + 1), Vector2i(CX, CZ + 1), 1
	)
	assert_true(pv.ok)
	assert_eq(pv.parts[0].type, "railing", "zuerst das Geländer, nicht die Platte")
	# Die Platte lässt sich erst nach dem Geländer abreißen.
	var blocked: CommandResult = s.apply(GameCommand.f3_remove(w.map.floor_at(CX, CZ, 1).id))
	assert_eq(blocked.reason, FactoryBuildCmds.LOADED)
	assert_true(s.apply(pv.commands[0]).ok)
	assert_eq(w.map.edge_count(), 0)
	assert_true(s.apply(GameCommand.f3_remove(w.map.floor_at(CX, CZ, 1).id)).ok)
