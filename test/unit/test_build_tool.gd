extends GutTest
## Eingabe-Logik des Bau-Modus ohne Fenster (M5.9 Paket UI, `docs/HOLZWIRTSCHAFT.md` 7.2 bis 7.7;
## Fabrik-Umbau Paket A): Schnellleiste wählen, belegen und blättern, Ghost-Gründe als Texte, Klick
## und Zug (Teil, Reihe, Fläche), Bänder Klick → Klick, Abriss mit voller Erstattung, Pipette,
## Mausrad, Auto-Ebene auf Fundamenten, Blaupause aufnehmen und einsetzen, Undo-Gruppen für Strg+Z.

const T0: float = 1_795_000_000.0
## Feld im Betriebsgelände (immer Bauland).
const CX: int = 60
const CZ: int = -38

var defs: Defs
var s: GameSession
var tool: BuildTool


func before_all() -> void:
	defs = Defs.load_file()


func before_each() -> void:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	st.refinement_level = 1
	st.last_saved_unix = T0
	s = GameSession.new(defs, st, 5)
	tool = BuildTool.new()
	tool.setup(s, func(cmd: Dictionary) -> CommandResult: return s.apply(cmd))


func _works() -> FactoryWorks:
	return FactoryWorks.ensure(defs, s.state)


func _pick(type: String) -> void:
	assert_true(tool.select_type(type), "Auswahl %s" % type)


## Klick: Ergebnis des Setzens (Teil, Reihe, Blaupause) bzw. beim Band null für den Anfang und
## das Ergebnis des zweiten Klicks.
func _click(cx: int, cz: int) -> CommandResult:
	tool.set_aim(cx, cz)
	tool.refresh()
	var pressed: CommandResult = tool.press()
	if pressed != null:
		return pressed
	return tool.release()


func _drag(from: Vector2i, to: Vector2i) -> CommandResult:
	tool.set_aim(from.x, from.y)
	tool.refresh()
	tool.press()
	tool.set_aim(to.x, to.y)
	tool.refresh()
	return tool.release()


func _reason_text(reason: String) -> String:
	TranslationServer.set_locale("de")
	var key: String = BuildText.reason_key(reason)
	return tr(key)


# --- Hotbar ----------------------------------------------------------------------------------


func test_select_slot_and_scroll() -> void:
	assert_eq(tool.bar_slot, 0)
	assert_eq(tool.current_type(), "belt", "Platz 1: Band")
	assert_true(tool.select_slot(2))
	assert_eq(tool.current_type(), "sawmill", "Platz 3: Sägewerk")
	tool.scroll(1)
	assert_eq(tool.current_type(), "storage_s", "Rad blättert zum nächsten Platz")
	tool.scroll(-3)
	assert_eq(tool.current_type(), "belt", "drei Schritte zurück")
	tool.select_slot(0)
	tool.scroll(-1)
	assert_eq(tool.current_type(), "stairs", "Rad blättert rundum")
	assert_false(tool.select_slot(99), "ungültiger Platz wird ignoriert")
	assert_eq(tool.current_type(), "stairs")


func test_assign_slot_and_select_type_follow_the_bar() -> void:
	assert_true(tool.assign_slot(9, "chipper"))
	assert_eq(tool.slots[9], "chipper")
	assert_eq(tool.current_type(), "belt", "Belegen wählt nur, wenn der Platz gewählt ist")
	assert_true(tool.select_type("chipper"))
	assert_eq(tool.bar_slot, 9, "aus dem Menü gewähltes Teil in der Leiste: Platz folgt")
	assert_true(tool.select_type("debarker"))
	assert_eq(tool.bar_slot, -1, "Teil außerhalb der Leiste: kein Platz")
	assert_eq(tool.current_type(), "debarker")
	# Ein Teil steht höchstens einmal in der Leiste.
	assert_true(tool.assign_slot(0, "sawmill"))
	assert_eq(tool.slots[2], "", "alter Platz wird frei")
	assert_eq(tool.slots[0], "sawmill")
	assert_false(tool.assign_slot(0, "gibt_es_nicht"))
	assert_false(tool.assign_slot(10, "sawmill"))
	assert_false(tool.select_type("bp:0"), "ohne Blaupause nicht wählbar")


