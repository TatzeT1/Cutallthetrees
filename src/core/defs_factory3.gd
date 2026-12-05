class_name DefsFactory3
extends RefCounted
## Schema 3 der Werksdaten (M5.9 Teil 1, Paket A; Konzept `docs/HOLZWIRTSCHAFT.md` 2, 3, 4, 6,
## 9.2, 9.8): der Abschnitt "factory3" von balance.json (der Altbestand F2 ist seit Paket B1 weg);
## die Item-Simulation (Paket B) und der Planungsrechner (Paket C) lesen diesen Abschnitt.
##
## Alles ist ganzzahlig, was später im Takt gerechnet wird: Zyklen in Takten
## ([member RecipeDef.cycle_ticks]), Mengen je Zyklus, Leistung in kW, Brennwert in MW·s, Längen
## in Einheiten (1 Feld = 240 E). Wert V und Holzanteil sind Gleitkomma (nur für den Erlös).
## Ports stehen in Metern relativ zur Mitte der Grundfläche (Front +Y, 1 Feld = 2 m, wie in den
## Modell-Manifesten); [method check_manifests] vergleicht sie mit den Empties der Modelle.
## Reine Logik ohne Nodes; Fehler landen in [member Defs.errors].

## Arten der Bauteile.
const KIND_BELT: String = "belt"
const KIND_SPLITTER: String = "splitter"
const KIND_OVERFLOW: String = "overflow"
const KIND_SORTER: String = "sorter"
const KIND_MERGER: String = "merger"
const KIND_MACHINE: String = "machine"
const KIND_PLANT: String = "plant"
const KIND_INTAKE: String = "intake"
const KIND_STORAGE: String = "storage"
const KIND_STATION: String = "station"
const KIND_NODE: String = "node"
const KIND_TANK: String = "tank"
const KIND_FOUNDATION: String = "foundation"
## Bauteil auf Fundament oder Gelände ohne Items (Rampe, Treppe, Geländer; Teil 6).
const KIND_PIECE: String = "piece"
## Arten von [constant KIND_PIECE] ([member PartDef.piece]).
const PIECE_RAMP: String = "ramp"
const PIECE_STAIRS: String = "stairs"
const PIECE_STAIRS_TALL: String = "stairs_tall"
const PIECE_RAILING: String = "railing"
const PIECES: PackedStringArray = [PIECE_RAMP, PIECE_STAIRS, PIECE_STAIRS_TALL, PIECE_RAILING]
const KINDS: PackedStringArray = [
	KIND_BELT,
	KIND_SPLITTER,
	KIND_OVERFLOW,
	KIND_SORTER,
	KIND_MERGER,
	KIND_MACHINE,
	KIND_PLANT,
	KIND_INTAKE,
	KIND_STORAGE,
	KIND_STATION,
	KIND_NODE,
	KIND_TANK,
	KIND_FOUNDATION,
	KIND_PIECE,
]
## Gruppe je Bauteil-Art für die Grenzen (leer = nur die Gesamtzahl "parts").
const KIND_GROUPS: Dictionary[String, String] = {
	"belt": "",
	"splitter": "nodes",
	"overflow": "nodes",
	"sorter": "nodes",
	"merger": "nodes",
	"machine": "machines",
	"plant": "machines",
	"intake": "nodes",
	"storage": "nodes",
	"station": "stations",
	"node": "",
	"tank": "",
	"foundation": "foundations",
	"piece": "pieces",
}
## Rollen der Güter: nur "sale" und "finance" werden gegen Holzanteil × Stufenpreis geprüft.
const ROLES: PackedStringArray = ["raw", "intermediate", "fuel", "sale", "finance"]
## Wohin ein unverbundener Nebenausgang führt.
const SINK_SPILL: String = "spill"
const SINK_FLARE: String = "flare"
## Port-Namen (Manifest-Empties); Eingänge zuerst. Feste Reihenfolge = Rangfolge in Listen.
const INPUT_PORTS: PackedStringArray = ["in", "in_2", "in_left", "in_side", "in_upper"]
const OUTPUT_PORTS: PackedStringArray = ["out_main", "out_left", "out_side", "out_upper"]
## Schlüssel der Grenzen (Reihenfolge fest).
const LIMIT_KEYS: PackedStringArray = [
	"parts",
	"machines",
	"items",
	"nodes",
	"stations",
	"trucks",
	"trains",
	"foundations",
	"blueprints",
	"blueprint_parts",
	"pieces",
]
## Anzahl der Stufen der Preisformel.
const STAGES: int = 10
## Größe eines Werksfelds in Metern.
const CELL_M: float = 2.0
## Toleranz beim Vergleich mit den Manifesten (m).
const MANIFEST_TOL: float = 0.05
## Bandhöhe der Ports (m, Ebene 0).
const PORT_HEIGHT: float = 0.8
## Erlaubte Abweichung des Werts V vom Produkt Holzanteil × Stufenpreis × Gewicht.
const VALUE_TOL: float = 0.3
const MAX_SIZE: int = 8

