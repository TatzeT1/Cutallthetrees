class_name WorksCardModel
extends RefCounted
## Daten der Werks-Karte (E am Bauteil; M5.9 Paket UI, `docs/HOLZWIRTSCHAFT.md` 7.2): Typ, Status,
## Rezept mit den freien Alternativen, Schichtmodell, Bandstufe, Sortierfilter, Inhalt, Ist-Rate
## (letzte 60 s, [method FactorySim.rates]) und Soll-Rate (Planungsrechner [FactoryPlan]),
## Strom, Erstattung beim Abriss. Aus der Karte entstehen Befehle ([method config_command],
## [method remove_command]). Reine Logik ohne Nodes.
##
## Ist und Soll sind Raten je Gut für das ganze Werk (die Item-Simulation zählt je Gut, nicht je
## Maschine): Ist = erzeugte Teile je Minute, Soll = Gleichgewicht bei reichlichem Zulauf.

## Fenster der Ist-Rate in Takten (60 s bei 10 Hz).
const IST_TICKS: int = 600


## Eine Zeile der Karte: Gut, Ist und Soll in Teilen je Minute.
class Rate:
	extends RefCounted
	var good: String = ""
	var ist: float = 0.0
	var soll: float = 0.0
	## "main" oder "side" (Haupt- bzw. Nebenausgang).
	var role: String = "main"


## Auswahlpunkt (Rezept, Schicht, Bandstufe): Wert, frei oder nicht, aktuell oder nicht und der
## Knoten, der ihn freischaltet.
class Choice:
	extends RefCounted
	var id: String = ""
	var value: int = 0
	var open: bool = true
	var current: bool = false
	var unlock_id: String = ""


var id: int = 0
var type: String = ""
var found: bool = false
var kind: String = ""
var machine: bool = false
var belt: bool = false
var sorter: bool = false
var station: bool = false
## Maschinen-Status (Name aus [constant FactorySim.STATUS_NAMES]) und Rezept.
var status: String = ""
var recipe: String = ""
var recipes: Array[Choice] = []
var shifts: Array[Choice] = []
var shift: int = 100
var belts: Array[Choice] = []
var mk: int = 1
## Sortierweiche: Filter je Ausgang (links, geradeaus, rechts) und die wählbaren Werte.
var filters: PackedStringArray = []
var rates: Array[Rate] = []
## Soll-Zyklen je Minute der Maschine (Planungsrechner) und Auslastung (Ist/Soll der Zyklen 0 … 1).
var cycles_min: float = 0.0
## Strom: Bedarf der Maschine in kW und φ des Netzes (1 = voll versorgt).
var power_kw: int = 0
var phi: float = 1.0
## Inhalt des Teils {Gut: Anzahl}.
var contents: Dictionary = {}
## Erstattung beim Abriss.
var refund: float = 0.0
## Verladestation: Markt und Zahl der Lieferwagen.
var market: String = ""
var trucks: int = 0
var markets: Array[Choice] = []


## Karte des Teils [param part_id]; [member found] = false, wenn es das Teil nicht gibt.
static func build(
	s: GameSession, w: FactoryWorks, part_id: int, plan: FactoryPlan.Result
) -> WorksCardModel:
	var c: WorksCardModel = WorksCardModel.new()
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var p: FactoryMap.Part = w.map.part(part_id)
	if p == null:
		return c
	var def: DefsFactory3.PartDef = fd.part(p.type)
	if def == null:
		return c
	c.found = true
	c.id = part_id
	c.type = p.type
	c.kind = def.kind
	c.machine = def.is_machine()
	c.belt = def.is_belt()
	c.sorter = def.kind == DefsFactory3.KIND_SORTER
	c.station = def.kind == DefsFactory3.KIND_STATION
	c.recipe = p.recipe
	c.shift = p.shift
	c.mk = p.mk
	c.filters = p.filters.duplicate()
	c.refund = FactoryBuild.refund_of(fd, w.map, part_id)
	c.contents = w.sim.part_contents(part_id)
	if c.machine:
		c.status = w.sim.status_of(part_id)
		c._fill_machine(s, w, p, def, plan)
	if c.belt:
		c._fill_belts(s, p)
	if c.station:
		c._fill_station(s, w, part_id)
	var net_i: int = w.sim.power.net_index(part_id)
	if net_i >= 0:
		c.phi = float(w.sim.power.phi(net_i)) / 1024.0
	return c


