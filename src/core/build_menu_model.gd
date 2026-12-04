class_name BuildMenuModel
extends RefCounted
## Fabrik-Umbau Paket A: Daten des Q-Menüs (`docs/PLAN_FABRIK_UMBAU.md` 2.1 Punkt 1) ohne Nodes.
## Eine Karte je Teil einer Kategorie ([BuildPalette.CATEGORIES]): Name, Preis des nächsten Stücks,
## gesperrt mit dem Knoten, der es freischaltet, dazu „braucht → liefert“ mit Rate je Minute aus dem
## Standard-Rezept (Maschinen), Strombedarf bzw. Leistung und Größe in Metern. Dieselben Zeilen
## nutzt das Schild am Fadenkreuz ([method flow_of]).

## Keys der Strom-Zeile ([method power_line]).
const POWER_NEEDS: String = "BUILD_MENU_POWER"
const POWER_HAND: String = "BUILD_MENU_POWER_HAND"
const POWER_NONE: String = "BUILD_MENU_NO_POWER"
const POWER_PLANT: String = "BUILD_MENU_PLANT_KW"


## Eine Zeile „Gut, Menge je Minute“.
class Rate:
	extends RefCounted
	var item: String = ""
	var per_min: float = 0.0


## Eine Karte des Menüs.
class Card:
	extends RefCounted
	var entry: BuildPalette.Entry = null
	var type: String = ""
	var size_m: Vector2i = Vector2i.ZERO
	var power_kw: int = 0
	## Key der Strom-Zeile ([method BuildMenuModel.power_line]).
	var power_key: String = ""
	## Standard-Rezept (leer bei Teilen ohne Rezept), was es braucht und was es liefert.
	var recipe: String = ""
	var needs: Array[Rate] = []
	var gives: Array[Rate] = []

	func has_flow() -> bool:
		return not needs.is_empty() or not gives.is_empty()


## Karten, die zum Suchtext [param query] passen (alle Kategorien, ohne Groß/Klein): zuerst der
## Name des Teils, danach Teile, deren Rezepte ein Gut dieses Namens brauchen oder liefern („Brett“
## findet das Sägewerk). [param tr_fn] übersetzt einen Key. Leerer Suchtext liefert nichts.
static func search(
	defs: Defs, state: GameState, works: FactoryWorks, query: String, tr_fn: Callable
) -> Array[Card]:
	var q: String = query.strip_edges().to_lower()
	var by_name: Array[Card] = []
	var by_recipe: Array[Card] = []
	if q == "":
		return by_name
	for cat: int in BuildPalette.category_count():
		for c: Card in cards(defs, state, works, cat):
			var e: BuildPalette.Entry = c.entry
			var shown: String = e.label if e.label != "" else str(tr_fn.call(e.name_key))
			if shown.to_lower().contains(q):
				by_name.append(c)
			elif _recipe_matches(defs, state, c.type, q, tr_fn):
				by_recipe.append(c)
	by_name.append_array(by_recipe)
	return by_name


static func _recipe_matches(
	defs: Defs, state: GameState, type: String, q: String, tr_fn: Callable
) -> bool:
	for r: RecipeBook.Entry in RecipeBook.for_machine(defs, state, type):
		if str(tr_fn.call(BuildText.recipe_key(r.id))).to_lower().contains(q):
			return true
		for l: RecipeBook.Line in r.ins + r.all_outs():
			if str(tr_fn.call(BuildText.item_key(l.item))).to_lower().contains(q):
				return true
	return false


## Namen (IDs) der Kategorien in Reiter-Reihenfolge.
static func categories() -> PackedStringArray:
	var out: PackedStringArray = []
	for c: int in BuildPalette.category_count():
		out.append(BuildPalette.category_id(c))
	return out


## Karten der Kategorie [param cat].
static func cards(defs: Defs, state: GameState, works: FactoryWorks, cat: int) -> Array[Card]:
	var out: Array[Card] = []
	for e: BuildPalette.Entry in BuildPalette.entries(defs, state, works, cat):
		out.append(card_of(defs, state, e))
	return out


