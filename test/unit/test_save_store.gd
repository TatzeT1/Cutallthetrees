extends GutTest
## SaveStore + SaveManager: atomares Schreiben, .bak-Kopie, Ausweichen auf das Backup,
## kaputte und fehlende Dateien. Alle Dateien liegen unter user://test_*.

const Fixture := preload("res://test/helpers/defs_fixture.gd")
const SaveManagerScript := preload("res://src/autoload/save_manager.gd")
const PATH: String = "user://test_save_store.json"
const NOW: float = 1_795_000_000.0

var store: SaveStore


func before_each() -> void:
	store = SaveStore.new(PATH)
	store.delete_all()


func after_each() -> void:
	store.delete_all()


func _state(capital: float) -> GameState:
	var s: GameState = GameState.new()
	s.capital = capital
	s.felled = 1234.5
	s.bought = {"p1": 4}
	return s


func _write(path: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _capital_in(path: String) -> float:
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(FileAccess.get_file_as_string(path))
	return r.state.capital if r.ok else -1.0


func test_no_save_means_new_game() -> void:
	assert_false(store.has_save())
	var r: SaveStore.LoadResult = store.load_state(Fixture.minimal_defs(), NOW)
	assert_false(r.ok())
	assert_false(r.corrupt(), "kein Spielstand ist kein Fehler")
	assert_eq(r.source, SaveStore.Source.NONE)
	assert_eq(r.error, "")


func test_save_then_load_round_trip() -> void:
	var a: GameState = _state(987_654_321_012_345.6)
	a.total_earned = 1.2345678901234567e15
	a.produced = {"p2": 1.0 / 3.0}
	assert_eq(store.save_state(a, NOW), OK)
	assert_true(FileAccess.file_exists(PATH))
	assert_false(FileAccess.file_exists(store.tmp_path()), "keine Temp-Datei übrig")
	assert_false(FileAccess.file_exists(store.backup_path()), "erstes Speichern: kein Backup")
	var r: SaveStore.LoadResult = store.load_state(null, NOW + 10.0)
	assert_true(r.ok())
	assert_eq(r.source, SaveStore.Source.MAIN)
	var expected: Dictionary = a.to_dict()
	expected["last_saved_unix"] = NOW
	assert_eq(r.state.to_dict(), expected, "alles bitgenau zurück")


func test_second_save_keeps_previous_as_backup() -> void:
	assert_eq(store.save_state(_state(1.0), NOW), OK)
	assert_eq(store.save_state(_state(2.0), NOW + 30.0), OK)
	assert_eq(_capital_in(PATH), 2.0)
	assert_eq(_capital_in(store.backup_path()), 1.0)
	assert_eq(store.save_state(_state(3.0), NOW + 60.0), OK)
	assert_eq(_capital_in(PATH), 3.0)
	assert_eq(_capital_in(store.backup_path()), 2.0)
	assert_false(FileAccess.file_exists(store.backup_path() + SaveStore.TMP_SUFFIX))


func test_corrupt_main_falls_back_to_backup() -> void:
	store.save_state(_state(1.0), NOW)
	store.save_state(_state(2.0), NOW)
	_write(PATH, '{"version": 1, "capital": 99')
	var r: SaveStore.LoadResult = store.load_state(Fixture.minimal_defs(), NOW)
	assert_true(r.ok())
	assert_eq(r.source, SaveStore.Source.BACKUP)
	assert_eq(r.state.capital, 1.0)
	assert_eq(r.main_problem, SaveCodec.Problem.JSON)
	assert_string_contains(r.error, PATH)


func test_empty_main_falls_back_to_backup() -> void:
	store.save_state(_state(1.0), NOW)
	store.save_state(_state(2.0), NOW)
	_write(PATH, "")
	var r: SaveStore.LoadResult = store.load_state(null, NOW)
	assert_eq(r.source, SaveStore.Source.BACKUP)
	assert_eq(r.main_problem, SaveCodec.Problem.EMPTY)


func test_future_version_main_falls_back_to_backup() -> void:
	store.save_state(_state(1.0), NOW)
	store.save_state(_state(2.0), NOW)
	_write(PATH, '{"version": 999, "capital": 5}')
	var r: SaveStore.LoadResult = store.load_state(null, NOW)
	assert_eq(r.source, SaveStore.Source.BACKUP)
	assert_eq(r.main_problem, SaveCodec.Problem.FUTURE_VERSION)


func test_saving_over_future_main_keeps_it_as_future_file() -> void:
	store.save_state(_state(1.0), NOW)
	store.save_state(_state(2.0), NOW)
	var future: String = '{"version": 999, "capital": 5}'
	_write(PATH, future)
	assert_eq(store.save_state(_state(3.0), NOW), OK)
	assert_eq(_capital_in(PATH), 3.0)
	assert_eq(_capital_in(store.backup_path()), 1.0, "Backup bleibt der letzte lesbare Stand")
	assert_true(FileAccess.file_exists(store.future_path()), "neuerer Stand nicht verloren")
	assert_eq(FileAccess.get_file_as_string(store.future_path()), future)
	store.delete_all()
	assert_false(FileAccess.file_exists(store.future_path()))


func test_saving_over_corrupt_main_keeps_good_backup() -> void:
	store.save_state(_state(1.0), NOW)
	store.save_state(_state(2.0), NOW)
	_write(PATH, "kaputt")
	assert_eq(store.save_state(_state(3.0), NOW), OK)
	assert_eq(_capital_in(PATH), 3.0)
	assert_eq(_capital_in(store.backup_path()), 1.0, "Müll überschreibt nie das Backup")


func test_both_corrupt() -> void:
	store.save_state(_state(1.0), NOW)
	store.save_state(_state(2.0), NOW)
	_write(PATH, "kaputt")
	_write(store.backup_path(), "[]")
	var r: SaveStore.LoadResult = store.load_state(null, NOW)
	assert_false(r.ok())
	assert_true(r.corrupt())
	assert_eq(r.source, SaveStore.Source.NONE)
	assert_eq(r.main_problem, SaveCodec.Problem.JSON)
	assert_eq(r.backup_problem, SaveCodec.Problem.NOT_OBJECT)
	assert_string_contains(r.error, store.backup_path())


func test_missing_main_uses_backup() -> void:
	store.save_state(_state(1.0), NOW)
	store.save_state(_state(2.0), NOW)
	DirAccess.remove_absolute(PATH)
	assert_true(store.has_save())
	var r: SaveStore.LoadResult = store.load_state(null, NOW)
	assert_eq(r.source, SaveStore.Source.BACKUP)
	assert_eq(r.state.capital, 1.0)
	assert_eq(r.main_problem, SaveCodec.Problem.NONE)


func test_missing_main_and_corrupt_backup_is_corrupt() -> void:
	_write(store.backup_path(), "kaputt")
	var r: SaveStore.LoadResult = store.load_state(null, NOW)
	assert_false(r.ok())
	assert_true(r.corrupt())


func test_leftover_tmp_from_crash_is_ignored() -> void:
	store.save_state(_state(1.0), NOW)
	_write(store.tmp_path(), '{"version": 1, "capi')
	var r: SaveStore.LoadResult = store.load_state(null, NOW)
	assert_eq(r.source, SaveStore.Source.MAIN)
	assert_eq(r.state.capital, 1.0)
	assert_eq(store.save_state(_state(2.0), NOW), OK, "alte Temp-Datei wird überschrieben")
	assert_eq(_capital_in(PATH), 2.0)
	assert_false(FileAccess.file_exists(store.tmp_path()))


func test_oversized_file_is_refused() -> void:
	store.save_state(_state(1.0), NOW)
	store.save_state(_state(2.0), NOW)
	_write(PATH, " ".repeat(SaveCodec.MAX_TEXT_BYTES + 10))
	var r: SaveStore.LoadResult = store.load_state(null, NOW)
	assert_eq(r.main_problem, SaveCodec.Problem.TOO_LARGE)
	assert_eq(r.source, SaveStore.Source.BACKUP)


func test_too_old_file_is_refused_and_kept_on_save() -> void:
	var defs: Defs = Fixture.minimal_defs()
	var old_text: String = '{"version": 9, "capital": 77.5, "felled": 10}'
	_write(PATH, old_text)
	var r: SaveStore.LoadResult = store.load_state(defs, NOW)
	assert_false(r.ok())
	assert_true(r.corrupt())
	assert_eq(r.main_problem, SaveCodec.Problem.TOO_OLD)
	assert_true(store.main_too_old())
	assert_eq(FileAccess.get_file_as_string(PATH), old_text, "Datei bleibt beim Laden unangetastet")
	# Ein neues Spiel ersetzt die Hauptdatei, der alte Stand landet in `.old` (nie gelöscht).
	assert_eq(store.save_state(_state(5.0), NOW), OK)
	assert_eq(FileAccess.get_file_as_string(store.old_path()), old_text)
	assert_false(store.main_too_old())
	assert_true(store.load_state(defs, NOW).ok())
	store.delete_all()
	assert_false(FileAccess.file_exists(store.old_path()))
