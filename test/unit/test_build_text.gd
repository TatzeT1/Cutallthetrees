extends GutTest
## Texte des Bau-Modus (M5.9 Paket UI): jeder Ablehnungsgrund der Befehle hat einen Key und einen
## deutschen wie englischen Text, ebenso Teile, Rezepte, Waren, Gruppen und Maschinenstatus;
## jeder Freischalt-Knoten der Fabrik lässt sich auf einen Knoten im Pfad oder eine Veredelung
## zurückführen (Hinweis an gesperrten Teilen).

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func after_each() -> void:
	TranslationServer.set_locale("de")


func _translated(key: String, locale: String) -> bool:
	TranslationServer.set_locale(locale)
	return tr(key) != key and tr(key).strip_edges() != ""


func test_reasons_cover_all_command_reasons() -> void:
	var emitted: PackedStringArray = [
		FactoryMap.OCCUPIED,
		FactoryMap.NO_LAND,
		FactoryMap.UNEVEN,
		FactoryMap.LIMIT,
		FactoryMap.LOCKED,
		FactoryMap.TOO_EXPENSIVE,
		FactoryMap.INVALID,
		FactoryBuild.TOO_LONG,
		FactoryBuild.NO_PATH,
		FactoryBuild.NO_RAMP_ROOM,
		FactoryBuild.CANNOT_CROSS,
		FactoryBuildCmds.LOADED,
		FactoryBuildCmds.CHANGED,
		FactoryBuildCmds.NOT_FOUND,
		FactoryBuildCmds.BAD_TYPE,
		FactoryBlueprint.EMPTY,
		FactoryBlueprint.TOO_BIG,
		FactoryBlueprint.TOO_MANY,
		FactoryBlueprint.BAD_SLOT,
		FactoryWorks.NOTHING,
		CommandResult.NOT_POSSIBLE,
		BuildPreview.FOUNDATION_BELOW,
		BuildPreview.OVERHANG,
		BuildBeltLink.NO_PORT,
		BuildBeltLink.NO_OUTPUT,
	]
	for r: String in emitted:
		assert_true(BuildText.REASONS.has(r), "Grund ohne Text: %s" % r)


func test_every_reason_has_german_and_english_text() -> void:
	for r: String in BuildText.REASONS:
		var key: String = BuildText.reason_key(r)
		assert_eq(key, "BUILD_REASON_" + r.to_upper())
		assert_true(_translated(key, "de"), "DE fehlt: %s" % key)
		assert_true(_translated(key, "en"), "EN fehlt: %s" % key)


func test_part_descriptions_exist_for_the_new_parts() -> void:
	TranslationServer.set_locale("de")
	for type: String in ["sorter", "storage_s", "truck_station", "foundation", "chipper"]:
		var key: String = BuildText.part_desc_key(type)
		assert_ne(tr(key), key, "Beschreibung fehlt: %s" % key)


func test_reason_key_edge_cases() -> void:
	assert_eq(BuildText.reason_key(""), "", "kein Grund, kein Text")
	assert_eq(BuildText.reason_key("gibt_es_nicht"), "BUILD_REASON_NOT_POSSIBLE")


func test_uneven_text_names_foundation_or_bulldozer() -> void:
	TranslationServer.set_locale("de")
	assert_true(tr(BuildText.reason_key("uneven")).contains("Fundament oder Bulldozer"))


func test_glyph_has_a_shape_per_kind_of_reason() -> void:
	assert_eq(BuildText.glyph_of(""), BuildText.GLYPH_OK)
	assert_eq(BuildText.glyph_of("locked"), BuildText.GLYPH_LOCK)
	assert_eq(BuildText.glyph_of("too_expensive"), BuildText.GLYPH_MONEY)
	assert_eq(BuildText.glyph_of("uneven"), BuildText.GLYPH_STEEP)
	assert_eq(BuildText.glyph_of("occupied"), BuildText.GLYPH_BLOCK)
	assert_eq(BuildText.glyph_of("no_path"), BuildText.GLYPH_BAD)
	assert_eq(BuildText.glyph_of(BuildPreview.FOUNDATION_BELOW), BuildText.GLYPH_BLOCK)
	assert_eq(BuildText.glyph_of(BuildPreview.OVERHANG), BuildText.GLYPH_BLOCK)


func test_parts_recipes_items_groups_and_status_are_translated() -> void:
	var fd: DefsFactory3.Factory3Def = defs.factory3
	var missing: PackedStringArray = []
	var keys: PackedStringArray = []
	for p: DefsFactory3.PartDef in fd.parts:
		keys.append(BuildText.part_key(p.id))
	for r: DefsFactory3.RecipeDef in fd.recipes:
		keys.append(BuildText.recipe_key(r.id))
	for it: DefsFactory3.ItemDef in fd.items:
		keys.append(BuildText.item_key(it.id))
	for c: int in BuildPalette.category_count():
		keys.append(BuildText.category_key(BuildPalette.category_id(c)))
	for st: String in FactorySim.STATUS_NAMES:
		keys.append(BuildText.status_key(st))
	for key: String in keys:
		for loc: String in ["de", "en"]:
			if not _translated(key, loc):
				missing.append("%s (%s)" % [key, loc])
	assert_eq(missing, PackedStringArray(), "fehlende Texte")


func test_every_unlock_resolves_to_a_node_or_refinement() -> void:
	var unresolved: PackedStringArray = []
	for id: String in defs.factory3.unlocks:
		var src: Dictionary = BuildText.unlock_source(defs, id)
		if src["kind"] == "":
			unresolved.append(id)
	assert_eq(unresolved, PackedStringArray(), "Freischaltung ohne Knoten")


func test_lock_hint_names_the_node() -> void:
	TranslationServer.set_locale("de")
	var hint: String = BuildText.lock_hint(defs, "sorter", tr)
	assert_true(hint.contains(tr("FAB_SORTER_NAME")), hint)
	assert_true(hint.contains("Pfad Fabrik"), hint)
	TranslationServer.set_locale("en")
	assert_true(BuildText.lock_hint(defs, "sorter", tr).contains(tr("FAB_SORTER_NAME")))
	assert_eq(BuildText.lock_hint(defs, "", tr), tr("BUILD_LOCK_UNKNOWN"))
