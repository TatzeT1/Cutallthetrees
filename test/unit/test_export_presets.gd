extends GutTest
## Export-Presets (M3 Teil D): Die Drittanbieter-Pakete unter assets/vendor/ sind zum großen
## Teil ungenutzt (~200 MB). Die Presets schließen ungenutzte Pakete und Modellfamilien über
## exclude_filter aus; dieser Test stellt sicher, dass dabei kein Modell der Asset-Schicht
## (data/asset_map.json) und keine seiner Abhängigkeiten (Texturen, Puffer) verloren geht.

const PRESETS: String = "res://export_presets.cfg"


func _filters(cfg: ConfigFile, section: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for f: String in str(cfg.get_value(section, "exclude_filter", "")).split(","):
		var t: String = f.strip_edges()
		if t != "":
			out.append(t)
	return out


func _excluded(path: String, filters: PackedStringArray) -> String:
	var rel: String = path.trim_prefix("res://")
	for f: String in filters:
		if rel.matchn(f) or path.matchn(f) or path.get_file().matchn(f):
			return f
	return ""


## Datei und alle Abhängigkeiten (rekursiv) als res://-Pfade.
func _with_dependencies(path: String, seen: Dictionary[String, bool]) -> void:
	if seen.has(path):
		return
	seen[path] = true
	for dep: String in ResourceLoader.get_dependencies(path):
		var p: String = dep.get_slice("::", 2) if dep.contains("::") else dep
		if p.begins_with("uid://"):
			p = ResourceUID.get_id_path(ResourceUID.text_to_id(p))
		if p.begins_with("res://"):
			_with_dependencies(p, seen)


func test_presets_keep_every_asset_map_model() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK, "export_presets.cfg lesbar")
	var amap: AssetMap = AssetMap.load_file()
	assert_true(amap.is_valid(), "asset_map.json gültig")
	var needed: Dictionary[String, bool] = {}
	for model: String in amap.model_paths():
		_with_dependencies(model, needed)
	assert_gt(needed.size(), amap.model_paths().size(), "Abhängigkeiten gefunden (Texturen)")
	var presets: int = 0
	for section: String in cfg.get_sections():
		if section.ends_with(".options"):
			continue
		presets += 1
		var filters: PackedStringArray = _filters(cfg, section)
		assert_true(
			filters.has("assets/vendor/quaternius_medieval/*"),
			"%s: ungenutzte Pakete ausgeschlossen" % section
		)
		for path: String in needed:
			var hit: String = _excluded(path, filters)
			assert_eq(hit, "", "%s: %s wird von '%s' ausgeschlossen" % [section, path, hit])
	assert_gte(presets, 2, "Windows und Linux")


func test_filter_matching_examples() -> void:
	var filters: PackedStringArray = [
		"assets/vendor/quaternius_nature/Plant_1.*", "assets/vendor/kenney_car/*"
	]
	assert_ne(_excluded("res://assets/vendor/quaternius_nature/Plant_1.gltf", filters), "")
	assert_eq(_excluded("res://assets/vendor/quaternius_nature/Plant_1_Big.gltf", filters), "")
	assert_ne(_excluded("res://assets/vendor/kenney_car/truck.glb", filters), "")


## M5 (Ton, Lizenzen): Jede Datei, die der Ton braucht, die Menü-Schrift und die Lizenzdaten
## bleiben im Export; die OFL-Texte stehen im include_filter (keine Ressourcen); ungenutzte
## neue Pakete (bis M5.5) sind ausgeschlossen.
func test_presets_keep_audio_fonts_and_licenses() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK)
	var needed: PackedStringArray = AudioCues.all_paths()
	needed.append(MenuStyle.FONT_FILE)
	needed.append(Credits.PATH)
	for section: String in cfg.get_sections():
		if section.ends_with(".options"):
			continue
		var filters: PackedStringArray = _filters(cfg, section)
		for path: String in needed:
			var hit: String = _excluded(path, filters)
			assert_eq(hit, "", "%s: %s wird von '%s' ausgeschlossen" % [section, path, hit])
		var include: String = str(cfg.get_value(section, "include_filter", ""))
		assert_true(include.contains("assets/fonts/OFL-*.txt"), "%s: OFL-Texte im Export" % section)
		assert_true(include.contains("data/*.json"), "%s: credits.json im Export" % section)
		for unused: String in [
			"res://assets/vendor/polypizza/axe_Quaternius_CC0.glb",
			"res://assets/audio/sfx/helicopter_aquinn.ogg",
			"res://assets/audio/sfx/loops_rubberduck/rain.ogg",
		]:
			assert_ne(_excluded(unused, filters), "", "%s: %s ungenutzt" % [section, unused])