func _fill_machine(
	s: GameSession,
	w: FactoryWorks,
	p: FactoryMap.Part,
	def: DefsFactory3.PartDef,
	plan: FactoryPlan.Result
) -> void:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var ok: Callable = FactoryUnlocks.recipe_check(s.defs, s.state)
	for r: DefsFactory3.RecipeDef in fd.recipes_for(def.id):
		var ch: Choice = Choice.new()
		ch.id = r.id
		ch.open = ok.call(r.id)
		ch.unlock_id = r.unlock
		ch.current = r.id == p.recipe
		recipes.append(ch)
	var open: PackedStringArray = FactoryUnlocks.of(s.defs, s.state)
	for step: int in fd.shift_steps:
		var sc: Choice = Choice.new()
		sc.value = step
		sc.id = "shift_%d" % step
		sc.open = step <= 100 or open.has(sc.id)
		sc.unlock_id = sc.id
		sc.current = step == p.shift
		shifts.append(sc)
	power_kw = roundi(float(def.power_kw) * pow(float(p.shift) / 100.0, fd.shift_power_exp))
	var rec: DefsFactory3.RecipeDef = fd.recipe(p.recipe)
	if rec == null:
		return
	var produced: Dictionary = w.sim.rates(IST_TICKS).get("produced", {})
	var goals: Array[Array] = [[rec.out_goods, "main"], [rec.side_goods, "side"]]
	for pair: Array in goals:
		for good: String in pair[0] as PackedStringArray:
			var row: Rate = Rate.new()
			row.good = good
			row.role = pair[1]
			row.ist = produced.get(good, 0.0)
			row.soll = (plan.goods_rate.get(good, 0.0) as float) * 60.0 if plan != null else 0.0
			rates.append(row)
	if plan != null:
		cycles_min = (plan.cycles.get(p.id, 0.0) as float) * 60.0


func _fill_belts(s: GameSession, p: FactoryMap.Part) -> void:
	var open: PackedStringArray = FactoryUnlocks.of(s.defs, s.state)
	for b: DefsFactory3.BeltDef in s.defs.factory3.belts:
		var ch: Choice = Choice.new()
		ch.value = b.mk
		ch.id = "belt_mk%d" % b.mk
		ch.open = b.unlock == "" or open.has(b.unlock)
		ch.unlock_id = b.unlock
		ch.current = b.mk == p.mk
		belts.append(ch)


func _fill_station(s: GameSession, w: FactoryWorks, part_id: int) -> void:
	market = w.route_market.get(part_id, "")
	trucks = w.route_trucks.get(part_id, 0)
	for m: DefsFactory3.MarketDef in s.defs.factory3.markets:
		var ch: Choice = Choice.new()
		ch.id = m.id
		ch.open = FactoryUnlocks.market_open(s.defs, s.state, m.id)
		ch.unlock_id = m.unlock
		ch.current = m.id == market
		markets.append(ch)


## Auslastung der Maschine (0 … 1): Ist-Rate des Hauptguts im Verhältnis zur Soll-Rate.
func utilization() -> float:
	for r: Rate in rates:
		if r.role == "main" and r.soll > 1e-9:
			return clampf(r.ist / r.soll, 0.0, 1.0)
	return 0.0


## Die Güter, die ein Sortierfilter wählen kann (alle Güter des Werks).
static func filter_goods(fd: DefsFactory3.Factory3Def) -> PackedStringArray:
	var out: PackedStringArray = []
	for it: DefsFactory3.ItemDef in fd.items:
		out.append(it.id)
	return out


# --- Befehle ---------------------------------------------------------------------------------


## Befehl für eine geänderte Einstellung ([param key] "recipe", "shift", "mk" oder "filters").
func config_command(key: String, value: Variant) -> Dictionary:
	match key:
		"recipe":
			return GameCommand.f3_config(id, str(value))
		"shift":
			var step: int = value
			return GameCommand.f3_config(id, "", step)
		"mk":
			var tier: int = value
			return GameCommand.f3_config(id, "", 0, tier)
		"filters":
			return GameCommand.f3_config(id, "", 0, 0, value as PackedStringArray)
	return {}


func remove_command() -> Dictionary:
	return GameCommand.f3_remove(id, type)


func route_command(target: String, count: int) -> Dictionary:
	return GameCommand.station_route(id, target, count)
