class_name DefsFactory
extends RefCounted
## Parsen und Prüfen der Werks-Abschnitte von balance.json (M5.7 Holzwirtschaft Teil 1,
## Konzept `docs/HOLZWIRTSCHAFT.md` 3, 4, 5, 9.4, 9.5): Güter ("items"), Rezepte ("recipes"),
## Maschinen und Logistik ("machines"), Kraftwerke ("power_plants") und die Werks-Konstanten
## samt Musterwerken ("factory"). Ausgelagert wie [DefsWorld]. Reine Logik ohne Nodes.
##
## Fehlt der Abschnitt "factory" (kleine Test-Daten), ist das Werk abgeschaltet
## ([member FactoryDef.enabled] = false): Der Preis je Baum ist dann der alte Veredelungspreis.
##
## Ports stehen in Metern relativ zur Mitte der Grundfläche (Front +Y, wie in den Modell-
## Manifesten); ein Werksfeld ist 2 m groß. [method check_manifests] vergleicht sie mit den
## Empties der Modelle (nur in Tests: Exporte enthalten die Manifeste nicht).

## Arten der Bauteile.
const KIND_SOURCE: String = "source"
const KIND_SINK: String = "sink"
const KIND_BELT: String = "belt"
const KIND_SPLITTER: String = "splitter"
const KIND_OVERFLOW: String = "overflow"
const KIND_MERGER: String = "merger"
const KIND_MACHINE: String = "machine"
const KIND_TANK: String = "tank"
const KIND_PLANT: String = "plant"
const PART_KINDS: PackedStringArray = [
	KIND_SOURCE,
	KIND_SINK,
	KIND_BELT,
	KIND_SPLITTER,
	KIND_OVERFLOW,
	KIND_MERGER,
	KIND_MACHINE,
	KIND_TANK,
]
## Arten der Güter.
const ITEM_KINDS: PackedStringArray = [
	"raw", "intermediate", "byproduct", "stage", "fuel", "service"
]
## Port-Namen (Manifest-Empties); Eingänge zuerst.
const INPUT_PORTS: PackedStringArray = ["in", "in_2", "in_left", "in_side"]
const OUTPUT_PORTS: PackedStringArray = ["out_main", "out_left", "out_side"]
## Stufen der Preisformel (k = 0 … 9, wie die Veredelungen).
const STAGES: int = 10
## Größe eines Werksfelds in Metern.
const CELL_M: float = 2.0
## Toleranz beim Vergleich mit den Manifesten (m).
const MANIFEST_TOL: float = 0.05
## Bandhöhe der Ports (m, Ebene 0).
const PORT_HEIGHT: float = 0.8

const SECTION_KEYS: PackedStringArray = [
	"outsourcing",
	"latch_s",
	"stage_items",
	"shift_steps",
	"shift_power_exp",
	"max_entities",
	"max_foundations",
	"max_blueprints",
	"interim_autobuild",
	"grant_ticker_key",
	"phases",
	"blueprints",
]
const ITEM_KEYS: PackedStringArray = [
	"id", "name_key", "kind", "fuel_mws", "stage", "value_weight", "belt", "model"
]
const RECIPE_KEYS: PackedStringArray = [
	"id", "name_key", "machine", "in", "in_2", "out", "side", "rate", "unlock"
]
const PART_KEYS: PackedStringArray = [
	"id",
	"name_key",
	"desc_key",
	"kind",
	"size",
	"ports",
	"power_mw",
	"cost",
	"cost_frac",
	"cost_ref",
	"cost_growth",
	"free_first",
	"unlock",
	"model",
	"default_recipe",
	"mw",
	"fuels",
	"efficiency",
	"ash_per_mws",
	"diesel",
]
const PHASE_KEYS: PackedStringArray = ["belt", "series", "area", "diesel", "shift_max"]
const HAND_LOGS_KEYS: PackedStringArray = [
	"world_cap",
	"pickup_radius",
	"carry",
	"truck_bed",
	"truck_model",
	"truck_radius",
	"hand_delivery_mult",
	"overflow_price_factor",
	"service_linger_s",
	"trader",
	"trader_radius",
	"haul_duty",
]
## Obergrenzen für Handholz-Daten (Schutz vor absurden Werten; Spielstand und Befehle).
const MAX_LOG_CAP: int = 10000
const MAX_CARRY: int = 1000


## Ein Gut (Abschnitt 3.1). Mengen sind je Weltstamm normiert.
class ItemDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var kind: String = ""
	## Brennwert in MW·s je Einheit (0 = kein Brennstoff).
	var fuel_mws: float = 0.0
	## Stufe der Preisformel (0 = kein Stufengut).
	var stage: int = 0
	## Wertgewicht (nur Möbel ≠ 1).
	var value_weight: float = 1.0
	## Fährt auf Bändern (Diesel nicht).
	var belt: bool = true
	## Modell "ordner/id" unter assets/models ("" = keins).
	var model: String = ""


## Ein Rezept (Abschnitt 3.2): Eingang (Alternativen mit gleicher Menge), optional zweiter
## Eingang, Hauptausgang, optional Nebenausgang; Rate in Ausgabe-Einheiten/s bei Baureihe I.
class RecipeDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var machine: String = ""
	var in_goods: PackedStringArray = []
	var in_qty: float = 0.0
	var in2_goods: PackedStringArray = []
	var in2_qty: float = 0.0
	var out_good: String = ""
	var out_qty: float = 1.0
	var side_good: String = ""
	var side_qty: float = 0.0
	var rate: float = 0.0
	## Veredelung, ab der das Rezept läuft, und ihr Index.
	var unlock: String = ""
	var unlock_level: int = 0

	## true, wenn [param good] am ersten Eingang passt.
	func accepts(good: String) -> bool:
		return in_goods.has(good)

	## true mit zweitem Eingang.
	func has_in2() -> bool:
		return not in2_goods.is_empty()


