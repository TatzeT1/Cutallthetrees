class_name BuildPalette
extends RefCounted
## Hotbar des Bau-Modus (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2): neun Gruppen auf den
## Tasten 1 bis 9, in jeder Gruppe die Bauteile des Werks. Gesperrte Teile bleiben sichtbar
## (grau, mit Hinweis auf den Knoten, der sie freischaltet; [BuildText.lock_hint]). Die Bandstücke
## Kurve, Rampe, Lift und Brücke stehen nicht in der Hotbar: sie entstehen beim Ziehen eines
## Bands ([FactoryBuild.plan_belt_ex]). Reine Logik ohne Nodes.

## Vorsilbe der Blaupausen-Einträge ("bp:<Platz>") in [member Entry.type].
const BP_PREFIX: String = "bp:"
## Index der Gruppe „Blaupausen“ und Knoten, der sie freischaltet.
const GROUP_BLUEPRINTS: int = 8
const BLUEPRINTS_NODE: String = "blueprints"
## Gruppen in der Reihenfolge der Tasten 1 bis 9.
const GROUPS: Array[Dictionary] = [
	{"id": "logistics", "parts": ["belt", "splitter", "merger", "splitter_overflow", "sorter"]},
	{"id": "wood", "parts": ["intake", "sawmill", "chipper", "debarker"]},
	{"id": "furniture", "parts": ["glue_kitchen", "carpentry", "paint", "board_press"]},
	{"id": "paper", "parts": ["pulp", "print", "nursery", "bourse"]},
	{
		"id": "fuel",
		"parts":
		[
			"charcoal_kiln",
			"briquette_press",
			"pellet",
			"pyrolysis_plant",
			"gas_holder",
			"fuel_bunker"
		]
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
			"power_node"
		]
	},
	{"id": "storage", "parts": ["storage_s", "storage_l", "truck_station"]},
	{
		"id": "foundations",
		"parts": ["foundation", "ramp", "stairs", "stairs_tall", "railing", "@level", "@clear"]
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

	func is_blueprint() -> bool:
		return slot >= 0


static func group_count() -> int:
	return GROUPS.size()


## ID der Gruppe [param group] (z. B. "logistics").
static func group_id(group: int) -> String:
	return GROUPS[clampi(group, 0, GROUPS.size() - 1)]["id"]


## Gruppe, in der [param type] steht (Bandstücke gehören zur Logistik; −1 = in keiner).
static func group_of(type: String) -> int:
	if type.begins_with(BP_PREFIX):
		return GROUP_BLUEPRINTS
	for g: int in GROUPS.size():
		if (GROUPS[g]["parts"] as Array).has(type):
			return g
	return 0 if type.begins_with("belt") or type == "bridge" else -1


## Einträge der Gruppe [param group] für den Spielstand [param state] ([param works] liefert den
## Bestand für die Stückpreise und das Blaupausen-Buch, darf null sein).
static func entries(defs: Defs, state: GameState, works: FactoryWorks, group: int) -> Array[Entry]:
	var out: Array[Entry] = []
	var fd: DefsFactory3.Factory3Def = defs.factory3
	if fd == null or group < 0 or group >= GROUPS.size():
		return out
	if group == GROUP_BLUEPRINTS:
		return _blueprint_entries(defs, state, works)
	var open: Callable = FactoryUnlocks.check(defs, state)
	for t: Variant in GROUPS[group]["parts"] as Array:
		var type: String = t
		if BuildPreviewGround.is_ground_tool(type):
			out.append(_ground_entry(fd, type, open))
			continue
		var def: DefsFactory3.PartDef = fd.part(type)
		if def == null:
			continue
		var e: Entry = Entry.new()
		e.type = type
		e.name_key = BuildText.part_key(type)
		e.unlock_id = def.unlock
		e.unlocked = open.call(type, 1)
		var owned: int = works.map.count_type(type) if works != null else 0
		e.price = FactoryBuild.unit_price(fd, type, owned)
		out.append(e)
	return out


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