## Karte zum Eintrag [param e] (Blaupausen und Boden-Werkzeuge ohne Teil-Daten).
static func card_of(defs: Defs, state: GameState, e: BuildPalette.Entry) -> Card:
	var c: Card = Card.new()
	c.entry = e
	c.type = e.type
	var fd: DefsFactory3.Factory3Def = defs.factory3
	var def: DefsFactory3.PartDef = fd.part(e.type) if fd != null else null
	if def == null:
		return c
	c.size_m = def.size * int(DefsFactory3.CELL_M)
	c.power_kw = def.power_kw
	c.power_key = power_line(def)
	var rec: DefsFactory3.RecipeDef = standard_recipe(defs, state, def)
	if rec != null:
		c.recipe = rec.id
		c.needs = rates_of(fd, rec.in_goods, rec.in_qty, rec.cycle_ticks)
		c.gives = rates_of(fd, rec.out_goods, rec.out_qty, rec.cycle_ticks)
		c.gives.append_array(rates_of(fd, rec.side_goods, rec.side_qty, rec.cycle_ticks))
	return c


## Standard-Rezept einer Maschine: das erste freigeschaltete, sonst das erste überhaupt; null bei
## Teilen ohne Rezept.
static func standard_recipe(
	defs: Defs, state: GameState, def: DefsFactory3.PartDef
) -> DefsFactory3.RecipeDef:
	if not def.is_machine():
		return null
	var all: Array[DefsFactory3.RecipeDef] = defs.factory3.recipes_for(def.id)
	if all.is_empty():
		return null
	var first: String = FactoryUnlocks.first_recipe(defs, state, def.id)
	var found: DefsFactory3.RecipeDef = defs.factory3.recipe(first) if first != "" else null
	return found if found != null else all[0]


## Raten je Minute einer Güterliste ([param qty] je Zyklus von [param cycle_ticks] Takten).
static func rates_of(
	fd: DefsFactory3.Factory3Def, goods: PackedStringArray, qty: PackedInt32Array, cycle_ticks: int
) -> Array[Rate]:
	var out: Array[Rate] = []
	if cycle_ticks <= 0:
		return out
	for i: int in goods.size():
		var r: Rate = Rate.new()
		r.item = goods[i]
		r.per_min = float(qty[i]) * 60.0 * float(fd.tick_hz) / float(cycle_ticks)
		out.append(r)
	return out


## Zeile „braucht → liefert“ eines Teils im Bestand mit seinem Rezept ([param recipe]; leer = das
## Standard-Rezept). Leere Listen bei Teilen ohne Rezept.
static func flow_of(
	defs: Defs, state: GameState, def: DefsFactory3.PartDef, recipe: String
) -> Card:
	var c: Card = Card.new()
	c.type = def.id
	var rec: DefsFactory3.RecipeDef = defs.factory3.recipe(recipe) if recipe != "" else null
	if rec == null:
		rec = standard_recipe(defs, state, def)
	if rec == null:
		return c
	var fd: DefsFactory3.Factory3Def = defs.factory3
	c.recipe = rec.id
	c.needs = rates_of(fd, rec.in_goods, rec.in_qty, rec.cycle_ticks)
	c.gives = rates_of(fd, rec.out_goods, rec.out_qty, rec.cycle_ticks)
	c.gives.append_array(rates_of(fd, rec.side_goods, rec.side_qty, rec.cycle_ticks))
	return c


## Key der Strom-Zeile eines Teils: Kraftwerke nennen ihre Leistung, Maschinen ihren Bedarf, alle
## anderen „kein Strombedarf“. Heute wertet es nur `power_kw` aus; der Koordinator ergänzt beim
## Merge mit Paket B die Zeile „Handbetrieb möglich“ (Feld `unpowered_pct`, Plan 2.7).
static func power_line(def: DefsFactory3.PartDef) -> String:
	if def.is_plant():
		return POWER_PLANT if def.power_kw > 0 else POWER_NONE
	if def.power_kw > 0:
		return POWER_HAND if def.unpowered_pct > 0 else POWER_NEEDS
	return POWER_NONE