## Ein Bauteil: Logistik, Maschine oder Kraftwerk (Abschnitt 4.1, 5.2).
class PartDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var kind: String = ""
	## Größe in Werksfeldern (Front +Y, ungedreht).
	var size: Vector2i = Vector2i.ONE
	## Port-Name -> Lage in Metern relativ zur Mitte (ganzzahlig).
	var ports: Dictionary[String, Vector2i] = {}
	## Strombedarf (Maschinen) bzw. Leistung (Kraftwerke) bei Baureihe I.
	var power_mw: float = 0.0
	var mw: float = 0.0
	## Fester Preis des ersten Stücks oder Anteil an den Kosten der Bezugs-Veredelung.
	var cost: float = 0.0
	var cost_frac: float = 0.0
	var cost_ref: String = ""
	var cost_growth: float = 1.0
	## Das erste Stück ist gratis (Holzannahme).
	var free_first: bool = false
	## Veredelung, ab der das Teil gebaut werden darf, und ihr Index.
	var unlock: String = ""
	var unlock_level: int = 0
	var model: String = ""
	var default_recipe: String = ""
	## Kraftwerk: Brennstoffe (Automatik je Eingangsgut), Wirkungsgrad, Asche je MW·s,
	## Diesel aus dem Tanklager statt vom Band.
	var fuels: PackedStringArray = []
	var efficiency: float = 1.0
	var ash_per_mws: float = 0.0
	var diesel: bool = false
	## Preis des ersten Stücks in $ (nach dem Laden aus cost bzw. cost_frac berechnet).
	var base_cost: float = 0.0

	func is_plant() -> bool:
		return kind == KIND_PLANT

	func is_machine() -> bool:
		return kind == KIND_MACHINE


## Ausbaustand je Veredelung (Teil 1: automatisch; ab Teil 4 über den Fabrik-Pfad).
class PhaseDef:
	extends RefCounted
	## Werksnorm (Bandkapazität, St/s; 0 = noch kein Werk).
	var belt: float = 0.0
	## Baureihe (Faktor auf Rate und Leistung von Maschinen und Kraftwerken).
	var series: float = 1.0
	## Kantenlänge des Werksgeländes in Feldern (0 = kein Gelände).
	var area: int = 0
	## Diesel-Liefervertrag (Einheiten/s).
	var diesel: float = 0.0
	## Größtes erlaubtes Schichtmodell in Prozent.
	var shift_max: int = 100


## Ein Musterwerk (Abschnitt 4.6): Zellgruppen in absoluten Werkskoordinaten; der Grundausbau
## sind die ersten [member base_groups] Gruppen, der Vollausbau alle.
class BlueprintDef:
	extends RefCounted
	var refinement: String = ""
	var level: int = 0
	var base_groups: int = 1
	## Je Gruppe eine Liste von Zellen [x, y, lvl, typ, rot, rezept, schicht].
	var groups: Array[Array] = []


## Der Abschnitt "hand_logs" (M5.7 Teil 2, `docs/HOLZWIRTSCHAFT.md` 7.3, 9.4). Fehlt er, ist das
## Handholz abgeschaltet ([member enabled] = false): Schläge zahlen sofort wie vor M5.7.
class HandLogsDef:
	extends RefCounted
	var enabled: bool = false
	## Liegende Stämme in der Welt (darüber: Subunternehmer).
	var world_cap: int = 200
	## Aufnehmen im Umkreis (m) um die Füße.
	var pickup_radius: float = 2.0
	## Trage je Stufe (Index = Effekt carry_stage), Pritsche des Fahrzeugs [member truck_model],
	## Ladeumkreis um das Fahrzeug (m).
	var carry: PackedInt32Array = [3]
	var truck_bed: int = 20
	var truck_model: String = ""
	var truck_radius: float = 5.0
	## Faktor beim Händler, Faktor für den Überlauf (ohne Abholservice), Liegezeit bis zum
	## Abholservice (s).
	var hand_delivery_mult: float = 1.25
	var overflow_price_factor: float = 0.5
	var service_linger_s: float = 8.0
	## Händlerstand (Weltmeter) und Abgabezone (m).
	var trader: Vector2 = Vector2.ZERO
	var trader_radius: float = 4.0
	## Nur Simulator: Anteil der Schläge, der für Laufwege entfällt, je Trage-Stufe.
	var haul_duty: PackedFloat64Array = [0.0]

	## Tragfähigkeit der Stufe [param stage] (begrenzt).
	func capacity(stage: int) -> int:
		return carry[clampi(stage, 0, carry.size() - 1)] if not carry.is_empty() else 0

	## Laufweg-Anteil des Simulators bei Stufe [param stage] (begrenzt).
	func duty(stage: int) -> float:
		return (
			haul_duty[clampi(stage, 0, haul_duty.size() - 1)] if not haul_duty.is_empty() else 0.0
		)


