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


## M5.5 Teil 4: Figuren, Tiere, Harvester und Kettenglieder der Belegschaft sind im Export (samt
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
		CrewMachines.BULLDOZER,
		CrewMachines.FORWARDER,
		CrewMachines.LOGGING_TRUCK,
	]
	for animal: String in CrewFigures.ANIMALS.values():
		models.append(animal)
	models.append(CrewChains.SEGMENT)
	models.append(CrewChains.SEGMENT_FAR)
	models.append(CrewChains.SHACKLE)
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
		for link: String in [
			"res://assets/models/chain/anchor_chain_link.glb",
			"res://assets/models/chain/anchor_chain_link_far.glb",
		]:
			assert_ne(
				_excluded(link, filters), "", "%s: %s (Einzelglied) ungenutzt" % [section, link]
			)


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
		BaseBuildings.DIR + "buildings/windsock.glb",
		BaseBuildings.DIR + "buildings/helipad.glb",
		"res://assets/models/trees/tree_emergent_far.glb",
		"res://assets/models/aircraft/helicopter.glb",
		"res://assets/models/spacecraft/orbital_shuttle.glb",
		Settlement.DIR + "town_billboard.glb",
		Settlement.DIR + "road_straight_8m.glb",
		Settlement.DIR + "prop_street_lamp.glb",
		# M5.7 Teil 2b: Handholz (Stamm, Händlerstand, Trage, Handkarren).
		HandLogView.LOG_MODEL,
		HandLogView.TRADER_MODEL,
		CarryView.CARRIER_MODEL,
		CarryView.CART_MODEL,
	]:
		_with_dependencies(m, needed)
	# M5.7 Teil 3: das Werk in der Welt (alle Bauteile mit Fern-Modell, Güter, Werksgelände).
	for m: String in _factory_models():
		_with_dependencies(m, needed)
	# Playtest-Runde 2, Paket W: alle begehbaren Gebäude des Interior-Kits samt Fern-Stufe.
	var lay: InteriorLayout = InteriorLayout.shared()
	assert_eq(lay.models.size(), 13, "Interior-Kit und Gym-Halle geladen")
	for key: String in lay.models:
		var im: InteriorLayout.Model = lay.models[key]
		var dir: String = im.dir if im.dir != "" else Settlement.INTERIOR_DIR
		_with_dependencies(dir + im.file, needed)
		_with_dependencies(dir + im.far_file, needed)
	# M5.10 Teil B4: die sechs Gym-Geräte.
	for key: String in GymLayout.shared().by_model:
		_with_dependencies(GymLayout.DIR + key + ".glb", needed)
	# Paket W2: das Wasserfall-Set am Nebenfluss (Kante, Fälle, Becken, Klippen, Lianen, Steine).
	var trib: Tributary = Terrain.shared(ForestRenderer.LAYOUT_SEED).trib
	var kit_models: Dictionary[String, bool] = {}
	for piece: Dictionary in JungleWater.pieces(trib):
		kit_models[str(piece["model"])] = true
	assert_gt(kit_models.size(), 6, "Wasserfall-Set vollständig")
	for model: String in kit_models:
		_with_dependencies(JungleWater.KIT % model, needed)
	for section: String in cfg.get_sections():
		if section.ends_with(".options"):
			continue
		var filters: PackedStringArray = _filters(cfg, section)
		for path: String in needed:
			assert_eq(_excluded(path, filters), "", "%s: %s im Export" % [section, path])
		var include: String = str(cfg.get_value(section, "include_filter", ""))
		assert_true(include.contains(InteriorLayout.MANIFEST.trim_prefix("res://")), "Manifest")
		assert_true(include.contains(GymLayout.MANIFEST.trim_prefix("res://")), "Gym-Manifest")
		for unused: String in [
			"res://assets/models/town/road_curve_8m.glb",
			# Paket W: die geschlossenen Originale sind durch das Interior-Kit ersetzt.
			"res://assets/models/town/town_admin.glb",
			"res://assets/models/buildings/watchtower.glb",
			"res://assets/models/buildings/garage_hangar.glb",
			"res://assets/models/build/house/house_wall.glb",
			# Feierabend-Kit und ungenutzte Teile des Werk-Kits (Etagen Teil 6, Bier später).
			"res://assets/models/factory/belt_lift.glb",
			"res://assets/models/factory/water_pump.glb",
			"res://assets/models/power/coal_mine.glb",
			"res://assets/models/goods/good_coal.glb",
			"res://assets/models/tools/drinks/beer_bottle_full.glb",
			"res://assets/models/vehicles/tanker_truck.glb",
			"res://assets/models/props/corporate/pr_board.glb",
			"res://assets/models/trees/burnt/log_burnt.glb",
			"res://assets/vendor/polypizza/helicopter_PolyByGoogle_CC-BY.glb",
			"res://assets/vendor/kenney_nature/tree_fat.glb",
			"res://assets/vendor/quaternius_nature/CommonTree_5.gltf",
			# Paket W2: ungenutzte Teile des Dschungel-Kits.
			"res://assets/models/nature/log_bridge.glb",
			"res://assets/models/nature/sloth_hanging.glb",
			"res://assets/models/nature/liana_curtain_4.glb",
		]:
			assert_ne(_excluded(unused, filters), "", "%s: %s ungenutzt" % [section, unused])


