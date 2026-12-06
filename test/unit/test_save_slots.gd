extends GutTest
## SaveSlots (Konzept Freie Welt 0c.6): drei Plätze, Migration Einzelstand -> Platz 1, Info mit
## Zeit/Fortschritt, Löschen, ungültige Plätze.

const DIR: String = "user://test_slots"

var defs: Defs = Defs.load_file()
var slots: SaveSlots


func before_each() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	slots = SaveSlots.new(DIR)
	_wipe()


func after_each() -> void:
	_wipe()


func _wipe() -> void:
	for i: int in range(1, SaveSlots.SLOT_COUNT + 1):
		slots.delete(i)
	SaveStore.new(slots.legacy_path()).delete_all()


func _state(felled: float) -> GameState:
	var s: GameState = GameState.new_game(defs)
	s.felled = felled
	s.play_time_s = 600.0
	return s


func test_paths_and_validity() -> void:
	assert_eq(SaveSlots.SLOT_COUNT, 3, "mindestens drei Plätze")
	assert_true(SaveSlots.is_valid(1))
	assert_false(SaveSlots.is_valid(0))
	assert_false(SaveSlots.is_valid(SaveSlots.SLOT_COUNT + 1))
	assert_ne(slots.slot_path(1), slots.slot_path(2))
	assert_ne(slots.slot_path(1), slots.legacy_path())


func test_info_reports_time_and_progress() -> void:
	assert_false(slots.info(2, defs).used, "leer")
	assert_eq(slots.store(2).save_state(_state(defs.target_trees * 0.25), 1.8e9), OK)
	var info: SaveSlots.SlotInfo = slots.info(2, defs)
	assert_true(info.used)
	assert_almost_eq(info.saved_unix, 1.8e9, 1.0)
	assert_almost_eq(info.progress, 0.25, 1e-9)
	assert_almost_eq(info.play_time_s, 600.0, 1e-9)
	assert_false(info.finished)
	assert_eq(slots.infos(defs).size(), SaveSlots.SLOT_COUNT)


func test_corrupt_slot_is_flagged_and_deletable() -> void:
	var f: FileAccess = FileAccess.open(slots.slot_path(3), FileAccess.WRITE)
	f.store_string("{kaputt")
	f.close()
	var info: SaveSlots.SlotInfo = slots.info(3, defs)
	assert_false(info.used)
	assert_true(info.corrupt)
	slots.delete(3)
	assert_false(slots.store(3).has_save())


func test_too_old_slot_is_flagged_and_file_is_kept() -> void:
	var text: String = '{"version": 9, "capital": 5}'
	var f: FileAccess = FileAccess.open(slots.slot_path(2), FileAccess.WRITE)
	f.store_string(text)
	f.close()
	var info: SaveSlots.SlotInfo = slots.info(2, defs)
	assert_false(info.used)
	assert_true(info.corrupt, "nicht ladbar, aber überschreibbar")
	assert_true(info.too_old)
	assert_false(slots.info(3, defs).too_old, "leerer Platz")
	assert_eq(FileAccess.get_file_as_string(slots.slot_path(2)), text, "Datei bleibt erhalten")
	var list: Array[SaveSlots.SlotInfo] = slots.infos(defs)
	assert_true(SaveSlots.any_too_old(list))
	assert_false(SaveSlots.any_used(list))


func test_legacy_save_migrates_to_slot_1_once() -> void:
	var legacy: SaveStore = SaveStore.new(slots.legacy_path())
	assert_eq(legacy.save_state(_state(1234.0), 1.7e9), OK)
	assert_eq(legacy.save_state(_state(2345.0), 1.7e9 + 30.0), OK, "mit Backup")
	assert_true(slots.migrate_legacy())
	assert_false(legacy.has_save(), "alte Datei verschoben")
	assert_true(FileAccess.file_exists(slots.store(1).backup_path()), "Backup mitgenommen")
	assert_almost_eq(slots.info(1, defs).felled, 2345.0, 1e-9)
	assert_false(slots.migrate_legacy(), "nichts mehr zu tun")


func test_legacy_does_not_overwrite_used_slot_1() -> void:
	assert_eq(slots.store(1).save_state(_state(5.0), 1.7e9), OK)
	assert_eq(SaveStore.new(slots.legacy_path()).save_state(_state(99.0), 1.7e9), OK)
	assert_false(slots.migrate_legacy())
	assert_almost_eq(slots.info(1, defs).felled, 5.0, 1e-9)
	assert_true(SaveStore.new(slots.legacy_path()).has_save(), "alte Datei bleibt")


func test_slots_are_independent() -> void:
	assert_eq(slots.store(1).save_state(_state(10.0), 1.7e9), OK)
	assert_eq(slots.store(2).save_state(_state(20.0), 1.7e9), OK)
	slots.delete(1)
	assert_false(slots.info(1, defs).used)
	assert_almost_eq(slots.info(2, defs).felled, 20.0, 1e-9)


## M5.6b Hauptmenü: Fortschritt für die Spielstand-Zeile (logarithmische Leiste, höchste
## Produzentenstufe, Werkzeug) und „gibt es überhaupt etwas zu laden?“.
func test_info_reports_menu_progress() -> void:
	var s: GameState = _state(1.0e6)
	s.bought["p1"] = 12
	s.bought["p3"] = 2
	s.tool_level = 8
	assert_eq(slots.store(1).save_state(s, 1.8e9), OK)
	var info: SaveSlots.SlotInfo = slots.info(1, defs)
	assert_eq(info.tier, 3, "höchste gekaufte Stufe")
	assert_eq(info.tool_level, 8)
	assert_almost_eq(info.progress_log, WorldMood.progress_of(1.0e6, defs.target_trees), 1e-9)
	assert_gt(info.progress_log, info.progress * 100.0, "logarithmisch, sichtbar früh")
	var empty: SaveSlots.SlotInfo = slots.info(2, defs)
	assert_eq(empty.tier, 0)
	assert_eq(empty.progress_log, 0.0)


func test_any_used() -> void:
	assert_false(SaveSlots.any_used(slots.infos(defs)), "alle leer")
	var f: FileAccess = FileAccess.open(slots.slot_path(3), FileAccess.WRITE)
	f.store_string("{kaputt")
	f.close()
	assert_false(SaveSlots.any_used(slots.infos(defs)), "kaputt zählt nicht als ladbar")
	assert_eq(slots.store(2).save_state(_state(3.0), 1.7e9), OK)
	assert_true(SaveSlots.any_used(slots.infos(defs)))