## Der Abschnitt "factory" mit allen Listen.
class FactoryDef:
	extends RefCounted
	var enabled: bool = false
	var items: Array[ItemDef] = []
	var recipes: Array[RecipeDef] = []
	var parts: Array[PartDef] = []
	var outsourcing: PackedFloat64Array = []
	var latch_s: float = 10.0
	## Je Stufe die zählenden Güter (leer = Stufe 0).
	var stage_items: Array[PackedStringArray] = []
	var shift_steps: PackedInt32Array = [100]
	var shift_power_exp: float = 1.6
	var max_entities: int = 1000
	var max_foundations: int = 1200
	var max_blueprints: int = 16
	var interim_autobuild: bool = false
	var grant_ticker_key: String = ""
	var phases: Array[PhaseDef] = []
	var blueprints: Array[BlueprintDef] = []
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

	## Rezepte der Maschine [param machine] in Datenreihenfolge.
	func recipes_for(machine: String) -> Array[RecipeDef]:
		var out: Array[RecipeDef] = []
		for r: RecipeDef in recipes:
			if r.machine == machine:
				out.append(r)
		return out

	## Ausbaustand bei Veredelung [param level] (begrenzt).
	func phase(level: int) -> PhaseDef:
		if phases.is_empty():
			return PhaseDef.new()
		return phases[clampi(level, 0, phases.size() - 1)]

	## Musterwerk der Veredelung [param level] oder null.
	func blueprint(level: int) -> BlueprintDef:
		for b: BlueprintDef in blueprints:
			if b.level == level:
				return b
		return null

	## Stufe des Guts [param good] (0 = zählt nicht) und sein Wertgewicht.
	func stage_of(good: String) -> int:
		var it: ItemDef = item(good)
		return it.stage if it != null else 0

	func reindex() -> void:
		_item_idx.clear()
		_part_idx.clear()
		_recipe_idx.clear()
		for i: int in items.size():
			_item_idx[items[i].id] = i
		for i: int in parts.size():
			_part_idx[parts[i].id] = i
		for i: int in recipes.size():
			_recipe_idx[recipes[i].id] = i


# --- Parsen --------------------------------------------------------------------------------


## Liest die Werks-Abschnitte aus [param data] in [member Defs.factory] und das Handholz in
## [member Defs.hand_logs].
static func parse(d: Defs, data: Dictionary) -> void:
	DefsFactory3.parse(d, data)
	_parse_hand_logs(d, data)
	var f: FactoryDef = FactoryDef.new()
	d.factory = f
	if not data.has("factory"):
		return
	f.enabled = true
	for e: Dictionary in d._req_list(data, "items", ""):
		f.items.append(_parse_item(d, e, "items[%d]" % f.items.size()))
	for e: Dictionary in d._req_list(data, "recipes", ""):
		f.recipes.append(_parse_recipe(d, e, "recipes[%d]" % f.recipes.size()))
	for e: Dictionary in d._req_list(data, "machines", ""):
		f.parts.append(_parse_part(d, e, "machines[%d]" % f.parts.size(), false))
	var n0: int = f.parts.size()
	for e: Dictionary in d._req_list(data, "power_plants", ""):
		f.parts.append(_parse_part(d, e, "power_plants[%d]" % (f.parts.size() - n0), true))
	var s: Dictionary = d._req_dict(data, "factory", "")
	var p: String = "factory"
	d._check_keys(s, SECTION_KEYS, p)
	f.outsourcing = _num_list(d, s, "outsourcing", p)
	f.latch_s = d._req_num(s, "latch_s", p)
	if s.has("stage_items"):
		if typeof(s["stage_items"]) != TYPE_ARRAY:
			d._err(p + ".stage_items", "muss eine Liste von Texten sein")
		else:
			var arr: Array = s["stage_items"]
			for i: int in arr.size():
				var t: String = d._as_str(arr[i], "%s.stage_items[%d]" % [p, i])
				f.stage_items.append(PackedStringArray() if t == "" else t.split("|"))
	else:
		d._err(p + ".stage_items", "Pflichtfeld fehlt")
	f.shift_steps = PackedInt32Array()
	for v: float in _num_list(d, s, "shift_steps", p):
		f.shift_steps.append(int(v))
	f.shift_power_exp = d._req_num(s, "shift_power_exp", p)
	f.max_entities = d._req_int(s, "max_entities", p)
	f.max_foundations = d._opt_int(s, "max_foundations", p, f.max_foundations)
	f.max_blueprints = d._opt_int(s, "max_blueprints", p, f.max_blueprints)
	f.interim_autobuild = d._opt_bool(s, "interim_autobuild", p, false)
	f.grant_ticker_key = d._opt_key(s, "grant_ticker_key", p)
	for e: Dictionary in d._req_list(s, "phases", p):
		var pp: String = "%s.phases[%d]" % [p, f.phases.size()]
		d._check_keys(e, PHASE_KEYS, pp)
		var ph: PhaseDef = PhaseDef.new()
		ph.belt = d._req_num(e, "belt", pp)
		ph.series = d._req_num(e, "series", pp)
		ph.area = d._req_int(e, "area", pp)
		ph.diesel = d._opt_num(e, "diesel", pp, 0.0)
		ph.shift_max = d._opt_int(e, "shift_max", pp, 100)
		f.phases.append(ph)
	for e: Dictionary in d._opt_list(s, "blueprints", p):
		var bp: String = "%s.blueprints[%d]" % [p, f.blueprints.size()]
		d._check_keys(e, ["refinement", "base_groups", "groups"], bp)
		var b: BlueprintDef = BlueprintDef.new()
		b.refinement = d._req_str(e, "refinement", bp)
		b.base_groups = d._req_int(e, "base_groups", bp)
		var g: Variant = e.get("groups", [])
		if typeof(g) != TYPE_ARRAY:
			d._err(bp + ".groups", "muss eine Liste von Zelllisten sein")
		else:
			for grp: Variant in g as Array:
				if typeof(grp) != TYPE_ARRAY:
					d._err(bp + ".groups", "jede Gruppe muss eine Liste sein")
					continue
				b.groups.append(grp as Array)
		f.blueprints.append(b)
	f.reindex()