const TOP_KEYS: PackedStringArray = [
	"settings", "unlocks", "belts", "markets", "items", "recipes", "parts", "logistics"
]
const SETTING_KEYS: PackedStringArray = [
	"tick_hz",
	"cell_units",
	"min_gap_u",
	"chunk_cells",
	"lot_stems",
	"tag_steps_per_octave",
	"intake_buffer",
	"shift_steps",
	"shift_power_exp",
	"diesel_contracts",
	"spill_radius_m",
	"stage_price",
	"outsourcing",
	"active",
	"van_cost",
	"van_growth",
	"money_scale",
	"unlock_stage",
	"build",
	"limits",
]
const BUILD_KEYS: PackedStringArray = [
	"max_slope_cm",
	"max_slope_foundation_cm",
	"foundation_cm",
	"storey_cm",
	"max_level",
	"max_belt_path",
	"level_cost",
	"level_max_cm",
	"level_max_cells",
	"clear_cost",
]
const ITEM_KEYS: PackedStringArray = [
	"id", "stage", "wood", "value", "value_weight", "role", "fuel_mws", "model", "manifest"
]
const RECIPE_KEYS: PackedStringArray = [
	"id", "machine", "cycle_s", "in", "out", "side", "side_sink", "unlock"
]
const PART_KEYS: PackedStringArray = [
	"id",
	"kind",
	"size",
	"ports",
	"unlock",
	"model",
	"manifest",
	"group",
	"power_kw",
	"unpowered_pct",
	"base_cost",
	"cost_growth",
	"free_first",
	"lanes",
	"len_u",
	"levels",
	"port_dh_cm",
	"buffer",
	"stacks",
	"stack_size",
	"market",
	"radius_m",
	"fuels",
	"ash_every",
	"efficiency_pct",
	"diesel",
	"solar",
	"piece",
	"tube_fed",
]


## Ein Gut (Abschnitt 2.2).
class ItemDef:
	extends RefCounted
	var id: String = ""
	var stage: int = 0
	## Holzanteil (Stamm-Äquivalente je Einheit) und Wert V je Baum im Etikett.
	var wood: float = 0.0
	var value: float = 0.0
	## Wertgewicht der Formel V = wood × Stufenpreis × Gewicht (nur für die Prüfung).
	var value_weight: float = 1.0
	var role: String = "intermediate"
	## Brennwert in MW·s je Teil (0 = kein Brennstoff).
	var fuel_mws: int = 0
	var model: String = ""
	## false: Modell fehlt noch, kein Manifest-Abgleich.
	var manifest: bool = true
	## Index in der Datenreihenfolge (Rangfolge in Listen).
	var index: int = 0

	## Brennwert in kJ je Teil.
	func fuel_kj() -> int:
		return fuel_mws * 1000

	func is_finance() -> bool:
		return role == "finance"


