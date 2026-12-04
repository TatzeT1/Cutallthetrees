extends GutTest
## Schnellleiste mit Bauteilen und Gegenständen (Playtest W6): Einträge `item:<id>`, Belegung im
## Spieler und im Spielstand (JSON), Befehl `hotbar_set`, Verhalten des [BuildTool] (Gegenstand
## benutzen, Belegung laden, Platz leeren) und die Gegenstands-Einträge der Leiste.

const T0: float = 1_795_000_000.0

var defs: Defs
var s: GameSession
var p: PlayerState


func before_all() -> void:
	defs = Defs.load_file()


func before_each() -> void:
	var st: GameState = GameState.new_game(defs)
	st.capital = 1.0e6
	st.refinement_level = 1
	st.last_saved_unix = T0
	s = GameSession.new(defs, st, 5)
	p = st.player(st.host_player)


func _apply(cmd: Dictionary) -> CommandResult:
	return s.apply(cmd)


func test_item_keys() -> void:
	assert_eq(HotbarSlots.item_key("beer"), "item:beer")
	assert_true(HotbarSlots.is_item("item:beer"))
	assert_false(HotbarSlots.is_item("sawmill"))
	assert_eq(HotbarSlots.item_id("item:beer"), "beer")
	assert_eq(HotbarSlots.item_id("sawmill"), "")


func test_default_layout_without_own_belegung() -> void:
	assert_eq(HotbarSlots.layout(p), BuildPalette.DEFAULT_SLOTS)
	assert_true(p.hotbar.is_empty())


func test_assign_is_unique_and_clears_the_old_slot() -> void:
	var slots: PackedStringArray = HotbarSlots.default_layout()
	var out: PackedStringArray = HotbarSlots.assign(slots, 9, "sawmill")
	assert_eq(out[9], "sawmill")
	assert_eq(out[2], "", "alter Platz wird frei")
	assert_eq(slots[2], "sawmill", "Eingang bleibt unverändert")
	assert_eq(HotbarSlots.assign(slots, 0, "")[0], "", "leer leert den Platz")
	assert_eq(HotbarSlots.assign(slots, 20, "x"), slots, "ungültiger Platz ändert nichts")


func test_set_slot_validates_parts_and_items() -> void:
	assert_eq(HotbarSlots.set_slot(defs, p, 2, "item:beer"), "")
	assert_eq(p.hotbar[2], "item:beer")
	assert_eq(HotbarSlots.set_slot(defs, p, 10, "sawmill"), HotbarSlots.BAD_SLOT)
	assert_eq(HotbarSlots.set_slot(defs, p, -1, "sawmill"), HotbarSlots.BAD_SLOT)
	assert_eq(HotbarSlots.set_slot(defs, p, 0, "gibt_es_nicht"), HotbarSlots.BAD_ITEM)
	assert_eq(HotbarSlots.set_slot(defs, p, 0, "item:gibt_es_nicht"), HotbarSlots.BAD_ITEM)
	assert_eq(HotbarSlots.set_slot(defs, p, 0, "item:sapling"), HotbarSlots.BAD_ITEM, "Setzling")
	assert_eq(HotbarSlots.set_slot(defs, p, 0, "item:beer_crate"), HotbarSlots.BAD_ITEM, "Kiste")
	assert_eq(HotbarSlots.set_slot(defs, p, 0, "bp:0"), HotbarSlots.BAD_ITEM, "Blaupause")
	assert_eq(HotbarSlots.set_slot(defs, p, 0, "chipper"), "")
	assert_eq(p.hotbar[0], "chipper")
	assert_eq(p.hotbar.size(), HotbarSlots.COUNT)


func test_normalize_is_tolerant() -> void:
	assert_eq(HotbarSlots.normalize(null).size(), 0)
	assert_eq(HotbarSlots.normalize([]).size(), 0)
	assert_eq(HotbarSlots.normalize("x").size(), 0)
	var out: PackedStringArray = HotbarSlots.normalize(["a", 5, "a", "x".repeat(99), "item:beer"])
	assert_eq(out.size(), HotbarSlots.COUNT, "auf zehn Plätze aufgefüllt")
	assert_eq(out[0], "a")
	assert_eq(out[1], "", "Zahl wird frei")
	assert_eq(out[2], "", "doppelter Eintrag wird frei")
	assert_eq(out[3], "", "zu langer Text wird frei")
	assert_eq(out[4], "item:beer")


func test_item_entry_shows_name_and_count() -> void:
	p.inv["beer"] = 3
	var e: BuildPalette.Entry = HotbarSlots.item_entry(defs, p, "item:beer")
	assert_not_null(e)
	assert_true(e.is_item())
	assert_eq(e.count, 3)
	assert_eq(e.name_key, "CONS_BEER_NAME")
	assert_true(e.unlocked)
	p.inv.clear()
	assert_false(HotbarSlots.item_entry(defs, p, "item:beer").unlocked, "ohne Bestand grau")
	assert_null(HotbarSlots.item_entry(defs, p, "item:nope"))