static func _parse_hand_logs(d: Defs, data: Dictionary) -> void:
	var h: HandLogsDef = HandLogsDef.new()
	d.hand_logs = h
	if not data.has("hand_logs"):
		return
	h.enabled = true
	var p: String = "hand_logs"
	var s: Dictionary = d._req_dict(data, p, "")
	d._check_keys(s, HAND_LOGS_KEYS, p)
	h.world_cap = d._req_int(s, "world_cap", p)
	h.pickup_radius = d._req_num(s, "pickup_radius", p)
	h.carry = PackedInt32Array()
	for v: float in _num_list(d, s, "carry", p):
		h.carry.append(int(v))
	h.truck_bed = d._req_int(s, "truck_bed", p)
	h.truck_model = d._opt_str(s, "truck_model", p, "")
	h.truck_radius = d._opt_num(s, "truck_radius", p, h.truck_radius)
	h.hand_delivery_mult = d._req_num(s, "hand_delivery_mult", p)
	h.overflow_price_factor = d._req_num(s, "overflow_price_factor", p)
	h.service_linger_s = d._req_num(s, "service_linger_s", p)
	var pos: PackedFloat64Array = _num_list(d, s, "trader", p)
	if pos.size() == 2:
		h.trader = Vector2(pos[0], pos[1])
	else:
		d._err(p + ".trader", "braucht genau zwei Zahlen [x, z]")
	h.trader_radius = d._req_num(s, "trader_radius", p)
	h.haul_duty = _num_list(d, s, "haul_duty", p)


static func _parse_item(d: Defs, e: Dictionary, p: String) -> ItemDef:
	d._check_keys(e, ITEM_KEYS, p)
	var it: ItemDef = ItemDef.new()
	it.id = d._req_id(e, p)
	it.name_key = d._req_key(e, "name_key", p)
	it.kind = d._req_str(e, "kind", p)
	it.fuel_mws = d._opt_num(e, "fuel_mws", p, 0.0)
	it.stage = d._opt_int(e, "stage", p, 0)
	it.value_weight = d._opt_num(e, "value_weight", p, 1.0)
	it.belt = d._opt_bool(e, "belt", p, true)
	it.model = d._opt_str(e, "model", p, "")
	return it


static func _parse_recipe(d: Defs, e: Dictionary, p: String) -> RecipeDef:
	d._check_keys(e, RECIPE_KEYS, p)
	var r: RecipeDef = RecipeDef.new()
	r.id = d._req_id(e, p)
	r.name_key = d._opt_key(e, "name_key", p)
	r.machine = d._req_str(e, "machine", p)
	var inp: Array = _amount(d, e, "in", p, true)
	r.in_goods = inp[0]
	r.in_qty = inp[1]
	var in2: Array = _amount(d, e, "in_2", p, false)
	r.in2_goods = in2[0]
	r.in2_qty = in2[1]
	var out: Array = _amount(d, e, "out", p, true)
	r.out_good = (
		(out[0] as PackedStringArray)[0] if not (out[0] as PackedStringArray).is_empty() else ""
	)
	r.out_qty = out[1]
	var side: Array = _amount(d, e, "side", p, false)
	r.side_good = (
		(side[0] as PackedStringArray)[0] if not (side[0] as PackedStringArray).is_empty() else ""
	)
	r.side_qty = side[1]
	r.rate = d._req_num(e, "rate", p)
	r.unlock = d._req_str(e, "unlock", p)
	return r


## {"gut|alternative": menge} -> [Güter, Menge]; genau ein Eintrag.
static func _amount(d: Defs, e: Dictionary, key: String, p: String, required: bool) -> Array:
	var empty: Array = [PackedStringArray(), 0.0]
	if not e.has(key):
		if required:
			d._err(d._path(p, key), "Pflichtfeld fehlt")
		return empty
	var kp: String = d._path(p, key)
	if typeof(e[key]) != TYPE_DICTIONARY or (e[key] as Dictionary).size() != 1:
		d._err(kp, 'muss genau ein Gut mit Menge sein, z. B. {"chips": 1.5}')
		return empty
	var m: Dictionary = e[key]
	var k: String = str(m.keys()[0])
	return [k.split("|"), d._as_num(m[k], kp + "." + k)]