## M5.5 Teil 4: Figuren, Mechs, Harvester und Drohne der Belegschaft sind im Export (samt
## Texturen), die übrigen Quaternius-Figuren nicht.
func test_presets_keep_crew_models() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK)
	var needed: Dictionary[String, bool] = {}
	var models: PackedStringArray = [
		CrewFigures.WORKER_MALE,
		CrewFigures.WORKER_FEMALE,
		CrewFigures.SUIT_MALE,
		CrewFigures.SUIT_FEMALE,
		CrewFigures.HARVESTER,
		CrewFigures.DRONE,
		CrewMachines.BULLDOZER,
		CrewMachines.FORWARDER,
		CrewMachines.LOGGING_TRUCK,
	]
	models.append_array(CrewFigures.MECHS)
	for m: String in models:
		_with_dependencies(m, needed)
	for section: String in cfg.get_sections():
		if section.ends_with(".options"):
			continue
		var filters: PackedStringArray = _filters(cfg, section)
		for path: String in needed:
			assert_eq(_excluded(path, filters), "", "%s: %s im Export" % [section, path])
		var unused: String = "res://assets/vendor/quaternius_characters/Chef_Male.gltf"
		assert_ne(_excluded(unused, filters), "", "%s: ungenutzte Figur ausgeschlossen" % section)


## M5.5 Teil 5: Die Comic-Grafiken des HUD und der Wachstumsstrategie sind im Export, die
## Holzwirtschaft-Icons (noch ungenutzt) nicht. Seit M5.6b ist das Titelbild (Hauptmenü) dabei.
func test_presets_keep_ui_art() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK)
	var needed: PackedStringArray = [
		SkillTreeView.BG_PATH,
		SkillTreeView.SIGN_PATH,
		StumpBar.BAR_PATH,
		TickerBubble.BUBBLE_PATH,
		ClipboardView.BOARD_PATH,
		SkillIcons.ICON_DIR + "p1.png",
		SkillIcons.HUD_DIR + "capital.png",
		SkillIcons.FALLBACK_DIR + "vehicle.svg",
	]
	needed.append_array(PackedStringArray(TitleScreen.BG_PATHS))
	for section: String in cfg.get_sections():
		if section.ends_with(".options"):
			continue
		var filters: PackedStringArray = _filters(cfg, section)
		for path: String in needed:
			assert_eq(_excluded(path, filters), "", "%s: %s im Export" % [section, path])
		for unused: String in ["res://assets/ui/factory_icons/item_log.png"]:
			assert_ne(_excluded(unused, filters), "", "%s: %s ungenutzt" % [section, unused])


## M5.5b: Die eigenen Modelle des Users (Bäume, Fahrzeuge, Maschinen, Werkzeuge, Gebäude) sind im
## Export, die noch ungenutzten Sets (Werkssiedlung, Bausets) und die ersetzten Paket-Modelle
## (poly.pizza-Fahrzeuge, Kenney-/Quaternius-Bäume) nicht.
func test_presets_keep_own_models_and_drop_replaced() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK)
	var needed: Dictionary[String, bool] = {}
	for m: String in [
		ToolModels.AXE_BASIC,
		ToolModels.AXE_STEEL,
		ToolModels.CHAINSAW,
		ToolModels.TABLET,
		"res://assets/models/tools/ladder/toothpick.glb",
		"res://assets/models/tools/ladder/chainsaw.glb",
		BaseBuildings.DIR + "log_yard.glb",
		BaseBuildings.DIR + "garage_hangar.glb",
		BaseBuildings.DIR + "windsock.glb",
		"res://assets/models/trees/tree_emergent_far.glb",
		"res://assets/models/aircraft/helicopter.glb",
		"res://assets/models/spacecraft/orbital_shuttle.glb",
		Settlement.DIR + "town_admin.glb",
		Settlement.DIR + "road_straight_8m.glb",
		Settlement.DIR + "prop_street_lamp.glb",
		# M5.7 Teil 2b: Handholz (Stamm, Händlerstand, Trage, Handkarren).
		HandLogView.LOG_MODEL,
		HandLogView.TRADER_MODEL,
		CarryView.CARRIER_MODEL,
		CarryView.CART_MODEL,
	]:
		_with_dependencies(m, needed)
	for section: String in cfg.get_sections():
		if section.ends_with(".options"):
			continue
		var filters: PackedStringArray = _filters(cfg, section)
		for path: String in needed:
			assert_eq(_excluded(path, filters), "", "%s: %s im Export" % [section, path])
		for unused: String in [
			"res://assets/models/town/road_curve_8m.glb",
			"res://assets/models/build/house/house_wall.glb",
			# Feierabend- und Werk-Kit: erst ab M5.7/M6 im Spiel.
			"res://assets/models/factory/sawmill.glb",
			"res://assets/models/goods/good_planks.glb",
			"res://assets/models/yard/rank_sign.glb",
			"res://assets/models/tools/drinks/beer_bottle_full.glb",
			"res://assets/models/vehicles/tanker_truck.glb",
			"res://assets/models/props/corporate/pr_board.glb",
			"res://assets/models/trees/burnt/log_burnt.glb",
			"res://assets/vendor/polypizza/helicopter_PolyByGoogle_CC-BY.glb",
			"res://assets/vendor/kenney_nature/tree_fat.glb",
			"res://assets/vendor/quaternius_nature/CommonTree_5.gltf",
		]:
			assert_ne(_excluded(unused, filters), "", "%s: %s ungenutzt" % [section, unused])