func test_empty_blueprint_selection_has_no_type() -> void:
	assert_false(tool.select_type("bp:0"))
	assert_eq(tool.begin_paste(), false, "ohne Knoten gesperrt")
	s.state.upgrades["blueprints"] = true
	assert_false(tool.begin_paste(), "kein Eintrag im Buch")
	assert_eq(tool.last.reason, FactoryBlueprint.EMPTY)


# --- Ghost und Gründe als Text ---------------------------------------------------------------


func test_ghost_valid_shows_price_and_links_nothing() -> void:
	_pick("sawmill")
	tool.set_aim(CX, CZ)
	var pv: BuildPreview.Result = tool.refresh()
	assert_eq(pv.kind, BuildPreview.KIND_PLACE)
	assert_true(pv.ok, pv.reason)
	assert_almost_eq(pv.price, 56.0, 1e-9)
	assert_eq(pv.parts.size(), 1)
	assert_true(pv.links.is_empty())
	assert_eq(pv.commands.size(), 1)


func test_ghost_reasons_become_texts() -> void:
	# Kein Bauland: weit weg vom Betriebsgelände steht Wald.
	_pick("intake")
	tool.set_aim(-300, 400)
	var pv: BuildPreview.Result = tool.refresh()
	assert_false(pv.ok)
	assert_eq(pv.reason, FactoryMap.NO_LAND)
	assert_ne(_reason_text(pv.reason), BuildText.reason_key(pv.reason), "Text statt Key")
	# Belegt.
	assert_true(_click(CX, CZ).ok)
	tool.set_aim(CX, CZ)
	pv = tool.refresh()
	assert_eq(pv.reason, FactoryMap.OCCUPIED)
	assert_eq(pv.cell, Vector3i(CX, CZ, 0), "Zelle des Ghosts")
	# Gesperrt.
	_pick("sorter")
	tool.set_aim(CX + 10, CZ)
	assert_eq(tool.refresh().reason, FactoryMap.LOCKED)
	# Zu teuer.
	s.state.capital = 10.0
	_pick("intake")
	tool.set_aim(CX + 10, CZ)
	pv = tool.refresh()
	assert_eq(pv.reason, FactoryMap.TOO_EXPENSIVE, "die zweite Annahme kostet 250")
	assert_false(pv.ok)
	assert_true(pv.commands.is_empty(), "ungültig: kein Befehl")


func test_locked_click_names_the_unlocking_node() -> void:
	_pick("sorter")
	var res: CommandResult = _click(CX, CZ)
	assert_eq(res.reason, FactoryMap.LOCKED)
	assert_eq(tool.last_unlock, "sorter")
	assert_true(BuildText.lock_hint(defs, tool.last_unlock, tr).contains(tr("FAB_SORTER_NAME")))


func test_rejected_click_reports_reason_and_cell_without_changing_anything() -> void:
	_pick("sawmill")
	s.state.capital = 1.0
	var res: CommandResult = _click(CX, CZ)
	assert_false(res.ok)
	assert_eq(res.reason, FactoryMap.TOO_EXPENSIVE)
	assert_eq(_i(res.data.get("cx", -1)), CX)
	assert_eq(_i(res.data.get("cz", -1)), CZ)
	assert_eq(_works().map.count(), 0)
	assert_true(tool.undo_groups.is_empty())