static func _parse_part(d: Defs, e: Dictionary, p: String, plant: bool) -> PartDef:
	d._check_keys(e, PART_KEYS, p)
	var m: PartDef = PartDef.new()
	m.id = d._req_id(e, p)
	m.name_key = d._req_key(e, "name_key", p)
	m.desc_key = d._opt_key(e, "desc_key", p)
	m.kind = KIND_PLANT if plant else d._req_str(e, "kind", p)
	var sz: PackedFloat64Array = _num_list(d, e, "size", p)
	if sz.size() == 2:
		m.size = Vector2i(int(sz[0]), int(sz[1]))
	else:
		d._err(p + ".size", "muss [Breite, Tiefe] in Feldern sein")
	var ports: Dictionary = d._req_dict(e, "ports", p) if e.has("ports") or not plant else {}
	for k: Variant in ports:
		var v: Variant = ports[k]
		var pk: String = "%s.ports.%s" % [p, k]
		if typeof(v) != TYPE_ARRAY or (v as Array).size() != 2:
			d._err(pk, "muss [x, y] in Metern sein")
			continue
		var a: Array = v
		m.ports[str(k)] = Vector2i(d._as_int(a[0], pk), d._as_int(a[1], pk))
	m.power_mw = d._opt_num(e, "power_mw", p, 0.0)
	m.mw = d._opt_num(e, "mw", p, 0.0) if plant else 0.0
	m.cost = d._opt_num(e, "cost", p, 0.0)
	m.cost_frac = d._opt_num(e, "cost_frac", p, 0.0)
	m.cost_ref = d._opt_str(e, "cost_ref", p, "")
	m.cost_growth = d._opt_num(e, "cost_growth", p, 1.0)
	m.free_first = d._opt_bool(e, "free_first", p, false)
	m.unlock = d._req_str(e, "unlock", p)
	m.model = d._opt_str(e, "model", p, "")
	m.default_recipe = d._opt_str(e, "default_recipe", p, "")
	if plant:
		if e.has("fuels"):
			if typeof(e["fuels"]) != TYPE_ARRAY:
				d._err(p + ".fuels", "muss eine Liste von Gütern sein")
			else:
				for v: Variant in e["fuels"] as Array:
					m.fuels.append(d._as_str(v, p + ".fuels"))
		m.efficiency = d._opt_num(e, "efficiency", p, 1.0)
		m.ash_per_mws = d._opt_num(e, "ash_per_mws", p, 0.0)
		m.diesel = d._opt_bool(e, "diesel", p, false)
	return m


static func _num_list(d: Defs, e: Dictionary, key: String, p: String) -> PackedFloat64Array:
	var out: PackedFloat64Array = []
	if not e.has(key):
		d._err(d._path(p, key), "Pflichtfeld fehlt")
		return out
	if typeof(e[key]) != TYPE_ARRAY:
		d._err(d._path(p, key), "muss eine Liste von Zahlen sein")
		return out
	var arr: Array = e[key]
	for i: int in arr.size():
		out.append(d._as_num(arr[i], "%s[%d]" % [d._path(p, key), i]))
	return out


# --- Prüfen --------------------------------------------------------------------------------


## Wertebereiche und Querverweise (nach dem Parsen aller Abschnitte).
static func validate(d: Defs) -> void:
	DefsFactory3.validate(d)
	_validate_hand_logs(d)
	var f: FactoryDef = d.factory
	if not f.enabled:
		return
	var levels: Dictionary[String, int] = {}
	for i: int in d.refinements.size():
		levels[d.refinements[i].id] = i
	_validate_items(d, f)
	_validate_parts(d, f, levels)
	_validate_recipes(d, f, levels)
	_validate_section(d, f, levels)


## Handholz: Wertebereiche, Trage-Stufen aufsteigend, Pick-up existiert, Effekte der Knoten passen.
static func _validate_hand_logs(d: Defs) -> void:
	var h: HandLogsDef = d.hand_logs
	var stages: int = h.carry.size()
	for u: Defs.UpgradeDef in d.upgrades:
		for fx: Defs.EffectDef in u.effects:
			if fx.type == Defs.EFFECT_CARRY_STAGE:
				var ok: bool = h.enabled and fx.value == floorf(fx.value)
				if not ok or fx.value < 1.0 or fx.value > stages - 1:
					d._err(
						"upgrades.%s.effects" % u.id,
						(
							"carry_stage braucht eine ganze Stufe 1..%d in hand_logs.carry"
							% (stages - 1)
						)
					)
			elif fx.type == Defs.EFFECT_LOG_SERVICE and not h.enabled:
				d._err("upgrades.%s.effects" % u.id, "log_service braucht den Abschnitt hand_logs")
	if not h.enabled:
		return
	var p: String = "hand_logs"
	d._in_range(float(h.world_cap), 1.0, float(MAX_LOG_CAP), p + ".world_cap")
	d._in_range(h.pickup_radius, 0.1, 20.0, p + ".pickup_radius")
	if stages == 0:
		d._err(p + ".carry", "mindestens eine Trage-Stufe nötig")
	for i: int in stages:
		d._in_range(float(h.carry[i]), 1.0, float(MAX_CARRY), "%s.carry[%d]" % [p, i])
		if i > 0 and h.carry[i] <= h.carry[i - 1]:
			d._err("%s.carry[%d]" % [p, i], "Trage-Stufen müssen aufsteigen")
	d._in_range(float(h.truck_bed), 1.0, float(MAX_CARRY), p + ".truck_bed")
	if h.truck_model != "" and d.get_vehicle(h.truck_model) == null:
		d._err(p + ".truck_model", "unbekanntes Fahrzeug '%s'" % h.truck_model)
	d._in_range(h.truck_radius, 0.5, 50.0, p + ".truck_radius")
	d._in_range(h.hand_delivery_mult, 1.0, 10.0, p + ".hand_delivery_mult")
	d._in_range(h.overflow_price_factor, 0.0, 1.0, p + ".overflow_price_factor")
	d._in_range(h.service_linger_s, 0.1, 600.0, p + ".service_linger_s")
	d._in_range(absf(h.trader.x) + absf(h.trader.y), 0.0, 1.0e5, p + ".trader")
	d._in_range(h.trader_radius, 0.5, 50.0, p + ".trader_radius")
	if h.haul_duty.size() != stages:
		d._err(p + ".haul_duty", "braucht einen Wert je Trage-Stufe (%d)" % stages)
	for i: int in h.haul_duty.size():
		d._in_range(h.haul_duty[i], 0.0, 0.95, "%s.haul_duty[%d]" % [p, i])
		if i > 0 and h.haul_duty[i] > h.haul_duty[i - 1]:
			d._err("%s.haul_duty[%d]" % [p, i], "größere Trage darf nicht mehr Laufwege kosten")


