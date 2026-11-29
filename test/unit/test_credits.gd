extends GutTest
## Mitwirkende und Lizenzen (M5 Schritt 5): data/credits.json ist gültig, erfasst jede
## Asset-Datei, enthält die CC-BY-Pflichtnennungen (Kevin MacLeod, poly.pizza) und passt zu
## docs/CREDITS.md.

const CREDITS_MD: String = "res://docs/CREDITS.md"


func _all_files(dir_path: String, out: PackedStringArray) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_all_files(dir_path.path_join(sub), out)
	for f: String in dir.get_files():
		if not f.ends_with(".import") and not f.ends_with(".uid"):
			out.append(dir_path.path_join(f))


func test_file_is_valid() -> void:
	var c: Credits = Credits.load_file()
	assert_true(c.is_valid(), str(c.errors))
	assert_gt(c.entries.size(), 40, "plausible Anzahl Einträge")
	for sid: String in Credits.SECTION_IDS:
		assert_false(c.section(sid).is_empty(), "Abschnitt %s gefüllt" % sid)


func test_every_asset_file_is_credited() -> void:
	var c: Credits = Credits.load_file()
	var files: PackedStringArray = []
	_all_files("res://assets", files)
	assert_gt(files.size(), 500, "Asset-Dateien gefunden")
	var missing: PackedStringArray = []
	for f: String in files:
		# Nachweis- und Hinweisdateien (CREDITS*.txt, README.md) sind selbst Credits.
		var note: bool = f.get_file().begins_with("CREDITS") or f.get_file() == "README.md"
		if c.entry_for(f) == null and not note:
			missing.append(f)
	assert_eq(missing, PackedStringArray(), "ohne Eintrag in data/credits.json")


func test_cc_by_attributions() -> void:
	var c: Credits = Credits.load_file()
	var by: Array[Credits.Entry] = c.attributions()
	assert_eq(
		by.size(),
		33,
		"6 Stücke Kevin MacLeod + 7 poly.pizza-Modelle + 20 poly.pizza Fabrik/Logistik"
	)
	var macleod: int = 0
	for e: Credits.Entry in by:
		assert_ne(e.attribution, "", "%s: Pflichtnennung" % e.title)
		assert_true(e.attribution.contains(e.title), "%s: Titel in der Nennung" % e.title)
		if e.author.begins_with("Kevin MacLeod"):
			macleod += 1
			assert_eq(e.license, Credits.LICENSE_BY4)
			assert_true(
				e.attribution.contains(
					"Licensed under Creative Commons: By Attribution 4.0 License"
				),
				"Wortlaut von incompetech"
			)
		else:
			assert_eq(e.license, Credits.LICENSE_BY3)
			assert_true(e.attribution.contains("poly.pizza"), "%s: Plattform genannt" % e.title)
			assert_true(e.attribution.contains(e.author), "%s: Urheber genannt" % e.title)
	assert_eq(macleod, 6)
	# Jede Datei mit „CC-BY“ im Namen gehört zu einem CC-BY-Eintrag.
	var files: PackedStringArray = []
	_all_files("res://assets/vendor/polypizza", files)
	_all_files("res://assets/vendor/polypizza_factory", files)
	for f: String in files:
		if f.get_file().contains("CC-BY"):
			var e: Credits.Entry = c.entry_for(f)
			assert_true(e != null and e.needs_attribution(), "%s als CC BY erfasst" % f)


func test_incompetech_text_matches_user_credits() -> void:
	# Windows-Checkout (core.autocrlf) liefert CRLF; verglichen wird der Text, nicht die Zeilenenden.
	var text: String = (
		FileAccess
		. get_file_as_string("res://assets/audio/CREDITS_incompetech.txt")
		. replace("\r\n", "\n")
	)
	assert_ne(text, "")
	for e: Credits.Entry in Credits.load_file().section("music"):
		if e.needs_attribution():
			assert_true(text.contains(e.attribution), "%s wörtlich wie geliefert" % e.title)


func test_fonts_carry_ofl_text() -> void:
	var c: Credits = Credits.load_file()
	var paths: PackedStringArray = c.license_files()
	assert_eq(paths.size(), 2, "Fredoka und Baloo 2")
	for p: String in paths:
		var t: String = FileAccess.get_file_as_string(p)
		assert_true(t.contains("SIL OPEN FONT LICENSE"), "OFL-Volltext in %s" % p)


func test_matches_docs_credits() -> void:
	var md: String = FileAccess.get_file_as_string(CREDITS_MD)
	assert_ne(md, "", "docs/CREDITS.md lesbar")
	var c: Credits = Credits.load_file()
	for e: Credits.Entry in c.entries:
		if e.author_key != "":
			continue
		var short: String = e.author.get_slice(" (", 0)
		assert_true(md.contains(short), "Urheber %s auch in docs/CREDITS.md" % short)
	assert_true(md.contains("data/credits.json"), "CREDITS.md verweist auf die Spieldaten")


func test_validator_rejects_bad_entries() -> void:
	var good: Dictionary = {
		"title": "T",
		"author": "A",
		"license": "CC0 1.0",
		"license_url": "https://x",
		"url": "https://y",
		"files": ["assets/x/*"],
	}
	var ok: Credits = Credits.parse({"version": 1, "sections": [{"id": "sfx", "entries": [good]}]})
	assert_true(ok.is_valid(), str(ok.errors))
	assert_true(ok.entries[0].covers("res://assets/x/a.ogg"))
	assert_false(ok.entries[0].covers("res://assets/y/a.ogg"))
	var cases: Array[Dictionary] = []
	var e1: Dictionary = good.duplicate()
	e1["license"] = "CC BY-NC 4.0"
	cases.append(e1)
	var e2: Dictionary = good.duplicate()
	e2["license"] = "CC BY 4.0"
	cases.append(e2)
	var e3: Dictionary = good.duplicate()
	e3["colour"] = "grün"
	cases.append(e3)
	var e4: Dictionary = good.duplicate()
	e4.erase("files")
	cases.append(e4)
	var e5: Dictionary = good.duplicate()
	e5["license"] = "SIL OFL 1.1"
	cases.append(e5)
	var e6: Dictionary = good.duplicate()
	e6["title_key"] = "X"
	cases.append(e6)
	for i: int in cases.size():
		var c: Credits = Credits.parse(
			{"version": 1, "sections": [{"id": "sfx", "entries": [cases[i]]}]}
		)
		assert_false(c.is_valid(), "Fall %d abgewiesen" % i)
	assert_false(Credits.parse([]).is_valid(), "keine Wurzel")
	assert_false(Credits.parse({"version": 2, "sections": []}).is_valid(), "Version")
	assert_false(
		Credits.parse({"version": 1, "sections": [{"id": "x", "entries": [good]}]}).is_valid(),
		"unbekannter Abschnitt"
	)