func test_auto_rotate_snaps_to_a_free_port_and_r_overrides() -> void:
	_pick("intake")
	assert_true(_click(CX, CZ).ok)
	# Sägewerk unter die Annahme: die Ports stoßen aneinander (wie in FactoryChain).
	_pick("sawmill")
	tool.set_aim(CX, CZ + 2)
	var pv: BuildPreview.Result = tool.refresh()
	assert_true(pv.ok, pv.reason)
	assert_gt(pv.links.size(), 0, "würde mit der Annahme verbinden")
	assert_eq(pv.links[0].type, "intake")
	tool.rotate_part(1)
	assert_true(tool.rot_manual)
	assert_eq(tool.refresh().rot, 1, "nach R bleibt die Drehung des Spielers")
	tool.set_aim(CX + 3, CZ + 2)
	assert_false(tool.rot_manual, "neues Feld: Auto-Drehung wieder an")


# --- Setzen, Ziehen, Undo --------------------------------------------------------------------


func test_click_places_and_ctrl_z_removes() -> void:
	_pick("intake")
	var res: CommandResult = _click(CX, CZ)
	assert_true(res.ok, res.reason)
	assert_eq(_works().map.count_type("intake"), 1)
	assert_eq(tool.undo_groups, [1] as Array[int])
	var undone: CommandResult = tool.undo()
	assert_true(undone.ok, undone.reason)
	assert_eq(_works().map.count(), 0, "Undo nimmt die Annahme wieder weg")
	assert_true(tool.undo_groups.is_empty())
	assert_eq(tool.undo().reason, FactoryWorks.NOTHING, "nichts mehr rückgängig zu machen")


func test_belt_drag_makes_an_l_path_with_corner_toggle() -> void:
	_pick("belt")
	tool.set_aim(CX, CZ)
	tool.press()
	assert_true(tool.dragging)
	tool.set_aim(CX + 4, CZ + 3)
	var pv: BuildPreview.Result = tool.refresh()
	assert_eq(pv.kind, BuildPreview.KIND_BELT)
	assert_true(pv.ok, pv.reason)
	assert_eq(pv.parts.size(), 8, "4 + 3 Schritte plus Start")
	var first_corner: int = pv.corner
	assert_true(tool.toggle_corner())
	assert_ne(tool.refresh().corner, first_corner, "Strg wechselt die Ecke")
	var res: CommandResult = tool.release()
	assert_true(res.ok, res.reason)
	assert_eq(_works().map.count(), 8)
	assert_false(tool.dragging)
	assert_true(tool.undo().ok)
	assert_eq(_works().map.count(), 0, "ein Zug, ein Undo")


func test_belt_click_click_places_one_belt_with_the_chosen_rotation() -> void:
	_pick("belt")
	tool.rotate_part(1)
	assert_null(_click(CX, CZ), "erster Klick setzt nur den Anfang")
	assert_true(tool.dragging and tool.belt_armed, "Anfang steht, ohne Halten")
	assert_eq(_works().map.count(), 0)
	tool.set_aim(CX, CZ)
	var res: CommandResult = tool.press()
	assert_true(res.ok, res.reason)
	assert_false(tool.dragging or tool.belt_armed)
	var p: FactoryMap.Part = _works().map.part_at(CX, CZ)
	assert_not_null(p)
	assert_eq(p.type, "belt")
	assert_eq(p.rot, 1, "zweiter Klick auf dasselbe Feld: ein Stück in Spielerdrehung")


func test_belt_click_click_makes_an_l_path_and_right_click_cancels() -> void:
	_pick("belt")
	assert_eq(tool.refresh().kind, BuildPreview.KIND_NONE, "ohne Ziel keine Vorschau")
	tool.set_aim(CX, CZ)
	assert_eq(tool.refresh().kind, BuildPreview.KIND_BELT_START, "vor dem ersten Klick")
	assert_true(tool.refresh().ok)
	assert_null(tool.press())
	assert_null(tool.release(), "Loslassen auf dem Anfangsfeld lässt den Anfang stehen")
	assert_true(tool.belt_armed)
	tool.set_aim(CX + 4, CZ + 3)
	var pv: BuildPreview.Result = tool.refresh()
	assert_eq(pv.kind, BuildPreview.KIND_BELT)
	assert_eq(pv.parts.size(), 8)
	tool.cancel()
	assert_false(tool.dragging or tool.belt_armed, "Rechtsklick bricht ab")
	assert_eq(_works().map.count(), 0)
	# Noch einmal, diesmal bis zum Ende; ein Undo nimmt alles zurück.
	tool.set_aim(CX, CZ)
	tool.refresh()
	assert_null(tool.press())
	assert_null(tool.release())
	tool.set_aim(CX + 4, CZ + 3)
	tool.refresh()
	var res: CommandResult = tool.press()
	assert_true(res.ok, res.reason)
	assert_eq(_works().map.count(), 8)
	assert_true(tool.undo().ok)
	assert_eq(_works().map.count(), 0)


