class_name BuildPalette
extends RefCounted
## Teile-Verzeichnis des Bau-Modus (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2, Fabrik-Umbau
## Paket A): fünf Kategorien für das Q-Menü (Produktion, Logistik, Fundamente, Strom, Blaupausen)
## und die Standardbelegung der Schnellleiste 1 bis 0. Gesperrte Teile bleiben sichtbar (grau, mit
## Hinweis auf den Knoten, der sie freischaltet; [BuildText.lock_hint]). Die Bandstücke Kurve,
## Rampe, Lift und Brücke stehen nicht im Verzeichnis: sie entstehen beim Ziehen eines Bands
## ([FactoryBuild.plan_belt_ex]). Reine Logik ohne Nodes.

## Vorsilbe der Blaupausen-Einträge ("bp:<Platz>") in [member Entry.type].
const BP_PREFIX: String = "bp:"
## Index der Kategorie „Blaupausen“ und Knoten, der sie freischaltet.
const CAT_BLUEPRINTS: int = 4
const BLUEPRINTS_NODE: String = "blueprints"
## Plätze der Schnellleiste (Tasten 1 bis 9 und 0).
const SLOT_COUNT: int = 10
## Standardbelegung der Schnellleiste (Fabrik-Umbau 2.1 Punkt 2).
const DEFAULT_SLOTS: PackedStringArray = [
	"belt",
	"intake",
	"sawmill",
	"storage_s",
	"splitter",
	"merger",
	"power_wood",
	"foundation",
	"ramp",
	"stairs",
]
## Kategorien in der Reihenfolge der Reiter im Q-Menü.
const CATEGORIES: Array[Dictionary] = [
	{
		"id": "production",
		"parts":
		[
			"intake",
			"sawmill",
			"chipper",
			"debarker",
			"glue_kitchen",
			"carpentry",
			"paint",
			"board_press",
			"pulp",
			"print",
			"nursery",
			"bourse",
			"charcoal_kiln",
			"briquette_press",
			"pellet",
			"pyrolysis_plant",
			"gas_holder",
			"fuel_bunker"
		]
	},
	{
		"id": "logistics",
		"parts":
		[
			"belt",
			"splitter",
			"merger",
			"splitter_overflow",
			"sorter",
			"storage_s",
			"storage_l",
			"sell_point",
			"truck_station"
		]
	},
	{
		"id": "foundations",
		"parts": ["foundation", "ramp", "stairs", "stairs_tall", "railing", "@level", "@clear"]
	},
	{
		"id": "power",
		"parts":
		[
			"power_wood",
			"power_diesel",
			"power_coal",
			"power_oil",
			"power_gas",
			"power_megablock",
			"power_node",
			"solar_panel_fake"
		]
	},
	{"id": "blueprints", "parts": []},
]


## Ein Eintrag der Hotbar.
class Entry:
	extends RefCounted
	## Bauteil-Typ oder "bp:<Platz>".
	var type: String = ""
	## Key des Namens; bei Blaupausen leer (dann gilt [member label]).
	var name_key: String = ""
	var label: String = ""
	var unlocked: bool = true
	## ID des Knotens, der den Eintrag freischaltet (leer = immer frei).
	var unlock_id: String = ""
	## Preis des nächsten Stücks (Blaupausen: 0).
	var price: float = 0.0
	## Blaupausen-Platz (−1 = Bauteil).
	var slot: int = -1
	## Gegenstand der Schnellleiste (Verbrauchsgut-ID; leer = Bauteil) und Anzahl im Inventar.
	var item: String = ""
	var count: int = 0

	func is_blueprint() -> bool:
		return slot >= 0

	func is_item() -> bool:
		return item != ""


static func category_count() -> int:
	return CATEGORIES.size()


## ID der Kategorie [param cat] (z. B. "logistics").
static func category_id(cat: int) -> String:
	return CATEGORIES[clampi(cat, 0, CATEGORIES.size() - 1)]["id"]


## Kategorie, in der [param type] steht (Bandstücke gehören zur Logistik; −1 = in keiner).
static func category_of(type: String) -> int:
	if type.begins_with(BP_PREFIX):
		return CAT_BLUEPRINTS
	for c: int in CATEGORIES.size():
		if (CATEGORIES[c]["parts"] as Array).has(type):
			return c
	return 1 if type.begins_with("belt") or type == "bridge" else -1