static func _validate_items(d: Defs, f: FactoryDef) -> void:
	var ids: Dictionary[String, String] = {}
	for i: int in f.items.size():
		var it: ItemDef = f.items[i]
		var p: String = "items[%d]" % i
		d._unique(it.id, p, ids)
		if not ITEM_KINDS.has(it.kind):
			d._err(p + ".kind", "unbekannte Art '%s'" % it.kind)
		d._at_least(it.fuel_mws, 0.0, p + ".fuel_mws")
		d._in_range(float(it.stage), 0.0, float(STAGES - 1), p + ".stage")
		d._positive(it.value_weight, p + ".value_weight")
		if (it.kind == "stage") != (it.stage > 0):
			d._err(p + ".stage", "Stufengüter (kind 'stage') und nur sie haben eine Stufe > 0")


static func _validate_parts(d: Defs, f: FactoryDef, levels: Dictionary[String, int]) -> void:
	var ids: Dictionary[String, String] = {}
	for i: int in f.parts.size():
		var m: PartDef = f.parts[i]
		var p: String = "%s[%d]" % ["power_plants" if m.is_plant() else "machines", i]
		d._unique(m.id, p, ids)
		if not m.is_plant() and not PART_KINDS.has(m.kind):
			d._err(p + ".kind", "unbekannte Art '%s'" % m.kind)
		if m.size.x < 1 or m.size.y < 1 or m.size.x > 8 or m.size.y > 8:
			d._err(p + ".size", "1–8 Felder je Richtung (ist %s)" % m.size)
		for port: String in m.ports:
			var pp: String = "%s.ports.%s" % [p, port]
			if not INPUT_PORTS.has(port) and not OUTPUT_PORTS.has(port):
				d._err(pp, "unbekannter Port")
			elif normal_of(m, port) == Vector2i.ZERO:
				d._err(pp, "liegt nicht auf dem Rand der Grundfläche (%s)" % m.ports[port])
		if not levels.has(m.unlock):
			d._err(p + ".unlock", "unbekannte Veredelung '%s'" % m.unlock)
		else:
			m.unlock_level = levels[m.unlock]
		d._at_least(m.cost, 0.0, p + ".cost")
		d._in_range(m.cost_frac, 0.0, 1.0, p + ".cost_frac")
		d._in_range(m.cost_growth, 1.0, 3.0, p + ".cost_growth")
		m.base_cost = m.cost
		if m.cost_frac > 0.0:
			if not levels.has(m.cost_ref):
				d._err(p + ".cost_ref", "unbekannte Veredelung '%s'" % m.cost_ref)
			else:
				m.base_cost = m.cost_frac * d.refinements[levels[m.cost_ref]].cost
		if m.is_plant():
			_validate_plant(d, f, m, p)
		else:
			d._at_least(m.power_mw, 0.0, p + ".power_mw")
		if m.kind == KIND_SOURCE and not m.ports.has("out_main"):
			d._err(p + ".ports", "eine Quelle braucht out_main")
		if (m.kind == KIND_MACHINE or m.kind == KIND_SINK) and not m.ports.has("in"):
			d._err(p + ".ports", "braucht einen Eingang 'in'")
		if m.kind == KIND_MACHINE and not m.ports.has("out_main"):
			d._err(p + ".ports", "eine Maschine braucht out_main")


static func _validate_plant(d: Defs, f: FactoryDef, m: PartDef, p: String) -> void:
	d._positive(m.mw, p + ".mw")
	d._in_range(m.efficiency, 0.1, 5.0, p + ".efficiency")
	d._at_least(m.ash_per_mws, 0.0, p + ".ash_per_mws")
	if m.fuels.is_empty():
		d._err(p + ".fuels", "mindestens ein Brennstoff nötig")
	for g: String in m.fuels:
		var it: ItemDef = f.item(g)
		if it == null:
			d._err(p + ".fuels", "unbekanntes Gut '%s'" % g)
		elif not it.fuel_mws > 0.0:
			d._err(p + ".fuels", "'%s' hat keinen Brennwert" % g)
		elif it.belt == m.diesel:
			d._err(p + ".fuels", "'%s': Bandbrennstoff nur ohne diesel, Diesel nur mit" % g)
	if not m.diesel and not m.ports.has("in"):
		d._err(p + ".ports", "ein Kraftwerk am Band braucht 'in'")
	if m.ash_per_mws > 0.0 and not m.ports.has("out_side"):
		d._err(p + ".ports", "Asche braucht einen Nebenausgang 'out_side'")