func test_belt_hold_and_drag_still_works() -> void:
	_pick("belt")
	assert_true(_drag(Vector2i(CX, CZ), Vector2i(CX + 3, CZ)).ok, "Halten und Ziehen setzt weiter")
	assert_eq(_works().map.count(), 4)


func test_belt_start_on_a_part_without_free_port_is_rejected() -> void:
	_pick("storage_s")
	assert_true(_click(CX, CZ).ok)
	var store: FactoryMap.Part = _works().map.part_at(CX, CZ)
	_pick("belt")
	tool.set_aim(CX, CZ)
	assert_true(tool.refresh().ok, "freier Ausgang: Anfang möglich")
	# Ein Band vor den Ausgang legen: kein freier Anschluss mehr.
	for port: FactoryNet.Port in FactoryNet.ports_of(defs.factory3, store):
		if not port.is_input:
			var out_cell: Vector2i = FactoryBuild.outside_cell(port)
			assert_gt(_works().map.add(FactoryMap.Part.make("belt", out_cell.x, out_cell.y)), 0)
	var pv: BuildPreview.Result = tool.refresh()
	tool.set_aim(CX + 1, CZ + 1)
	tool.set_aim(CX, CZ)
	pv = tool.refresh()
	assert_eq(pv.kind, BuildPreview.KIND_BELT_START)
	assert_false(pv.ok)
	assert_eq(pv.reason, BuildBeltLink.NO_PORT)
	var res: CommandResult = tool.press()
	assert_false(res.ok, "der erste Klick wird abgelehnt")
	assert_false(tool.dragging)
	assert_ne(_reason_text(BuildBeltLink.NO_PORT), BuildText.reason_key(BuildBeltLink.NO_PORT))


func test_belt_too_long_gives_a_reason() -> void:
	_pick("belt")
	tool.set_aim(CX - 10, CZ)
	tool.press()
	tool.set_aim(CX + 55, CZ)
	var pv: BuildPreview.Result = tool.refresh()
	assert_false(pv.ok)
	assert_eq(pv.reason, FactoryBuild.TOO_LONG)
	assert_ne(_reason_text(pv.reason), "BUILD_REASON_TOO_LONG")
	var res: CommandResult = tool.release()
	assert_false(res.ok)
	assert_eq(_works().map.count(), 0)


func test_row_drag_places_machines_with_gap() -> void:
	_pick("sawmill")
	tool.set_aim(CX, CZ)
	tool.press()
	tool.set_aim(CX + 8, CZ)
	var tight: BuildPreview.Result = tool.refresh()
	assert_eq(tight.kind, BuildPreview.KIND_ROW)
	assert_eq(tight.parts.size(), 5, "Größe 2: Abstand 2 -> 8/2 + 1")
	assert_eq(tool.wheel(1, false, false), "gap", "Rad während des Ziehens: Reihenabstand")
	assert_eq(tool.gap, 1)
	assert_eq(tool.refresh().parts.size(), 3, "Abstand 3: 8/3 + 1")
	tool.wheel(5, false, false)
	assert_eq(tool.gap, BuildTool.MAX_GAP, "höchstens 2 Felder Luft")
	var res: CommandResult = tool.release()
	assert_true(res.ok, res.reason)
	assert_eq(_works().map.count_type("sawmill"), 3)
	assert_eq(tool.undo_groups, [1] as Array[int], "eine Reihe = ein Befehl = ein Undo")
	assert_true(tool.undo().ok)
	assert_eq(_works().map.count(), 0)