func test_command_sets_the_players_hotbar() -> void:
	var r: CommandResult = _apply(GameCommand.hotbar_set(2, "item:beer"))
	assert_true(r.ok, str(r.reason))
	assert_eq(p.hotbar[2], "item:beer")
	assert_eq(p.hotbar[0], "belt", "übrige Plätze bleiben")
	assert_false(_apply(GameCommand.hotbar_set(10, "sawmill")).ok)
	assert_false(_apply(GameCommand.hotbar_set(0, "item:sapling")).ok)
	assert_true(_apply(GameCommand.hotbar_set(2, "")).ok, "leeren")
	assert_eq(p.hotbar[2], "")


func test_command_form_is_checked() -> void:
	var bad: Dictionary = GameCommand.hotbar_set(1, "x")
	bad["args"]["slot"] = 10
	assert_ne(GameCommand.check(bad), "")
	var bad2: Dictionary = GameCommand.hotbar_set(1, "x")
	bad2["args"]["key"] = 5
	assert_ne(GameCommand.check(bad2), "")
	assert_eq(GameCommand.check(GameCommand.hotbar_set(1, "")), "")


func test_hotbar_survives_the_save_as_json() -> void:
	_apply(GameCommand.hotbar_set(2, "item:beer"))
	p.inv["beer"] = 4
	var d: Dictionary = p.to_dict()
	var json: String = JSON.stringify(d)
	var back: PlayerState = PlayerState.from_dict("p", JSON.parse_string(json))
	assert_eq(back.hotbar, p.hotbar)
	assert_eq(back.inv.get("beer", 0) as int, 4, "Inventar im Spielstand")
	assert_eq(HotbarSlots.layout(back)[2], "item:beer")


func test_default_hotbar_is_not_written() -> void:
	assert_false((p.to_dict()["char"] as Dictionary).has("hotbar"), "Standard bleibt unsichtbar")
	var broken: PlayerState = PlayerState.from_dict("p", {"char": {"hotbar": "kaputt"}})
	assert_true(broken.hotbar.is_empty())


# --- BuildTool -------------------------------------------------------------------------------


func _tool() -> BuildTool:
	var t: BuildTool = BuildTool.new()
	t.setup(s, func(cmd: Dictionary) -> CommandResult: return s.apply(cmd))
	return t


func test_tool_assigns_an_item_and_persists_it() -> void:
	var t: BuildTool = _tool()
	assert_true(t.assign_slot(2, "item:beer"))
	assert_eq(t.slots[2], "item:beer")
	assert_eq(p.hotbar[2], "item:beer", "Belegung liegt im Spieler")
	assert_eq(t.slot_item(2), "beer")
	assert_eq(t.slot_item(0), "")
	assert_false(t.select_slot(2), "Gegenstand wird nicht als Bauteil gewählt")
	assert_eq(t.current_type(), "belt")
	var e: BuildPalette.Entry = t.slot_entries()[2]
	assert_true(e.is_item())
	assert_eq(e.item, "beer")


func test_tool_loads_the_saved_layout() -> void:
	_apply(GameCommand.hotbar_set(4, "item:cig"))
	var t: BuildTool = _tool()
	assert_eq(t.slots[4], "item:cig")
	assert_eq(t.slots[0], "belt")


func test_tool_follows_changes_made_elsewhere() -> void:
	var t: BuildTool = _tool()
	t.slot_entries()
	_apply(GameCommand.hotbar_set(5, "item:beer"))
	t.slot_entries()
	assert_eq(t.slots[5], "item:beer", "Inventar-Fenster belegt, die Leiste zieht nach")


func test_using_an_item_slot_consumes_the_item() -> void:
	var t: BuildTool = _tool()
	p.inv["beer"] = 2
	t.assign_slot(2, "item:beer")
	var r: CommandResult = t.use_slot_item(2)
	assert_not_null(r)
	assert_true(r.ok, str(r.reason))
	assert_eq(p.inv.get("beer", 0) as int, 1, "ein Bier weniger")
	assert_null(t.use_slot_item(0), "auf einem Bauteil-Platz benutzt nichts")
	assert_eq(t.slot_entries()[2].count, 1, "Anzahl in der Leiste folgt dem Inventar")


func test_using_without_stock_fails_cleanly() -> void:
	var t: BuildTool = _tool()
	t.assign_slot(2, "item:beer")
	var r: CommandResult = t.use_slot_item(2)
	assert_false(r.ok)
	assert_eq(r.reason, Character.NO_ITEM)


func test_scroll_skips_item_slots() -> void:
	var t: BuildTool = _tool()
	t.assign_slot(1, "item:beer")
	t.select_slot(0)
	t.scroll(1)
	assert_eq(t.bar_slot, 2, "Rad überspringt den Gegenstand auf Platz 2")


func test_clear_slot() -> void:
	var t: BuildTool = _tool()
	assert_true(t.clear_slot(2))
	assert_eq(t.slots[2], "")
	assert_eq(p.hotbar[2], "")
	assert_false(t.clear_slot(2), "leerer Platz: nichts zu tun")
	assert_false(t.clear_slot(11))


func test_moving_a_part_to_another_slot_keeps_the_item() -> void:
	var t: BuildTool = _tool()
	t.assign_slot(2, "item:beer")
	t.assign_slot(5, "sawmill")
	assert_eq(t.slots[2], "item:beer")
	assert_eq(t.slots[5], "sawmill")
	assert_eq(p.hotbar[5], "sawmill")