static func _validate_recipes(d: Defs, f: FactoryDef, levels: Dictionary[String, int]) -> void:
	var ids: Dictionary[String, String] = {}
	for i: int in f.recipes.size():
		var r: RecipeDef = f.recipes[i]
		var p: String = "recipes[%d]" % i
		d._unique(r.id, p, ids)
		var m: PartDef = f.part(r.machine)
		if m == null or not m.is_machine():
			d._err(p + ".machine", "unbekannte Maschine '%s'" % r.machine)
		elif r.has_in2() and not m.ports.has("in_2"):
			d._err(p + ".in_2", "Maschine '%s' hat keinen Eingang in_2" % r.machine)
		elif r.side_good != "" and not m.ports.has("out_side"):
			d._err(p + ".side", "Maschine '%s' hat keinen Nebenausgang" % r.machine)
		var goods: PackedStringArray = r.in_goods.duplicate()
		goods.append_array(r.in2_goods)
		goods.append(r.out_good)
		if r.side_good != "":
			goods.append(r.side_good)
		for g: String in goods:
			var it: ItemDef = f.item(g)
			if it == null:
				d._err(p, "unbekanntes Gut '%s'" % g)
			elif not it.belt:
				d._err(p, "'%s' fährt nicht auf Bändern" % g)
		d._positive(r.in_qty, p + ".in")
		d._positive(r.out_qty, p + ".out")
		if r.has_in2():
			d._positive(r.in2_qty, p + ".in_2")
		if r.side_good != "":
			d._positive(r.side_qty, p + ".side")
		d._positive(r.rate, p + ".rate")
		if not levels.has(r.unlock):
			d._err(p + ".unlock", "unbekannte Veredelung '%s'" % r.unlock)
		else:
			r.unlock_level = levels[r.unlock]
	for m: PartDef in f.parts:
		if m.default_recipe != "":
			var r: RecipeDef = f.recipe(m.default_recipe)
			if r == null or r.machine != m.id:
				d._err("machines.%s.default_recipe" % m.id, "kein Rezept dieser Maschine")


static func _validate_section(d: Defs, f: FactoryDef, levels: Dictionary[String, int]) -> void:
	var p: String = "factory"
	if d.refinements.size() > STAGES:
		d._err(
			"refinements",
			(
				"höchstens %d Veredelungen (Stufen der Preisformel), sind %d"
				% [STAGES, d.refinements.size()]
			)
		)
	if f.outsourcing.size() != STAGES:
		d._err(p + ".outsourcing", "braucht %d Werte (ist %d)" % [STAGES, f.outsourcing.size()])
	for k: int in f.outsourcing.size():
		d._in_range(f.outsourcing[k], 0.0, 1.0, "%s.outsourcing[%d]" % [p, k])
		if k >= 4 and f.outsourcing[k] > f.outsourcing[k - 1]:
			d._err("%s.outsourcing[%d]" % [p, k], "muss ab Stufe 3 monoton fallen")
	d._positive(f.latch_s, p + ".latch_s")
	if f.stage_items.size() != STAGES:
		d._err(p + ".stage_items", "braucht %d Einträge" % STAGES)
	else:
		for k: int in range(1, STAGES):
			if f.stage_items[k].is_empty():
				d._err("%s.stage_items[%d]" % [p, k], "Stufengut fehlt")
			for g: String in f.stage_items[k]:
				var it: ItemDef = f.item(g)
				if it == null or it.stage != mini(k, STAGES - 2):
					d._err("%s.stage_items[%d]" % [p, k], "'%s' ist kein Gut der Stufe" % g)
				elif _producer_of(f, g) == null:
					d._err("%s.stage_items[%d]" % [p, k], "kein Rezept erzeugt '%s'" % g)
	if f.shift_steps.is_empty() or f.shift_steps[0] != 100:
		d._err(p + ".shift_steps", "beginnt mit 100")
	d._in_range(f.shift_power_exp, 1.0, 3.0, p + ".shift_power_exp")
	d._in_range(float(f.max_entities), 10.0, 5000.0, p + ".max_entities")
	if f.phases.size() != d.refinements.size():
		d._err(p + ".phases", "je Veredelung ein Eintrag (%d)" % d.refinements.size())
	for i: int in f.phases.size():
		var ph: PhaseDef = f.phases[i]
		var pp: String = "%s.phases[%d]" % [p, i]
		d._at_least(ph.belt, 0.0, pp + ".belt")
		d._in_range(ph.series, 1.0, 16.0, pp + ".series")
		d._in_range(float(ph.area), 0.0, 128.0, pp + ".area")
		d._at_least(ph.diesel, 0.0, pp + ".diesel")
		if not f.shift_steps.has(ph.shift_max):
			d._err(pp + ".shift_max", "kein Schichtmodell (%d)" % ph.shift_max)
		if i > 0:
			var prev: PhaseDef = f.phases[i - 1]
			if ph.belt < prev.belt or ph.series < prev.series or ph.area < prev.area:
				d._err(pp, "Werksnorm, Baureihe und Gelände dürfen nicht schrumpfen")
	for i: int in f.blueprints.size():
		var b: BlueprintDef = f.blueprints[i]
		var bp: String = "%s.blueprints[%d]" % [p, i]
		if not levels.has(b.refinement):
			d._err(bp + ".refinement", "unbekannte Veredelung '%s'" % b.refinement)
			continue
		b.level = levels[b.refinement]
		if b.groups.is_empty() or b.base_groups < 1 or b.base_groups > b.groups.size():
			d._err(bp + ".base_groups", "1 bis Zahl der Gruppen (%d)" % b.groups.size())
		for g: Array in b.groups:
			for c: Variant in g:
				var why: String = _cell_problem(f, c)
				if why != "":
					d._err(bp + ".groups", why)