func test_row_is_all_or_nothing_and_too_expensive_reports_it() -> void:
	_pick("sawmill")
	s.state.capital = 100.0
	tool.set_aim(CX, CZ)
	tool.press()
	tool.set_aim(CX + 14, CZ)
	var pv: BuildPreview.Result = tool.refresh()
	assert_eq(pv.reason, FactoryMap.TOO_EXPENSIVE)
	assert_false(tool.release().ok)
	assert_eq(_works().map.count(), 0, "ganz oder gar nicht")
	assert_almost_eq(s.state.capital, 100.0, 1e-9)


func test_foundation_area_needs_floor_and_node() -> void:
	_pick("foundation")
	assert_eq(tool.place_level(), 1, "Fundamente beginnen bei Ebene 1")
	tool.set_aim(CX, CZ)
	assert_eq(tool.refresh().reason, FactoryMap.LOCKED, "ohne den Knoten Betonwerk")
	s.state.upgrades["foundations"] = true
	tool.set_aim(CX, CZ)
	tool.press()
	tool.set_aim(CX + 3, CZ + 3)
	var pv: BuildPreview.Result = tool.refresh()
	assert_eq(pv.kind, BuildPreview.KIND_AREA)
	assert_true(pv.ok, pv.reason)
	assert_eq(pv.parts.size(), 4, "2 × 2 Platten")
	assert_eq(pv.commands.size(), 2, "ein Befehl je Plattenreihe")
	assert_true(tool.release().ok)
	assert_eq(_works().map.count_type("foundation"), 4)


# --- Abriss ----------------------------------------------------------------------------------


func test_demolish_click_removes_a_part_and_refunds() -> void:
	_pick("sawmill")
	assert_true(_click(CX, CZ).ok)
	var paid: float = 1.0e6 - s.state.capital
	tool.toggle_demolish()
	assert_eq(tool.mode, BuildTool.Mode.DEMOLISH)
	tool.set_aim(CX, CZ)
	var pv: BuildPreview.Result = tool.refresh()
	assert_eq(pv.kind, BuildPreview.KIND_DEMOLISH)
	assert_true(pv.ok)
	assert_eq(pv.victims.size(), 1)
	assert_almost_eq(pv.refund, paid, 1e-9, "volle Erstattung")
	tool.press()
	assert_true(tool.release().ok)
	assert_eq(_works().map.count(), 0)
	assert_almost_eq(s.state.capital, 1.0e6, 1e-6)
	assert_true(tool.undo().ok, "Abriss lässt sich rückgängig machen")
	assert_eq(_works().map.count_type("sawmill"), 1)


func test_demolish_rect_and_empty_field() -> void:
	_pick("sawmill")
	assert_true(_drag(Vector2i(CX, CZ), Vector2i(CX + 6, CZ)).ok)
	assert_eq(_works().map.count_type("sawmill"), 4)
	tool.toggle_demolish()
	tool.set_aim(CX + 20, CZ)
	assert_eq(tool.refresh().reason, FactoryWorks.NOT_FOUND, "leeres Feld")
	var res: CommandResult = _drag(Vector2i(CX, CZ), Vector2i(CX + 3, CZ + 1))
	assert_true(res.ok, res.reason)
	assert_eq(_works().map.count_type("sawmill"), 2, "das Rechteck trifft zwei Maschinen")
	tool.toggle_demolish()
	assert_eq(tool.mode, BuildTool.Mode.PLACE, "X schaltet zurück")


# --- Pipette und Rad -------------------------------------------------------------------------