## Ein Rezept (Abschnitt 2.1) mit ganzzahligen Mengen je Zyklus; Listen nach Güterindex sortiert.
class RecipeDef:
	extends RefCounted
	var id: String = ""
	var machine: String = ""
	## Zyklus in Takten (cycle_s × tick_hz).
	var cycle_ticks: int = 0
	var in_goods: PackedStringArray = []
	var in_qty: PackedInt32Array = []
	var out_goods: PackedStringArray = []
	var out_qty: PackedInt32Array = []
	var side_goods: PackedStringArray = []
	var side_qty: PackedInt32Array = []
	## "spill" (Reststoff-Haufen) oder "flare" (Fackel), wenn der Nebenausgang unverbunden ist.
	var side_sink: String = ""
	var unlock: String = ""

	## Menge von [param good] im Eingang (0 = nicht Zutat).
	func in_amount(good: String) -> int:
		var i: int = in_goods.find(good)
		return in_qty[i] if i >= 0 else 0

	## Eingang an zwei Ports (zwei verschiedene Zutaten).
	func has_in2() -> bool:
		return in_goods.size() >= 2


## Ein Bauteil (Abschnitt 3, 4, 6.2).
class PartDef:
	extends RefCounted
	var id: String = ""
	var kind: String = ""
	## Größe in Feldern (Front +Y, ungedreht).
	var size: Vector2i = Vector2i.ONE
	## Port-Name -> Lage in Metern relativ zur Mitte (ganzzahlig).
	var ports: Dictionary[String, Vector2i] = {}
	## Port-Name -> Höhe gegenüber der Bauebene in cm (Rampe, Lift, Brücke).
	var port_dh_cm: Dictionary[String, int] = {}
	## Spuren eines Band-Teils: je Spur [Eingangs-Port, Ausgangs-Port].
	var lanes: Array[PackedStringArray] = []
	var unlock: String = ""
	var model: String = ""
	var manifest: bool = true
	var group: String = ""
	## Strombedarf der Maschine bzw. Leistung des Kraftwerks in kW.
	var power_kw: int = 0
	## Fabrik-Umbau Paket B: Anteil der Leistung (0 bis 100), mit dem die Maschine OHNE Netz läuft
	## (Handbetrieb durch Praktikanten); 0 = ohne Strom Stillstand.
	var unpowered_pct: int = 0
	var base_cost: float = 0.0
	var cost_growth: float = 1.0
	var free_first: bool = false
	## Länge eines Band-Teils in Einheiten.
	var len_u: int = 0
	## Zahl der belegten Ebenen (Lift 2).
	var levels: int = 1
	## Puffer (Annahme: Lose, Station: Teile), Lager: Stapel und Stapelgröße.
	var buffer: int = 0
	var stacks: int = 0
	var stack_size: int = 0
	## Verkaufsstelle: Lager, das alles Ankommende am Markt [member market] verkauft ("" = normal).
	var market: String = ""
	## Kraftwerk / Verteilerkasten: Radius in m, Brennstoffe, Asche je n Teile, Wirkungsgrad in %.
	var radius_m: int = 0
	var fuels: PackedStringArray = []
	var ash_every: int = 0
	var efficiency_pct: int = 100
	var diesel: bool = false
	## Fake-Solar (Satire, `docs/HOLZWIRTSCHAFT.md` 6.2): Kraftwerk ohne Leistung und Brennstoff.
	var solar: bool = false
	## Art eines [constant KIND_PIECE] ([constant PIECES]), sonst leer.
	var piece: String = ""
	## Quelle der Röhre (Paket B3, Teil `chute`): eine Annahme, die ihre Lose aus [Tube] bekommt.
	var tube_fed: bool = false
	var index: int = 0

	func is_belt() -> bool:
		return kind == KIND_BELT

	## Fundament oder Bauteil: trägt kein Item und gehört nicht in den Item-Graphen.
	func is_structure() -> bool:
		return kind == KIND_FOUNDATION or kind == KIND_PIECE

	func is_machine() -> bool:
		return kind == KIND_MACHINE

	## Verkaufsstelle: Lager mit Markt (verkauft alles, was ankommt).
	func is_sell_point() -> bool:
		return kind == KIND_STORAGE and market != ""

	func is_plant() -> bool:
		return kind == KIND_PLANT

	## Verteiler (Weiche, Überlaufweiche, Sortierweiche, Zusammenführung).
	func is_distributor() -> bool:
		return (
			kind == KIND_SPLITTER
			or kind == KIND_OVERFLOW
			or kind == KIND_SORTER
			or kind == KIND_MERGER
		)

	## Knoten des Item-Graphen: alles mit Ports außer Bändern.
	func is_node() -> bool:
		return not is_belt() and not ports.is_empty()

	## Höhe des Ports [param port] gegenüber der Bauebene in cm.
	func port_dh(port: String) -> int:
		return port_dh_cm.get(port, 0)


