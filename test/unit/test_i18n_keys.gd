extends GutTest
## Übersetzungs-Keys (Plan 4.2 Schritt 4): Jeder in balance.json referenzierte Key muss
## in data/i18n/strings.csv stehen und einen deutschen Text haben. Seit Playtest-Runde 2 (A4)
## hat jeder Key auch einen eigenständigen englischen Text ohne Platzhalter-Markierung.

const CSV_PATH: String = "res://data/i18n/strings.csv"
## Schalter ohne Zahl: Wort, das die Beschreibung nennen muss.
const SWITCH_TOKENS: Dictionary[String, String] = {
	Defs.EFFECT_HAULER_ACCESS: "träger",
	DefsProgress.FX_AUTO_PICKUP: "aufgenommen",
	DefsProgress.FX_SHOP_HOTLINE: "bestellungen",
	DefsProgress.FX_MOBILE_STAND: "verkaufsstand",
}
## Dynamisch zusammengesetzte Keys (Präfix + ID aus Code oder balance.json).
const DYNAMIC_PREFIXES: PackedStringArray = [
	# Gym-Minigames: Stempel-Texte je Stufe und Variante ([GymControl]).
	"GYM_RATE_",
	"GYM_GAME_HINT_",
	"GYM_GAME_NOTE_",
	"BENCH_SCN_",
	"MENU_GFX_",
	"LICENSE_SECTION_",
	"HIRE_",
	"TICKER_FACTORY_",
	# Annahmestellen setzen (B11): Gründe der Ablehnung aus [IntakeCommands] bzw. [WorldIntakes].
	"INTAKE_ERR_",
	# Bau-Modus (M5.9 Paket UI): Namen aus Teile-, Rezept- und Waren-IDs ([BuildText]), Gründe,
	# Gruppen, Engpässe, Tutorial-Schritte, Märkte und Maschinenstatus aus Code-Tabellen.
	"BUILD_REASON_",
	"BUILD_BN_",
	"RECIPE_",
	"CARD_MARKET_",
	"PART_",
	"ITEM_",
	"MACHINE_STATUS_",
	# Große Karte (M6 Teil 4): Merkmal-Arten, Flächen, Linien und Markierungsarten aus
	# Code-Tabellen ([MapModel], [MapMarkers]).
	"MAP_KIND_",
	"MAP_ZONE_",
	"MAP_LINE_",
	"MAP_MARK_",
	# Personal (M6 Teil 3): Ablehnungsgründe, Aufgaben- und Art-Namen ([StaffPanel], [MapCanvas]).
	"STAFF_ERR_",
	"STAFF_TASK_",
	"STAFF_KIND_",
	# HR-Tafel: Ablehnungsgründe ([HrPanel]).
	"HR_ERR_",
	# Kasino: Sprüche des Croupiers ([CasinoDealerLines]), Ablehnungsgründe ([CasinoText]),
	# Meldungen an der Tür ([BaseStations]) und Feldnamen des Roulette ([CasinoRouletteView]).
	"CASINO_DEALER_",
	"CASINO_ERR_",
	"ROOM_NOTICE_",
	# Basis-Licht: Ablehnungsgründe des Leuchtmittel-Kaufs ([BaseStations]).
	"BASE_NOTICE_",
	"CASINO_RL_DOZEN_",
	"CASINO_RL_LOW",
	"CASINO_RL_HIGH",
	"CASINO_RL_EVEN",
	"CASINO_RL_ODD",
	"CASINO_BJ_RESULT_",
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
	assert_eq(tr("PROD_P1_NAME"), "Termiten-Trupp")
	assert_eq(tr("TOOL_TOOTHPICK_NAME"), "Zahnstocher")


## Erwartete Textbausteine (klein geschrieben) für einen Effekt: Faktor 2 = „doppelt“,
## 0,5 = „hälfte“, sonst die Abweichung von 1 in Prozent (1,6 → „60 %“, 0,75 → „25 %“),
## click_rate_pct direkt (0,01 → „1 %“), carry_stage als „6 stämme“.
func _effect_token(fx: Defs.EffectDef, defs: Defs) -> String:
	# Handholz (M5.7 Teil 2): Trage-Stufe als Stammzahl.
	if fx.type == Defs.EFFECT_CARRY_STAGE:
		return "%d stämme" % defs.hand_logs.capacity(int(fx.value))
	# Logistik und Forst (M5.8 B2): Schalter ohne Zahl, Notabholung in Minuten; Charakter (M5.8):
	# Zuschläge als Anzahl.
	# Fabrik-Pfad: Freischaltung ohne Zahl.
	if fx.type == DefsProgress.FX_FACTORY_UNLOCK:
		return ""
	if SWITCH_TOKENS.has(fx.type):
		return SWITCH_TOKENS[fx.type]
	var counted: Dictionary[String, String] = {
		Defs.EFFECT_RUSH_AFTER_ADD: "%d minuten",
		Defs.EFFECT_PRODUCER_SLOTS_ADD: "%d plätze",
		DefsProgress.FX_CARRY_ADD: "%d stämme",
		DefsProgress.FX_LEVEL_CAP_ADD: "%d stufen",
	}
	if counted.has(fx.type):
		var n: int = (
			roundi(fx.value / 60.0) if fx.type == Defs.EFFECT_RUSH_AFTER_ADD else roundi(fx.value)
		)
		return counted[fx.type] % n
	return _factor_token(fx.value)


func _factor_token(v: float) -> String:
	if is_equal_approx(v, 2.0):
		return "doppelt"
	if is_equal_approx(v, 0.5):
		return "hälfte"
	return _pct(absf(v - 1.0) * 100.0)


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
			assert_true(
				token == "" or text.contains(token),
				"%s: „%s“ fehlt im Text: %s" % [u.id, token, text]
			)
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


## Playtest-Runde 2 (A4): Jede Zeile hat genau drei Spalten (ein ungeschütztes Komma verschiebt
## sonst den Text in eine fremde Spalte), DE und EN sind nicht leer, und kein EN-Text trägt
## noch eine Platzhalter-Markierung.
func test_every_row_has_german_and_english_text() -> void:
	var rows: Dictionary[String, PackedStringArray] = _read_csv()
	assert_gt(rows.size(), 800, "plausible Anzahl Zeilen")
	var bad: PackedStringArray = []
	for key: String in rows:
		var row: PackedStringArray = rows[key]
		if row.size() != 3:
			bad.append("%s: %d Spalten" % [key, row.size()])
			continue
		if row[1].strip_edges() == "":
			bad.append("%s: DE leer" % key)
		var en: String = row[2]
		if en.strip_edges() == "":
			bad.append("%s: EN leer" % key)
		var low: String = en.to_lower()
		if low.contains("placeholder") or low.contains("[en") or low.contains("todo"):
			bad.append("%s: EN-Platzhalter: %s" % [key, en])
	assert_eq(bad, PackedStringArray(), "Zeilen mit fehlendem oder Platzhalter-Text")


func _format_specs(text: String) -> PackedStringArray:
	var re: RegEx = RegEx.create_from_string("%(?:%|[-0-9.]*[sdfx])")
	var out: PackedStringArray = []
	for m: RegExMatch in re.search_all(text):
		out.append(m.get_string())
	out.sort()
	return out


## DE und EN nutzen dieselben Format-Platzhalter (%s, %d, %02d, %%): sonst bricht `tr(k) % args`
## in einer Sprache mit einem Fehler ab oder zeigt Rohtext.
func test_format_specifiers_match_between_languages() -> void:
	var rows: Dictionary[String, PackedStringArray] = _read_csv()
	var bad: PackedStringArray = []
	for key: String in rows:
		var row: PackedStringArray = rows[key]
		if row.size() == 3 and _format_specs(row[1]) != _format_specs(row[2]):
			bad.append("%s: %s / %s" % [key, _format_specs(row[1]), _format_specs(row[2])])
	assert_eq(bad, PackedStringArray(), "abweichende Format-Platzhalter")


## Die EN-Beschreibungen sind eigenständig formuliert, nennen aber dieselben Effektwerte wie DE:
## jede Prozentzahl (mit Punkt statt Komma), „doppelt“ als twice/double, „Hälfte“ als half.
func test_english_descriptions_name_the_same_effects() -> void:
	var defs: Defs = Defs.load_file()
	var rows: Dictionary[String, PackedStringArray] = _read_csv()
	var items: Array[Defs.UpgradeDef] = []
	items.append_array(defs.upgrades)
	var re_de: RegEx = RegEx.create_from_string("(\\d+(?:,\\d+)?)\\s%")
	var re_en: RegEx = RegEx.create_from_string("(\\d+(?:\\.\\d+)?)\\s?%")
	var checked: int = 0
	for u: Defs.UpgradeDef in items:
		if u.desc_key == "" or not rows.has(u.desc_key):
			continue
		var de: String = rows[u.desc_key][1].replace(char(0xA0), " ").to_lower()
		var en: String = rows[u.desc_key][2].replace(char(0xA0), " ").to_lower()
		var de_pct: PackedStringArray = []
		for m: RegExMatch in re_de.search_all(de):
			de_pct.append(m.get_string(1).replace(",", "."))
		var en_pct: PackedStringArray = []
		for m: RegExMatch in re_en.search_all(en):
			en_pct.append(m.get_string(1))
		de_pct.sort()
		en_pct.sort()
		assert_eq(en_pct, de_pct, "%s: Prozentwerte EN %s / DE %s" % [u.id, en_pct, de_pct])
		if de.contains("doppelt"):
			assert_true(
				en.contains("twice") or en.contains("doubl"), "%s: EN nennt die Verdopplung" % u.id
			)
		if de.contains("hälfte"):
			assert_true(en.contains("half"), "%s: EN nennt die Hälfte" % u.id)
		checked += 1
	assert_gt(checked, 50, "plausible Anzahl geprüfter Beschreibungen")


## EN wird nicht übersetzt, sondern neu geschrieben: Längere Sätze dürfen nicht wortgleich mit DE
## sein (Eigennamen wie „Schleswig-Holstein“ oder „Grande Nation“ sind kürzer als 20 Zeichen).
func test_english_is_not_a_copy_of_german() -> void:
	var rows: Dictionary[String, PackedStringArray] = _read_csv()
	var same: PackedStringArray = []
	for key: String in rows:
		var row: PackedStringArray = rows[key]
		if row.size() == 3 and row[1] == row[2] and row[1].length() >= 20:
			same.append(key)
	assert_eq(same, PackedStringArray(), "EN-Text wortgleich mit DE")


func test_english_resolves_through_translation_server() -> void:
	TranslationServer.set_locale("en")
	assert_eq(tr("PROD_P1_NAME"), "Termite Crew")
	assert_false(tr("TICKER_FIRE_02").to_lower().contains("placeholder"), "Ticker auf Englisch")
	assert_ne(tr("TICKER_FIRE_02"), "TICKER_FIRE_02", "Key aufgelöst")
	TranslationServer.set_locale("de")