func test_pipette_takes_type_rotation_and_recipe() -> void:
	_pick("sawmill")
	tool.rotate_part(2)
	assert_true(_click(CX, CZ).ok)
	tool.select_slot(0)
	tool.rot = 0
	var p: FactoryMap.Part = _works().map.part_at(CX, CZ)
	assert_true(tool.pipette(p))
	assert_eq(tool.current_type(), "sawmill")
	assert_eq(tool.rot, 2)
	assert_eq(tool.recipe, p.recipe)
	assert_false(tool.pipette(null))


func test_wheel_with_modifiers() -> void:
	_pick("sawmill")
	assert_eq(tool.wheel(1, false, false), "item")
	_pick("sawmill")
	assert_eq(tool.wheel(1, false, true), "lvl", "Umschalt + Rad: Ebene")
	assert_eq(tool.lvl, 1)
	tool.wheel(5, false, true)
	assert_eq(tool.lvl, tool.max_level(), "Ebene begrenzt (ohne Etagenbau: 1)")
	tool.wheel(-9, false, true)
	assert_eq(tool.lvl, 0)
	assert_eq(tool.wheel(1, true, false), "recipe", "Strg + Rad: Rezept")
	assert_eq(tool.recipe, "saw", "es gibt nur ein freies Rezept")
	_pick("belt")
	assert_eq(tool.wheel(1, true, false), "mk")
	assert_eq(tool.mk, 1, "ohne Mk 2 bleibt Mk 1")
	s.state.upgrades["belt_mk2"] = true
	tool.wheel(1, true, false)
	assert_eq(tool.mk, 2)


func test_wheel_while_dragging_a_belt_changes_the_target_level() -> void:
	_pick("belt")
	tool.set_aim(CX, CZ)
	tool.press()
	assert_eq(tool.wheel(1, false, false), "lvl_to")
	assert_eq(tool.lvl_delta, 1)
	tool.wheel(1, false, false)
	assert_eq(tool.lvl_delta, 1, "höchste Ebene ohne Etagenbau: 1")
	tool.cancel()
	assert_false(tool.dragging)
	assert_eq(tool.lvl_delta, 0)


# --- Blaupausen ------------------------------------------------------------------------------


func test_copy_and_paste_blueprint() -> void:
	assert_false(tool.begin_copy(), "ohne den Knoten gesperrt")
	assert_eq(tool.last.reason, FactoryMap.LOCKED)
	assert_eq(tool.last_unlock, BuildPalette.BLUEPRINTS_NODE, "Hinweis nennt den Knoten")
	s.state.upgrades["blueprints"] = true
	_pick("intake")
	assert_true(_click(CX, CZ).ok)
	_pick("sawmill")
	assert_true(_click(CX, CZ + 2).ok)
	assert_true(tool.begin_copy())
	assert_eq(tool.mode, BuildTool.Mode.COPY)
	tool.set_aim(CX, CZ)
	tool.press()
	tool.set_aim(CX + 1, CZ + 3)
	var pv: BuildPreview.Result = tool.refresh()
	assert_eq(pv.kind, BuildPreview.KIND_COPY)
	assert_true(pv.ok, pv.reason)
	assert_eq(pv.parts.size(), 2)
	assert_eq(pv.slot, 0, "erster freier Platz")
	var res: CommandResult = tool.release()
	assert_true(res.ok, res.reason)
	assert_not_null(_works().book.get_slot(0))
	assert_eq(tool.mode, BuildTool.Mode.PLACE)
	assert_eq(tool.bar_slot, -1, "danach ist die Blaupause gewählt (nicht in der Leiste)")
	assert_eq(tool.current_type(), "bp:0")
	# Einsetzen weit daneben, gedreht.
	tool.rotate_part(1)
	tool.set_aim(CX + 20, CZ + 10)
	var paste: BuildPreview.Result = tool.refresh()
	assert_eq(paste.kind, BuildPreview.KIND_PASTE)
	assert_true(paste.ok, paste.reason)
	assert_eq(paste.parts.size(), 2)
	var before: int = _works().map.count()
	var done: CommandResult = tool.press()
	assert_not_null(done, "Blaupause wirkt schon beim Drücken")
	assert_true(done.ok, done.reason)
	assert_eq(_works().map.count(), before + 2)
	assert_true(tool.undo().ok)
	assert_eq(_works().map.count(), before, "Undo nimmt die ganze Blaupause weg")