## true, wenn [param type] ein Teil des Verzeichnisses ist (auch Boden-Werkzeuge und Bandstücke).
static func is_known(defs: Defs, type: String) -> bool:
	if type.begins_with(BP_PREFIX):
		return slot_of(type) >= 0
	if BuildPreviewGround.is_ground_tool(type):
		return true
	return defs.factory3 != null and defs.factory3.part(type) != null and category_of(type) >= 0


## Einträge der Kategorie [param cat] für den Spielstand [param state] ([param works] liefert den
## Bestand für die Stückpreise und das Blaupausen-Buch, darf null sein).
static func entries(defs: Defs, state: GameState, works: FactoryWorks, cat: int) -> Array[Entry]:
	var out: Array[Entry] = []
	var fd: DefsFactory3.Factory3Def = defs.factory3
	if fd == null or cat < 0 or cat >= CATEGORIES.size():
		return out
	if cat == CAT_BLUEPRINTS:
		return _blueprint_entries(defs, state, works)
	var open: Callable = FactoryUnlocks.check(defs, state)
	for t: Variant in CATEGORIES[cat]["parts"] as Array:
		var e: Entry = _part_entry(fd, works, open, t as String)
		if e != null:
			out.append(e)
	return out


## Eintrag zu [param type] (Teil, Boden-Werkzeug oder "bp:<Platz>"); null, wenn es ihn nicht gibt.
## Bandstücke (Kurve, Rampe …) zeigen den Eintrag „belt“.
static func entry_for(defs: Defs, state: GameState, works: FactoryWorks, type: String) -> Entry:
	var fd: DefsFactory3.Factory3Def = defs.factory3
	if fd == null or type == "":
		return null
	if type.begins_with(BP_PREFIX):
		for e: Entry in _blueprint_entries(defs, state, works):
			if e.type == type:
				return e
		return null
	var key: String = "belt" if type.begins_with("belt") or type == "bridge" else type
	return _part_entry(fd, works, FactoryUnlocks.check(defs, state), key)


static func _part_entry(
	fd: DefsFactory3.Factory3Def, works: FactoryWorks, open: Callable, type: String
) -> Entry:
	if BuildPreviewGround.is_ground_tool(type):
		return _ground_entry(fd, type, open)
	var def: DefsFactory3.PartDef = fd.part(type)
	if def == null:
		return null
	var e: Entry = Entry.new()
	e.type = type
	e.name_key = BuildText.part_key(type)
	e.unlock_id = def.unlock
	e.unlocked = open.call(type, 1)
	var owned: int = works.map.count_type(type) if works != null else 0
	e.price = FactoryBuild.unit_price(fd, type, owned)
	return e


## Eintrag der Boden-Werkzeuge „Planieren“ und „Fläche räumen“ (Preis je Feld).
static func _ground_entry(fd: DefsFactory3.Factory3Def, type: String, open: Callable) -> Entry:
	var e: Entry = Entry.new()
	e.type = type
	e.name_key = BuildText.part_key(type)
	e.unlock_id = "foundation"
	e.unlocked = open.call("foundation", 1)
	e.price = fd.level_cost if type == BuildPreviewGround.TOOL_LEVEL else fd.clear_cost
	return e


static func _blueprint_entries(defs: Defs, state: GameState, works: FactoryWorks) -> Array[Entry]:
	var out: Array[Entry] = []
	if works == null:
		return out
	var open: bool = FactoryUnlocks.of(defs, state).has(BLUEPRINTS_NODE)
	for i: int in FactoryBlueprint.SLOTS:
		var bp: FactoryBlueprint = works.book.get_slot(i)
		if bp == null:
			continue
		var e: Entry = Entry.new()
		e.type = BP_PREFIX + str(i)
		e.label = bp.bp_name
		e.slot = i
		e.unlock_id = BLUEPRINTS_NODE
		e.unlocked = open
		out.append(e)
	return out


## Index von [param type] in [param list] (−1 = nicht enthalten).
static func index_of(list: Array[Entry], type: String) -> int:
	for i: int in list.size():
		if list[i].type == type:
			return i
	return -1


## Platz einer Blaupause aus "bp:<Platz>" (−1 sonst).
static func slot_of(type: String) -> int:
	if not type.begins_with(BP_PREFIX):
		return -1
	return int(type.substr(BP_PREFIX.length()))