## Ein Band-Ausbau (Abschnitt 4.1).
class BeltDef:
	extends RefCounted
	var mk: int = 1
	## Tempo in Einheiten je Takt.
	var speed_u: int = 0
	var unlock: String = ""


## Ein Markt (Abschnitt 5.1).
class MarketDef:
	extends RefCounted
	var id: String = ""
	## Faktor für Finanzwaren (Stufe ≥ 4).
	var finance_factor: float = 1.0
	var takes_log: bool = false
	var unlock: String = ""


## Der Abschnitt "factory3".
class Factory3Def:
	extends RefCounted
	var enabled: bool = false
	var tick_hz: int = 10
	var cell_units: int = 240
	var min_gap_u: int = 60
	var chunk_cells: int = 32
	var lot_stems: int = 12
	var tag_steps_per_octave: int = 8
	var intake_buffer: int = 200
	var shift_steps: PackedInt32Array = [100]
	var shift_power_exp: float = 1.6
	var diesel_contracts: PackedInt32Array = []
	var spill_radius_m: int = 50
	var stage_price: PackedFloat64Array = []
	var outsourcing: PackedFloat64Array = []
	## Paket D: Fabrik F3 läuft im Spiel (true) statt des alten Werkspfads ([Factory]).
	var active: bool = false
	## Lieferwagen: Preis des ersten und Wachstum je weiterem (Abschnitt 4.4, Geldskala M5.8).
	var van_cost: float = 375.0
	var van_growth: float = 1.25
	## Geldskala des Werks: Faktor auf das Geld je P₀-Einheit der Warenwerte (Eichung).
	var money_scale: float = 1.0
	## Knoten-ID -> Veredelungsstufe, ab der er gilt (vorläufig, bis der Pfad "Fabrik" ihn liefert).
	var unlock_stage: Dictionary[String, int] = {}
	var max_slope_cm: int = 50
	var max_slope_foundation_cm: int = 200
	var foundation_cm: int = 100
	var storey_cm: int = 500
	var max_level: int = 4
	var max_belt_path: int = 64
	## Planieren: Preis je Feld, größte Aufschüttung (cm) und größte Fläche (Felder je Seite).
	var level_cost: float = 0.4
	var level_max_cm: int = 200
	var level_max_cells: int = 16
	## Fläche räumen: Preis je Feld.
	var clear_cost: float = 0.1
	## Grenzen in Reihenfolge von [constant LIMIT_KEYS].
	var limits: PackedInt32Array = []
	var unlocks: PackedStringArray = []
	var items: Array[ItemDef] = []
	var recipes: Array[RecipeDef] = []
	var parts: Array[PartDef] = []
	var belts: Array[BeltDef] = []
	var markets: Array[MarketDef] = []
	## Händler-Bucht, Hafen und Schiff (M5.11 Teil 1).
	var logistics: DefsLogistics.LogisticsDef = DefsLogistics.LogisticsDef.new()
	var _item_idx: Dictionary[String, int] = {}
	var _part_idx: Dictionary[String, int] = {}
	var _recipe_idx: Dictionary[String, int] = {}

	func item(id: String) -> ItemDef:
		var i: int = _item_idx.get(id, -1)
		return items[i] if i >= 0 else null

	func part(id: String) -> PartDef:
		var i: int = _part_idx.get(id, -1)
		return parts[i] if i >= 0 else null

	func recipe(id: String) -> RecipeDef:
		var i: int = _recipe_idx.get(id, -1)
		return recipes[i] if i >= 0 else null

	## Index des Guts [param id] oder −1.
	func item_index(id: String) -> int:
		return _item_idx.get(id, -1)

	## Rezepte der Maschine [param machine] in Datenreihenfolge.
	func recipes_for(machine: String) -> Array[RecipeDef]:
		var out: Array[RecipeDef] = []
		for r: RecipeDef in recipes:
			if r.machine == machine:
				out.append(r)
		return out

	## Band-Ausbau Mk [param mk] oder null.
	func belt(mk: int) -> BeltDef:
		for b: BeltDef in belts:
			if b.mk == mk:
				return b
		return null

	## Teile je Minute eines Bandes der Stufe [param mk] (Tempo / Teilabstand × Takt).
	func belt_per_min(mk: int) -> float:
		var b: BeltDef = belt(mk)
		if b == null or min_gap_u <= 0:
			return 0.0
		return float(b.speed_u * tick_hz * 60) / float(min_gap_u)

	## Grenze [param key] aus [constant LIMIT_KEYS] (0 = unbekannt).
	func limit(key: String) -> int:
		var i: int = LIMIT_KEYS.find(key)
		return limits[i] if i >= 0 and i < limits.size() else 0

	func market(id: String) -> MarketDef:
		for m: MarketDef in markets:
			if m.id == id:
				return m
		return null

	## Veredelungsstufe, ab der der Knoten [param node] gilt ("" = immer; unbekannt = nie).
	func stage_of(node: String) -> int:
		if node == "":
			return 0
		return unlock_stage.get(node, 99)

	## Höhe der Ebene [param lvl] über dem Gelände in cm (0 = Boden, 1 = Fundament, danach je Etage).
	func level_height_cm(lvl: int) -> int:
		if lvl <= 0:
			return 0
		return foundation_cm + storey_cm * (lvl - 1)

	func reindex() -> void:
		_item_idx.clear()
		_part_idx.clear()
		_recipe_idx.clear()
		for i: int in items.size():
			items[i].index = i
			_item_idx[items[i].id] = i
		for i: int in parts.size():
			parts[i].index = i
			_part_idx[parts[i].id] = i
		for i: int in recipes.size():
			_recipe_idx[recipes[i].id] = i