func test_copy_empty_rectangle_and_paste_without_blueprint() -> void:
	s.state.upgrades["blueprints"] = true
	assert_true(tool.begin_copy())
	tool.set_aim(CX, CZ)
	tool.press()
	tool.set_aim(CX + 2, CZ + 2)
	assert_eq(tool.refresh().reason, FactoryBlueprint.EMPTY)
	tool.release()
	assert_false(tool.begin_paste(), "kein Eintrag im Buch")
	assert_eq(tool.last.reason, FactoryBlueprint.EMPTY)


# --- Undo-Gruppen ----------------------------------------------------------------------------


func test_undo_groups_are_trimmed_to_twenty_commands() -> void:
	_pick("belt")
	for i: int in 22:
		assert_null(_click(CX + i * 2, CZ), "Anfang %d" % i)
		assert_true(_click(CX + i * 2, CZ).ok, "Band %d" % i)
	var total: int = 0
	for n: int in tool.undo_groups:
		total += n
	assert_lte(total, BuildTool.UNDO_DEPTH)
	assert_eq(tool.undo_groups.size(), BuildTool.UNDO_DEPTH)
	for i: int in 20:
		assert_true(tool.undo().ok, "Undo %d" % i)
	assert_eq(_works().map.count(), 2, "die ältesten zwei bleiben stehen")
	assert_eq(tool.undo().reason, FactoryWorks.NOTHING)


func test_undo_is_refused_when_a_part_changed() -> void:
	_pick("sawmill")
	assert_true(_click(CX, CZ).ok)
	var p: FactoryMap.Part = _works().map.part_at(CX, CZ)
	assert_true(_works().map.remove(p.id), "am Befehlsweg vorbei entfernt (Host-Stand geändert)")
	var res: CommandResult = tool.undo()
	assert_false(res.ok, "Gegenbefehl abgelehnt")
	assert_eq(res.reason, FactoryBuildCmds.NOT_FOUND)
	assert_true(tool.undo_groups.is_empty())


func _s(v: Variant) -> String:
	var out: String = v
	return out


func _i(v: Variant) -> int:
	var out: int = v
	return out


func _b(v: Variant) -> bool:
	var out: bool = v
	return out


func _c(v: Variant) -> Vector2i:
	var out: Vector2i = v
	return out


# --- Kleine Abfragen -------------------------------------------------------------------------


func test_small_queries() -> void:
	assert_same(tool.works(), _works())
	assert_eq(tool.free_slot(), 0, "leeres Buch: Platz 0 ist frei")
	assert_eq(tool.open_recipes("sawmill"), ["saw"] as Array[String])
	assert_eq(tool.open_recipes("chipper"), [] as Array[String], "Hacker ist gesperrt")
	_pick("sawmill")
	assert_almost_eq(tool.ray_level_m(), 0.0, 1e-9, "Bodenebene")
	_pick("foundation")
	assert_almost_eq(tool.ray_level_m(), 0.0, 1e-9, "Fundamente zielen auf den Boden darunter")
	tool.set_aim(CX, CZ)
	assert_true(tool.has_aim)
	tool.clear_aim()
	assert_false(tool.has_aim)
	assert_eq(tool.refresh().kind, BuildPreview.KIND_NONE, "ohne Ziel keine Vorschau")


