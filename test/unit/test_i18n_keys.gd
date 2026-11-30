extends GutTest
## Übersetzungs-Keys (Plan 4.2 Schritt 4): Jeder in balance.json referenzierte Key muss
## in data/i18n/strings.csv stehen und einen deutschen Text haben (EN darf bis M6 Platzhalter sein).

const CSV_PATH: String = "res://data/i18n/strings.csv"
## Dynamisch zusammengesetzte Keys (Präfix + ID aus Code oder balance.json).
const DYNAMIC_PREFIXES: PackedStringArray = [
	"BENCH_SCN_", "MENU_GFX_", "LICENSE_SECTION_", "TICKER_FORESTRY_"
]


func _read_csv() -> Dictionary[String, PackedStringArray]:
	var rows: Dictionary[String, PackedStringArray] = {}
	var f: FileAccess = FileAccess.open(CSV_PATH, FileAccess.READ)
	assert_not_null(f, "strings.csv lesbar")
	if f == null:
		return rows
	var header: PackedStringArray = f.get_csv_line()
	assert_eq(header, PackedStringArray(["keys", "de", "en"]), "Kopfzeile")
	while not f.eof_reached():
		var line: PackedStringArray = f.get_csv_line()
		if line.size() == 1 and line[0] == "":
			continue
		assert_false(rows.has(line[0]), "Key doppelt: %s" % line[0])
		rows[line[0]] = line
	return rows


func test_all_balance_keys_exist_in_csv() -> void:
	var defs: Defs = Defs.load_file()
	assert_true(defs.is_valid(), str(defs.errors))
	var rows: Dictionary[String, PackedStringArray] = _read_csv()
	var missing: PackedStringArray = []
	for key: String in defs.referenced_keys():
		if not rows.has(key):
			missing.append(key)
	assert_eq(missing, PackedStringArray(), "fehlende Keys in strings.csv")
	assert_gt(defs.referenced_keys().size(), 100, "plausible Anzahl Keys")


func test_balance_keys_have_german_text() -> void:
	var defs: Defs = Defs.load_file()
	var rows: Dictionary[String, PackedStringArray] = _read_csv()
	for key: String in defs.referenced_keys():
		if rows.has(key):
			var row: PackedStringArray = rows[key]
			assert_eq(row.size(), 3, "3 Spalten: %s" % key)
			assert_true(row.size() > 1 and row[1].strip_edges() != "", "DE-Text fehlt: %s" % key)


func test_keys_resolve_through_translation_server() -> void:
	TranslationServer.set_locale("de")
	assert_eq(tr("PROD_P1_NAME"), "Tagelöhner")
	assert_eq(tr("TOOL_TOOTHPICK_NAME"), "Zahnstocher")


## Erwartete Textbausteine (klein geschrieben) für einen Effekt: Faktor 2 = „doppelt“,
## 0,5 = „hälfte“, sonst die Abweichung von 1 in Prozent (1,6 → „60 %“, 0,75 → „25 %“),
## click_rate_pct direkt (0,01 → „1 %“), carry_stage als „6 stämme“, log_service als Aufschlag.
func _effect_token(fx: Defs.EffectDef, defs: Defs) -> String:
	# Handholz (M5.7 Teil 2): Trage-Stufe als Stammzahl, Abholservice nennt den Händler-Aufschlag.
	if fx.type == Defs.EFFECT_CARRY_STAGE:
		return "%d stämme" % defs.hand_logs.capacity(int(fx.value))
	if fx.type == Defs.EFFECT_LOG_SERVICE:
		return _pct((defs.hand_logs.hand_delivery_mult - 1.0) * 100.0)
	if fx.type == "click_rate_pct":
		return _pct(fx.value * 100.0)
	if is_equal_approx(fx.value, 2.0):
		return "doppelt"
	if is_equal_approx(fx.value, 0.5):
		return "hälfte"
	return _pct(absf(fx.value - 1.0) * 100.0)


func _pct(x: float) -> String:
	var r: float = snappedf(x, 0.1)
	var s: String = str(int(r)) if is_equal_approx(r, roundf(r)) else str(r).replace(".", ",")
	return s + " %"