# --- Parsen --------------------------------------------------------------------------------


## Liest "factory3" aus [param data] in [member Defs.factory3] (fehlt der Abschnitt: abgeschaltet).
static func parse(d: Defs, data: Dictionary) -> void:
	var f: Factory3Def = Factory3Def.new()
	d.factory3 = f
	DefsTube.parse(d, data)
	if not data.has("factory3"):
		return
	var s: Dictionary = d._req_dict(data, "factory3", "")
	var p: String = "factory3"
	f.enabled = true
	d._check_keys(s, TOP_KEYS, p)
	_parse_settings(d, f, d._req_dict(s, "settings", p), p + ".settings")
	f.unlocks = _str_list(d, s, "unlocks", p)
	if s.has("logistics"):
		DefsLogistics.parse(d, d._req_dict(s, "logistics", p), f.logistics, p + ".logistics")
	for e: Dictionary in d._req_list(s, "belts", p):
		var bp: String = "%s.belts[%d]" % [p, f.belts.size()]
		d._check_keys(e, ["mk", "speed_u", "unlock"], bp)
		var b: BeltDef = BeltDef.new()
		b.mk = d._req_int(e, "mk", bp)
		b.speed_u = d._req_int(e, "speed_u", bp)
		b.unlock = d._opt_str(e, "unlock", bp, "")
		f.belts.append(b)
	for e: Dictionary in d._req_list(s, "markets", p):
		var mp: String = "%s.markets[%d]" % [p, f.markets.size()]
		d._check_keys(e, ["id", "finance_factor", "takes_log", "unlock"], mp)
		var m: MarketDef = MarketDef.new()
		m.id = d._req_id(e, mp)
		m.finance_factor = d._req_num(e, "finance_factor", mp)
		m.takes_log = d._opt_bool(e, "takes_log", mp, false)
		m.unlock = d._opt_str(e, "unlock", mp, "")
		f.markets.append(m)
	for e: Dictionary in d._req_list(s, "items", p):
		f.items.append(_parse_item(d, e, "%s.items[%d]" % [p, f.items.size()]))
	f.reindex()
	for e: Dictionary in d._req_list(s, "recipes", p):
		f.recipes.append(_parse_recipe(d, f, e, "%s.recipes[%d]" % [p, f.recipes.size()]))
	for e: Dictionary in d._req_list(s, "parts", p):
		f.parts.append(_parse_part(d, e, "%s.parts[%d]" % [p, f.parts.size()]))
	f.reindex()