## Alle Modelle, die [FactoryView] laden kann: Bauteile (auch Kurve und Fern-Variante), Güter
## und Los-Ränge, Werksgelände, Rampen-Lkw.
func _factory_models() -> PackedStringArray:
	var defs: Defs = Defs.load_file()
	var out: PackedStringArray = []
	var models: PackedStringArray = [
		"factory/belt_curve",
		FactoryView.BEACON_MODEL,
		FactoryView.SIGN_MODEL,
		FactoryView.BOTTLENECK_MODEL,
		FactoryView.FENCE_MODEL,
		FactoryView.GATE_MODEL,
		FactoryView.TRUCK_MODEL,
	]
	for k: int in range(1, 4):
		models.append(FactoryView.PILE_MODEL % k)
	for k: int in range(1, 6):
		models.append("goods/lot_rank%d" % k)
	for m: DefsFactory.PartDef in defs.factory.parts:
		models.append(m.model)
	for it: DefsFactory.ItemDef in defs.factory.items:
		if it.model != "":
			models.append(it.model)
	for model: String in models:
		for far: bool in [false, true]:
			if FactoryMeshes.exists(model, far):
				out.append(FactoryMeshes.path_of(model, far))
	return out


## Die Manifeste (Empties für Rauch und Schild) liegen im include_filter.
func test_presets_keep_factory_manifests() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK)
	for section: String in cfg.get_sections():
		if section.ends_with(".options"):
			continue
		var include: String = str(cfg.get_value(section, "include_filter", ""))
		for dir: String in ["factory", "power", "yard"]:
			assert_true(
				include.contains("assets/models/%s/manifest.json" % dir),
				"%s: Manifest %s im Export" % [section, dir]
			)


## Playtest-Runde 2, Paket A: Die genutzten Hero-Fahrzeuge und die Spielfigur sind samt
## Paletten im Export; Fern-Varianten, Hero-Rückezug/-Holz-Lkw (Crews nutzen die Basismodelle)
## und der Händler (kommt mit dem Shop) bleiben draußen.
func test_presets_keep_hero_vehicles_and_character() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK)
	var amap: AssetMap = AssetMap.load_file()
	var needed: Dictionary[String, bool] = {}
	for id: String in VehicleModels.ROLES:
		var model: String = amap.role(VehicleModels.ROLES[id]).model
		assert_string_contains(model, "_hero/", "%s: Hero-Modell" % id)
		_with_dependencies(model, needed)
	_with_dependencies(amap.role(VehicleModels.CHARACTER_ROLE).model, needed)
	assert_true(needed.has("res://assets/models/character/player_build_palette.png"))
	for section: String in cfg.get_sections():
		if section.ends_with(".options"):
			continue
		var filters: PackedStringArray = _filters(cfg, section)
		for path: String in needed:
			assert_eq(_excluded(path, filters), "", "%s: %s im Export" % [section, path])
		for unused: String in [
			"res://assets/models/vehicles_hero/pickup_hero_far.glb",
			"res://assets/models/aircraft_hero/cargo_jet_hero_far.glb",
			"res://assets/models/spacecraft_hero/space_glider_hero_far.glb",
			"res://assets/models/vehicles_hero/forwarder_hero.glb",
			"res://assets/models/vehicles_hero/logging_truck_hero.glb",
			"res://assets/models/merchant/merchant.glb",
		]:
			assert_ne(_excluded(unused, filters), "", "%s: %s ungenutzt" % [section, unused])


## Playtest-Runde 2, Paket A (User: „beim Fahren höre ich nichts“): Jede Datei des Motortons
## (Schichten aller Antriebe, Reifen, Wind, Hupe) ist im Export, lädt als Schleife und ist laut
## genug. Gegenprobe am echten Paket: `scripts/verify.sh` exportiert es und prüft es mit
## `tools/check_export_audio.gd`.
func test_presets_keep_engine_audio() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK)
	var paths: PackedStringArray = AudioCues.engine_paths()
	assert_gte(paths.size(), 9, "Schichten, Reifen, Wind, Hupe")
	for section: String in cfg.get_sections():
		if section.ends_with(".options"):
			continue
		var filters: PackedStringArray = _filters(cfg, section)
		for path: String in paths:
			assert_eq(_excluded(path, filters), "", "%s: %s im Export" % [section, path])
	for path: String in paths:
		assert_true(ResourceLoader.exists(path), path)
		if path.ends_with(".wav") and not path.ends_with("horn.wav"):
			var w: AudioStreamWAV = load(path) as AudioStreamWAV
			assert_ne(w.loop_mode, AudioStreamWAV.LOOP_DISABLED, "%s: im Import geloopt" % path)


## Playtest-Runde 2, Paket Q (H4): Die Ego-Hand (Feierabend-Set) hält die Ego-Werkzeuge und ist
## samt Palette in jedem Export; die übrigen Teile des Sets bleiben bis zu ihrem Einbau draußen.
func test_presets_keep_ego_hand() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK)
	var needed: Dictionary[String, bool] = {}
	_with_dependencies(ToolHand.MODEL, needed)
	assert_true(needed.has("res://assets/models/tools/hands/hand_right_build_palette.png"))
	for section: String in cfg.get_sections():
		if section.ends_with(".options"):
			continue
		var filters: PackedStringArray = _filters(cfg, section)
		for path: String in needed:
			assert_eq(_excluded(path, filters), "", "%s: %s im Export" % [section, path])
		for unused: String in [
			"res://assets/models/tools/drinks/beer_bottle_full.glb",
			"res://assets/models/tools/smoking/cigarette.glb",
		]:
			assert_ne(_excluded(unused, filters), "", "%s: %s ungenutzt" % [section, unused])