## Rezept, das [param good] als Hauptprodukt erzeugt, oder null.
static func _producer_of(f: FactoryDef, good: String) -> RecipeDef:
	for r: RecipeDef in f.recipes:
		if r.out_good == good:
			return r
	return null


## "" oder Grund, warum [param c] keine gültige Zelle [x, y, lvl, typ, rot, rezept, schicht] ist.
static func _cell_problem(f: FactoryDef, c: Variant) -> String:
	if typeof(c) != TYPE_ARRAY or (c as Array).size() != 7:
		return "Zelle braucht 7 Werte [x, y, lvl, typ, rot, rezept, schicht]"
	var a: Array = c
	for i: int in [0, 1, 2, 4, 6]:
		if typeof(a[i]) != TYPE_INT and typeof(a[i]) != TYPE_FLOAT:
			return "Zelle %s: Wert %d muss eine Zahl sein" % [a, i]
	if typeof(a[3]) != TYPE_STRING or typeof(a[5]) != TYPE_STRING:
		return "Zelle %s: Typ und Rezept sind Texte" % [a]
	if f.part(a[3] as String) == null:
		return "Zelle %s: unbekanntes Bauteil" % [a]
	return ""


## Außen-Normale des Ports [param port] (Rand der ungedrehten Grundfläche) oder ZERO.
static func normal_of(m: PartDef, port: String) -> Vector2i:
	var v: Vector2i = m.ports.get(port, Vector2i(9999, 9999))
	var hx: int = m.size.x
	var hy: int = m.size.y
	if absi(v.x) == hx and absi(v.y) < hy:
		return Vector2i(signi(v.x), 0)
	if absi(v.y) == hy and absi(v.x) < hx:
		return Vector2i(0, signi(v.y))
	return Vector2i.ZERO


# --- Abgleich mit den Modell-Manifesten (nur Tests) -----------------------------------------


## Prüft alle Bauteile und Güter gegen `<root>/<ordner>/manifest.json` (Abschnitt 9.5): Modell
## vorhanden, Grundfläche = Größe × 2 m, jeder Port entspricht einem Empty gleichen Namens auf
## Bandhöhe. Belt-Varianten: Band gerade gegen `belt_straight`. Gibt die Fehler zurück.
static func check_manifests(d: Defs, root: String = "res://assets/models") -> PackedStringArray:
	var errs: PackedStringArray = []
	var cache: Dictionary[String, Dictionary] = {}
	for m: PartDef in d.factory.parts:
		var model: Dictionary = _manifest_model(root, m.model, cache)
		if model.is_empty():
			errs.append("%s: Modell '%s' fehlt im Manifest" % [m.id, m.model])
			continue
		var fp: Variant = model.get("footprint", [])
		if typeof(fp) == TYPE_ARRAY and (fp as Array).size() == 4:
			var a: Array = fp
			var fx0: float = a[0]
			var fx1: float = a[1]
			var fy0: float = a[2]
			var fy1: float = a[3]
			var w: float = (fx1 - fx0) / CELL_M
			var h: float = (fy1 - fy0) / CELL_M
			if not is_equal_approx(w, m.size.x) or not is_equal_approx(h, m.size.y):
				errs.append("%s: Größe %s passt nicht zur Grundfläche %s" % [m.id, m.size, a])
		else:
			errs.append("%s: Manifest ohne Grundfläche" % m.id)
		var empties: Dictionary = model.get("empties", {})
		for port: String in m.ports:
			var e: Variant = empties.get(port)
			if typeof(e) != TYPE_ARRAY or (e as Array).size() != 3:
				errs.append("%s: Port '%s' fehlt als Empty" % [m.id, port])
				continue
			var ev: Array = e
			var ex: float = ev[0]
			var ey: float = ev[1]
			var ez: float = ev[2]
			var want: Vector2i = m.ports[port]
			if (
				absf(ex - want.x) > MANIFEST_TOL
				or absf(ey - want.y) > MANIFEST_TOL
				or absf(ez - PORT_HEIGHT) > MANIFEST_TOL
			):
				errs.append("%s: Port '%s' %s ≠ Empty %s" % [m.id, port, want, ev])
	for it: ItemDef in d.factory.items:
		if it.model != "" and _manifest_model(root, it.model, cache).is_empty():
			errs.append("%s: Modell '%s' fehlt im Manifest" % [it.id, it.model])
	return errs


static func _manifest_model(
	root: String, model: String, cache: Dictionary[String, Dictionary]
) -> Dictionary:
	var slash: int = model.rfind("/")
	if slash <= 0:
		return {}
	var folder: String = model.left(slash)
	if not cache.has(folder):
		var path: String = root.path_join(folder).path_join("manifest.json")
		var parsed: Variant = null
		if FileAccess.file_exists(path):
			var json: JSON = JSON.new()
			if json.parse(FileAccess.get_file_as_string(path)) == OK:
				parsed = json.data
		cache[folder] = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	var models: Variant = cache[folder].get("models", {})
	if typeof(models) != TYPE_DICTIONARY:
		return {}
	var v: Variant = (models as Dictionary).get(model.substr(slash + 1), {})
	return v if typeof(v) == TYPE_DICTIONARY else {}