static func _parse_settings(d: Defs, f: Factory3Def, s: Dictionary, p: String) -> void:
	d._check_keys(s, SETTING_KEYS, p)
	f.tick_hz = d._req_int(s, "tick_hz", p)
	f.cell_units = d._req_int(s, "cell_units", p)
	f.min_gap_u = d._req_int(s, "min_gap_u", p)
	f.chunk_cells = d._req_int(s, "chunk_cells", p)
	f.lot_stems = d._req_int(s, "lot_stems", p)
	f.tag_steps_per_octave = d._req_int(s, "tag_steps_per_octave", p)
	f.intake_buffer = d._req_int(s, "intake_buffer", p)
	f.shift_steps = _int_list(d, s, "shift_steps", p)
	f.shift_power_exp = d._req_num(s, "shift_power_exp", p)
	f.diesel_contracts = _int_list(d, s, "diesel_contracts", p)
	f.spill_radius_m = d._req_int(s, "spill_radius_m", p)
	f.stage_price = _num_list(d, s, "stage_price", p)
	f.outsourcing = _num_list(d, s, "outsourcing", p)
	f.active = d._opt_bool(s, "active", p, false)
	f.van_cost = d._opt_num(s, "van_cost", p, 375.0)
	f.van_growth = d._opt_num(s, "van_growth", p, 1.25)
	f.money_scale = d._opt_num(s, "money_scale", p, 1.0)
	var us: Dictionary = d._req_dict(s, "unlock_stage", p)
	for k: String in us:
		f.unlock_stage[k] = d._req_int(us, k, p + ".unlock_stage")
	var b: Dictionary = d._req_dict(s, "build", p)
	var bp: String = p + ".build"
	d._check_keys(b, BUILD_KEYS, bp)
	f.max_slope_cm = d._req_int(b, "max_slope_cm", bp)
	f.max_slope_foundation_cm = d._req_int(b, "max_slope_foundation_cm", bp)
	f.foundation_cm = d._req_int(b, "foundation_cm", bp)
	f.storey_cm = d._req_int(b, "storey_cm", bp)
	f.max_level = d._req_int(b, "max_level", bp)
	f.max_belt_path = d._req_int(b, "max_belt_path", bp)
	f.level_cost = d._opt_num(b, "level_cost", bp, 0.4)
	f.level_max_cm = d._opt_int(b, "level_max_cm", bp, 200)
	f.level_max_cells = d._opt_int(b, "level_max_cells", bp, 16)
	f.clear_cost = d._opt_num(b, "clear_cost", bp, 0.1)
	var lim: Dictionary = d._req_dict(s, "limits", p)
	d._check_keys(lim, LIMIT_KEYS, p + ".limits")
	f.limits = PackedInt32Array()
	for k: String in LIMIT_KEYS:
		f.limits.append(d._req_int(lim, k, p + ".limits"))


static func _parse_item(d: Defs, e: Dictionary, p: String) -> ItemDef:
	d._check_keys(e, ITEM_KEYS, p)
	var it: ItemDef = ItemDef.new()
	it.id = d._req_id(e, p)
	it.stage = d._req_int(e, "stage", p)
	it.wood = d._req_num(e, "wood", p)
	it.value = d._req_num(e, "value", p)
	it.value_weight = d._opt_num(e, "value_weight", p, 1.0)
	it.role = d._req_str(e, "role", p)
	it.fuel_mws = d._opt_int(e, "fuel_mws", p, 0)
	it.model = d._opt_str(e, "model", p, "")
	it.manifest = d._opt_bool(e, "manifest", p, true)
	return it


static func _parse_recipe(d: Defs, f: Factory3Def, e: Dictionary, p: String) -> RecipeDef:
	d._check_keys(e, RECIPE_KEYS, p)
	var r: RecipeDef = RecipeDef.new()
	r.id = d._req_id(e, p)
	r.machine = d._req_str(e, "machine", p)
	var cycle: float = d._req_num(e, "cycle_s", p)
	var ticks: float = cycle * float(f.tick_hz)
	if absf(ticks - roundf(ticks)) > 1e-6 or ticks < 1.0:
		d._err(p + ".cycle_s", "Zyklus × Takt muss ganzzahlig ≥ 1 sein (ist %s)" % ticks)
	r.cycle_ticks = maxi(roundi(ticks), 1)
	_amounts(d, f, e, "in", p, true, r.in_goods, r.in_qty)
	_amounts(d, f, e, "out", p, true, r.out_goods, r.out_qty)
	_amounts(d, f, e, "side", p, false, r.side_goods, r.side_qty)
	r.side_sink = d._opt_str(e, "side_sink", p, "")
	r.unlock = d._opt_str(e, "unlock", p, "")
	return r


