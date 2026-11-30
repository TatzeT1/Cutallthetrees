extends GutTest
## M0-Beispieltest: prüft, dass GUT läuft und die Übersetzungen geladen sind.


func test_gut_runs() -> void:
	assert_eq(1 + 1, 2, "Grundrechenarten funktionieren noch")


func test_translation_keys_resolve() -> void:
	TranslationServer.set_locale("de")
	assert_eq(tr("MENU_TITLE"), "Einstellungen")
	TranslationServer.set_locale("en")
	assert_eq(tr("MENU_TITLE"), "Settings", "EN-Text vorhanden")


func test_atomic_rename_overwrites_existing_file() -> void:
	# Plan 3.3: Speichern per Temp-Datei + Umbenennen muss auch unter Windows
	# eine bestehende Datei ersetzen. Läuft in der CI zusätzlich auf windows-latest.
	var target: String = "user://rename_test.json"
	var tmp: String = "user://rename_test.json.tmp"
	_write(target, "alt")
	_write(tmp, "neu")
	var err: Error = DirAccess.rename_absolute(tmp, target)
	assert_eq(err, OK, "rename über bestehende Datei")
	assert_eq(FileAccess.get_file_as_string(target), "neu")
	assert_false(FileAccess.file_exists(tmp))
	DirAccess.remove_absolute(target)


func _write(path: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()