## Die DE-Beschreibungen nennen Effektwerte im Klartext (Gag + Wirkung). Damit balance.json
## und strings.csv nicht auseinanderlaufen: Jeder Effekt muss im Text stehen, und jede
## Prozentangabe bzw. „doppelt“/„Hälfte“ im Text muss zu einem Effekt gehören.
func test_effect_numbers_in_descriptions_match_balance() -> void:
	var defs: Defs = Defs.load_file()
	var rows: Dictionary[String, PackedStringArray] = _read_csv()
	var items: Array[Defs.UpgradeDef] = []
	items.append_array(defs.upgrades)
	for c: Defs.ChoiceDef in defs.choices:
		items.append_array(c.options)
	var re: RegEx = RegEx.create_from_string("(\\d+(?:,\\d+)?)\\s%")
	var checked: int = 0
	for u: Defs.UpgradeDef in items:
		if u.desc_key == "" or not rows.has(u.desc_key):
			continue
		# Kleinschreibung, damit „Doppelte …“ am Satzanfang als „doppelt“ zählt.
		var text: String = rows[u.desc_key][1].replace(char(0xA0), " ").to_lower()
		var expected: PackedStringArray = []
		for fx: Defs.EffectDef in u.effects:
			var token: String = _effect_token(fx, defs)
			expected.append(token)
			assert_true(text.contains(token), "%s: „%s“ fehlt im Text: %s" % [u.id, token, text])
		for m: RegExMatch in re.search_all(text):
			var found: String = m.get_string(1) + " %"
			assert_true(found in expected, "%s: „%s“ passt zu keinem Effekt" % [u.id, found])
		for word: String in ["doppelt", "hälfte"]:
			if text.contains(word):
				assert_true(word in expected, "%s: „%s“ passt zu keinem Effekt" % [u.id, word])
		checked += 1
	assert_gt(checked, 50, "plausible Anzahl geprüfter Beschreibungen")


func _gd_files(dir_path: String, out: PackedStringArray) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_gd_files(dir_path.path_join(sub), out)
	for f: String in dir.get_files():
		if f.ends_with(".gd"):
			out.append(dir_path.path_join(f))


## M5: Jeder wörtliche Key in tr("…") unter src/ steht in strings.csv (kein hart codierter
## Text rutscht als „Key“ durch, kein Tippfehler zeigt im Spiel den Key statt des Texts).
func test_literal_keys_in_source_exist() -> void:
	var rows: Dictionary[String, PackedStringArray] = _read_csv()
	var re: RegEx = RegEx.create_from_string('\\btr\\("([A-Z][A-Z0-9_]+)"\\)')
	var files: PackedStringArray = []
	_gd_files("res://src", files)
	var found: int = 0
	var missing: PackedStringArray = []
	for path: String in files:
		var text: String = FileAccess.get_file_as_string(path)
		for m: RegExMatch in re.search_all(text):
			found += 1
			if not rows.has(m.get_string(1)):
				missing.append("%s: %s" % [path.get_file(), m.get_string(1)])
	assert_gt(found, 50, "Keys im Quelltext gefunden")
	assert_eq(missing, PackedStringArray(), "fehlende Keys")
	for key: String in [
		"MENU_TITLE", "MENU_VOL_MASTER", "MENU_VOL_MUSIC", "MENU_VOL_SFX", "MENU_VOL_AMBIENCE"
	]:
		assert_true(rows.has(key) and rows[key][1] != "", "%s mit DE-Text" % key)
	for sid: String in Credits.SECTION_IDS:
		assert_true(rows.has("LICENSE_SECTION_" + sid.to_upper()), "Abschnitt %s" % sid)
	for key: String in LicenseScreen.TAB_KEYS:
		assert_true(rows.has(key), key)


func _collect_text(dir: String, out: PackedStringArray) -> void:
	var d: DirAccess = DirAccess.open(dir)
	if d == null:
		return
	for f: String in d.get_files():
		if f.ends_with(".gd") or f.ends_with(".tscn") or f.ends_with(".json"):
			out.append(FileAccess.get_file_as_string(dir.path_join(f)))
	for sub: String in d.get_directories():
		_collect_text(dir.path_join(sub), out)


## Review-Fund (M5.5): keine toten Keys. Jeder Key steht wörtlich in src/, scenes/, data/ oder
## tools/ oder gehört zu einem dokumentierten dynamischen Präfix.
func test_no_dead_keys() -> void:
	var parts: PackedStringArray = []
	for dir: String in ["res://src", "res://scenes", "res://data", "res://tools"]:
		_collect_text(dir, parts)
	var blob: String = "\n".join(parts)
	var dead: PackedStringArray = []
	var rx: RegEx = RegEx.new()
	for key: String in _read_csv():
		var dynamic: bool = false
		for p: String in DYNAMIC_PREFIXES:
			dynamic = dynamic or key.begins_with(p)
		if dynamic:
			continue
		rx.compile("\\b" + key + "\\b")
		if rx.search(blob) == null:
			dead.append(key)
	assert_eq(dead, PackedStringArray(), "tote Keys in strings.csv")