## Liest {Gut: Menge} nach Güterindex sortiert in [param goods] und [param qty].
static func _amounts(
	d: Defs,
	f: Factory3Def,
	e: Dictionary,
	key: String,
	p: String,
	required: bool,
	goods: PackedStringArray,
	qty: PackedInt32Array
) -> void:
	if not e.has(key):
		if required:
			d._err("%s.%s" % [p, key], "Pflichtfeld fehlt")
		return
	if typeof(e[key]) != TYPE_DICTIONARY:
		d._err("%s.%s" % [p, key], "muss ein Objekt {Gut: Menge} sein")
		return
	var src: Dictionary = e[key]
	var rows: Array[Vector2i] = []
	var names: Array[String] = []
	for k: Variant in src.keys():
		var good: String = str(k)
		var q: int = d._as_int(src[k], "%s.%s.%s" % [p, key, good])
		if q < 1:
			d._err("%s.%s.%s" % [p, key, good], "Menge muss eine ganze Zahl ≥ 1 sein")
		if f.item_index(good) < 0:
			d._err("%s.%s" % [p, key], "unbekanntes Gut '%s'" % good)
		rows.append(Vector2i(f.item_index(good), maxi(q, 1)))
		names.append(good)
	var order: Array[int] = []
	for i: int in rows.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return rows[a].x < rows[b].x)
	for i: int in order:
		goods.append(names[i])
		qty.append(rows[i].y)


static func _parse_part(d: Defs, e: Dictionary, p: String) -> PartDef:
	d._check_keys(e, PART_KEYS, p)
	var m: PartDef = PartDef.new()
	m.id = d._req_id(e, p)
	m.kind = d._req_str(e, "kind", p)
	var sz: PackedInt32Array = _int_list(d, e, "size", p)
	if sz.size() == 2:
		m.size = Vector2i(sz[0], sz[1])
	else:
		d._err(p + ".size", "braucht [Breite, Tiefe]")
	var ports: Dictionary = d._req_dict(e, "ports", p)
	for k: Variant in ports.keys():
		var v: PackedInt32Array = _ints(d, ports[k], "%s.ports.%s" % [p, str(k)])
		if v.size() == 2:
			m.ports[str(k)] = Vector2i(v[0], v[1])
		else:
			d._err("%s.ports.%s" % [p, str(k)], "braucht [x, y] in Metern")
	if e.has("port_dh_cm"):
		var dh: Dictionary = d._req_dict(e, "port_dh_cm", p)
		for k: Variant in dh.keys():
			m.port_dh_cm[str(k)] = d._as_int(dh[k], "%s.port_dh_cm.%s" % [p, str(k)])
	if e.has("lanes") and typeof(e["lanes"]) == TYPE_ARRAY:
		for lane: Variant in e["lanes"] as Array:
			if typeof(lane) == TYPE_ARRAY and (lane as Array).size() == 2:
				var la: Array = lane
				m.lanes.append(PackedStringArray([str(la[0]), str(la[1])]))
			else:
				d._err(p + ".lanes", "jede Spur ist [Eingang, Ausgang]")
	m.unlock = d._opt_str(e, "unlock", p, "")
	m.model = d._opt_str(e, "model", p, "")
	m.manifest = d._opt_bool(e, "manifest", p, true)
	m.group = d._opt_str(e, "group", p, "")
	m.power_kw = d._opt_int(e, "power_kw", p, 0)
	m.unpowered_pct = d._opt_int(e, "unpowered_pct", p, 0)
	m.base_cost = d._opt_num(e, "base_cost", p, 0.0)
	m.cost_growth = d._opt_num(e, "cost_growth", p, 1.0)
	m.free_first = d._opt_bool(e, "free_first", p, false)
	m.len_u = d._opt_int(e, "len_u", p, 0)
	m.levels = d._opt_int(e, "levels", p, 1)
	m.buffer = d._opt_int(e, "buffer", p, 0)
	m.tube_fed = d._opt_bool(e, "tube_fed", p, false)
	m.stacks = d._opt_int(e, "stacks", p, 0)
	m.stack_size = d._opt_int(e, "stack_size", p, 0)
	m.market = d._opt_str(e, "market", p, "")
	m.radius_m = d._opt_int(e, "radius_m", p, 0)
	if e.has("fuels"):
		m.fuels = _str_list(d, e, "fuels", p)
	m.ash_every = d._opt_int(e, "ash_every", p, 0)
	m.efficiency_pct = d._opt_int(e, "efficiency_pct", p, 100)
	m.diesel = d._opt_bool(e, "diesel", p, false)
	m.solar = d._opt_bool(e, "solar", p, false)
	m.piece = d._opt_str(e, "piece", p, "")
	return m