func test_preview_demolish_and_paste_directly() -> void:
	var w: FactoryWorks = _works()
	assert_true(s.apply(GameCommand.f3_place("sawmill", CX, CZ)).ok)
	var dem: BuildPreview.Result = BuildPreview.demolish(
		s, w, Vector2i(CX, CZ), Vector2i(CX, CZ), 0
	)
	assert_true(dem.ok)
	assert_eq(dem.victims.size(), 1)
	assert_false(BuildPreview.demolish(s, w, Vector2i(0, 0), Vector2i(1, 1), 0).ok)
	var none: BuildPreview.Result = BuildPreview.paste(s, w, 3, Vector3i(CX, CZ, 0), 0)
	assert_eq(none.reason, FactoryBlueprint.BAD_SLOT, "leerer Platz")
	var locked: BuildPreview.Result = BuildPreview.paste(s, w, 0, Vector3i(CX, CZ, 0), 0)
	assert_false(locked.ok)


# --- Abriss erstattet voll, Fundamente und Auto-Ebene (Fabrik-Umbau Paket A) -------------------


func test_demolish_refunds_the_full_price_even_with_growing_prices() -> void:
	var before: float = s.state.capital
	_pick("sawmill")
	assert_true(_click(CX, CZ).ok)
	assert_true(_click(CX + 4, CZ).ok)
	assert_true(_click(CX + 8, CZ).ok)
	assert_lt(s.state.capital, before, "gekauft")
	tool.toggle_demolish()
	for x: int in [CX + 4, CX, CX + 8]:
		assert_true(_click(x, CZ).ok)
	assert_eq(_works().map.count(), 0)
	assert_almost_eq(s.state.capital, before, 1e-6, "Setzen + Abriss: Kapital wie vorher (100 %)")


func test_foundation_below_and_overhang_have_their_own_reasons() -> void:
	s.state.upgrades["foundations"] = true
	_pick("foundation")
	assert_true(_click(CX, CZ).ok)
	_pick("sawmill")
	tool.set_aim(CX, CZ)
	var pv: BuildPreview.Result = tool.refresh()
	assert_eq(pv.reason, BuildPreview.FOUNDATION_BELOW, "Ebene 0 über einem Fundament")
	assert_false(pv.ok)
	assert_ne(_reason_text(pv.reason), BuildText.reason_key(pv.reason))
	# Auf der Platte (Ebene folgt dem Fundament) geht es; ragt es über die Kante, nicht.
	assert_true(tool.wants_auto_level())
	tool.auto_level(1)
	assert_eq(tool.lvl, 1)
	tool.set_aim(CX, CZ)
	assert_true(tool.refresh().ok, tool.refresh().reason)
	tool.set_aim(CX + 1, CZ)
	pv = tool.refresh()
	assert_eq(pv.reason, BuildPreview.OVERHANG, "ragt über die Platte hinaus")
	assert_false(pv.ok)


func test_auto_level_follows_the_foundation_but_not_after_a_manual_override() -> void:
	s.state.upgrades["foundations"] = true
	_pick("sawmill")
	tool.auto_level(1)
	assert_eq(tool.lvl, 1)
	tool.auto_level(0)
	assert_eq(tool.lvl, 0, "ohne Fundament fällt die Ebene aufs Gelände")
	assert_eq(tool.wheel(1, false, true), "lvl", "Umschalt+Rad übersteuert")
	assert_false(tool.lvl_auto)
	assert_false(tool.wants_auto_level())
	tool.auto_level(0)
	assert_eq(tool.lvl, 1, "manuell gewählte Ebene bleibt")
	_pick("foundation")
	tool.lvl_auto = true
	assert_false(tool.wants_auto_level(), "Fundamente zielen auf den Boden unter sich")


func test_slot_entries_follow_the_bar() -> void:
	var list: Array[BuildPalette.Entry] = tool.slot_entries()
	assert_eq(list.size(), BuildPalette.SLOT_COUNT)
	assert_eq(list[0].type, "belt")
	assert_eq(list[2].type, "sawmill")
	tool.slots[9] = ""
	assert_eq(tool.slot_entries()[9].type, "", "leerer Platz: Eintrag ohne Typ")
