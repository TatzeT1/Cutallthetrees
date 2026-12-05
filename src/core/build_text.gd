class_name BuildText
extends RefCounted
## Übersetzungs-Keys und Namen des Bau-Modus (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2, 7.3):
## Ablehnungsgrund -> Key `BUILD_REASON_*` und Symbol, Teile- und Rezeptnamen, Hinweis auf den
## Knoten im Pfad „Fabrik“, der ein gesperrtes Teil freischaltet. Reine Logik ohne Nodes; die
## Texte selbst stehen in `data/i18n/strings.csv`.

## Alle Gründe, die Bau-Befehle und Vorschau liefern ([FactoryMap], [FactoryBuild],
## [FactoryBuildCmds], [FactoryBlueprint], [FactoryWorks], [CommandResult]).
const REASONS: PackedStringArray = [
	"occupied",
	"no_land",
	"uneven",
	"locked",
	"limit",
	"too_expensive",
	"invalid",
	"too_long",
	"no_path",
	"no_ramp_room",
	"cannot_cross",
	"loaded",
	"changed",
	"not_found",
	"bad_type",
	"empty",
	"too_big",
	"too_many",
	"bad_slot",
	"nothing",
	"not_possible",
	"foundation_below",
	"overhang",
	"no_port",
	"no_output",
	"carries",
	"no_support",
	"ceiling",
	"door",
	"fixed",
]
## Keys der Maschinenstatus aus [constant FactorySim.STATUS_NAMES].
const STATUS_KEYS: Dictionary[String, String] = {
	"idle": "MACHINE_STATUS_IDLE",
	"running": "MACHINE_STATUS_RUNNING",
	"missing": "MACHINE_STATUS_MISSING_INPUT",
	"out_full": "MACHINE_STATUS_OUTPUT_BLOCKED",
	"wrong_item": "MACHINE_STATUS_WRONG_ITEM",
	"throttled": "MACHINE_STATUS_THROTTLED",
	"no_power": "MACHINE_STATUS_NO_POWER",
	"halted": "MACHINE_STATUS_HALTED",
}

## Namen der Kategorien des Q-Menüs ([BuildPalette.CATEGORIES]).
const CATEGORY_KEYS: Dictionary[String, String] = {
	"production": "BUILD_MENU_CAT_PRODUCTION",
	"logistics": "BUILD_MENU_CAT_LOGISTICS",
	"foundations": "BUILD_MENU_CAT_FOUNDATIONS",
	"power": "BUILD_MENU_CAT_POWER",
	"blueprints": "BUILD_MENU_CAT_BLUEPRINTS",
}

## Symbole der Ablehnungen (neben der Farbe, 7.2: „Form + Icon, nicht nur Farbe“).
const GLYPH_OK: String = "ok"
const GLYPH_BAD: String = "cross"
const GLYPH_LOCK: String = "lock"
const GLYPH_MONEY: String = "money"
const GLYPH_STEEP: String = "steep"
const GLYPH_BLOCK: String = "block"


## Key des Texts zum Grund (leer bei ""); unbekannte Gründe zeigen „nicht möglich“.
static func reason_key(reason: String) -> String:
	if reason == "":
		return ""
	return "BUILD_REASON_" + (reason if REASONS.has(reason) else "not_possible").to_upper()


## Symbol zum Grund: Haken, Schloss, Münze, Hang, Block oder Kreuz.
static func glyph_of(reason: String) -> String:
	match reason:
		"":
			return GLYPH_OK
		"locked":
			return GLYPH_LOCK
		"too_expensive":
			return GLYPH_MONEY
		"uneven", "no_ramp_room":
			return GLYPH_STEEP
		"occupied", "no_land", "limit", "loaded", "foundation_below", "overhang", "no_port", "no_output":
			return GLYPH_BLOCK
		"ceiling", "door", "fixed":
			return GLYPH_BLOCK
		"carries", "no_support":
			return GLYPH_BLOCK
	return GLYPH_BAD


## Key des Namens eines Bauteils (PART_<ID>_NAME).
static func part_key(type: String) -> String:
	return "PART_%s_NAME" % type.trim_prefix("@").to_upper()


## Key der Beschreibung eines Bauteils (PART_<ID>_DESC); nicht jedes Teil hat eine.
static func part_desc_key(type: String) -> String:
	return "PART_%s_DESC" % type.trim_prefix("@").to_upper()


## Key des Namens eines Rezepts (RECIPE_<ID>_NAME).
static func recipe_key(recipe: String) -> String:
	return "RECIPE_%s_NAME" % recipe.to_upper()


## Key des Namens eines Guts (ITEM_<ID>_NAME).
static func item_key(item: String) -> String:
	return "ITEM_%s_NAME" % item.to_upper()


## Key des Maschinenstatus, z. B. "running" -> MACHINE_STATUS_RUNNING (leer ohne Status).
static func status_key(status: String) -> String:
	return STATUS_KEYS.get(status, "")


## Key des Namens einer Kategorie des Q-Menüs (wörtlich, damit „keine toten Keys“ sie findet).
static func category_key(category_id: String) -> String:
	return CATEGORY_KEYS.get(category_id, "BUILD_MENU_CAT_PRODUCTION")


## Wer schaltet [param unlock_id] frei? {kind: "node" | "refinement" | "", name_key, id}; die
## Veredelungsstufen (Produktlinien) stehen im Shop, alle anderen Knoten im Pfad „Fabrik“.
static func unlock_source(defs: Defs, unlock_id: String) -> Dictionary:
	if unlock_id == "":
		return {"kind": "", "name_key": "", "id": ""}
	for u: Defs.UpgradeDef in defs.upgrades:
		if u.path != DefsProgress.PATH_FACTORY:
			continue
		for fx: Defs.EffectDef in u.effects:
			if fx.type == DefsProgress.FX_FACTORY_UNLOCK and fx.target == unlock_id:
				return {"kind": "node", "name_key": u.name_key, "id": u.id}
	for i: int in range(1, defs.refinements.size()):
		if defs.refinements[i].id == unlock_id:
			return {"kind": "refinement", "name_key": defs.refinements[i].name_key, "id": unlock_id}
	return {"kind": "", "name_key": "", "id": unlock_id}


## Hinweis für ein gesperrtes Teil: „Freigeschaltet durch Knoten ‚X‘“ (Knoten im Pfad „Fabrik“)
## bzw. „… durch die Veredelung ‚X‘“. [param tr_fn] übersetzt einen Key (Tests: Identität).
static func lock_hint(defs: Defs, unlock_id: String, tr_fn: Callable) -> String:
	var src: Dictionary = unlock_source(defs, unlock_id)
	var kind: String = src["kind"]
	if kind == "":
		return str(tr_fn.call("BUILD_LOCK_UNKNOWN"))
	var name: String = str(tr_fn.call(src["name_key"]))
	var template: String = str(
		tr_fn.call("BUILD_LOCK_NODE" if kind == "node" else "BUILD_LOCK_REFINEMENT")
	)
	return template % name if template.contains("%s") else template