static func _str_list(d: Defs, e: Dictionary, key: String, p: String) -> PackedStringArray:
	var out: PackedStringArray = []
	if not e.has(key):
		d._err("%s.%s" % [p, key], "Pflichtfeld fehlt")
		return out
	if typeof(e[key]) != TYPE_ARRAY:
		d._err("%s.%s" % [p, key], "muss eine Liste von Texten sein")
		return out
	var arr: Array = e[key]
	for i: int in arr.size():
		out.append(d._as_str(arr[i], "%s.%s[%d]" % [p, key, i]))
	return out


static func _ints(d: Defs, v: Variant, p: String) -> PackedInt32Array:
	var out: PackedInt32Array = []
	if typeof(v) != TYPE_ARRAY:
		d._err(p, "muss eine Liste ganzer Zahlen sein")
		return out
	var arr: Array = v
	for i: int in arr.size():
		out.append(d._as_int(arr[i], "%s[%d]" % [p, i]))
	return out


static func _int_list(d: Defs, e: Dictionary, key: String, p: String) -> PackedInt32Array:
	if not e.has(key):
		d._err("%s.%s" % [p, key], "Pflichtfeld fehlt")
		return PackedInt32Array()
	return _ints(d, e[key], "%s.%s" % [p, key])


static func _num_list(d: Defs, e: Dictionary, key: String, p: String) -> PackedFloat64Array:
	var out: PackedFloat64Array = []
	if not e.has(key):
		d._err("%s.%s" % [p, key], "Pflichtfeld fehlt")
		return out
	if typeof(e[key]) != TYPE_ARRAY:
		d._err("%s.%s" % [p, key], "muss eine Liste von Zahlen sein")
		return out
	var arr: Array = e[key]
	for i: int in arr.size():
		out.append(d._as_num(arr[i], "%s.%s[%d]" % [p, key, i]))
	return out


# --- Prüfen --------------------------------------------------------------------------------


## Wertebereiche und Querverweise (nach dem Parsen aller Abschnitte), siehe [DefsFactory3Check].
static func validate(d: Defs) -> void:
	DefsTube.validate(d)
	if d.factory3.enabled:
		DefsFactory3Check.run(d, d.factory3)


## Außen-Normale des Ports [param local] (Meter relativ zur Mitte, Rand der ungedrehten
## Grundfläche [param size] in Feldern) oder ZERO, wenn er nicht auf einer Kante liegt.
static func normal_of(size: Vector2i, local: Vector2i) -> Vector2i:
	if absi(local.x) == size.x and absi(local.y) < size.y:
		return Vector2i(signi(local.x), 0)
	if absi(local.y) == size.y and absi(local.x) < size.x:
		return Vector2i(0, signi(local.y))
	return Vector2i.ZERO


## true, wenn [param port] ein Eingang ist (Name aus [constant INPUT_PORTS]).
static func is_input_port(port: String) -> bool:
	return INPUT_PORTS.has(port)


## Prüft alle Bauteile und Güter gegen die Manifeste; siehe [method DefsFactory3Check.manifests].
static func check_manifests(d: Defs, root: String = "res://assets/models") -> PackedStringArray:
	return DefsFactory3Check.manifests(d, root)
