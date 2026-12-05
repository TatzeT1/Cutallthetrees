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


## Fabrik-Umbau Paket B: Zeile „braucht/liefert“ (Standardrezept, Nennleistung je Minute), Eingang
## mit Rate (Ist, Soll), Stillstandsgrund mit Anweisung, Puffer und Handbetrieb.
var spec_in: Array[Rate] = []
var spec_out: Array[Rate] = []
## Eingangs-Raten; [member Rate.ist] < 0 = unbekannt (nur Soll aus dem Plan).
var inputs: Array[Rate] = []
## Ausgangs-Raten für Teile ohne Rezept (Annahme: Stämme; Lager und Station: keine).
var outputs: Array[Rate] = []
## Kurztext (Key) für Teile ohne Rezept: was das Teil braucht und liefert.
var io_key: String = ""
var io_args: Array = []
## Stillstandsgrund (Key + Platzhalter, "" = läuft bzw. kein Grund) und ob es ein Stau/Mangel ist.
var why_key: String = ""
var why_args: Array = []
## Handbetrieb: Anteil in % ohne Netz (0 = keiner) und ob die Maschine gerade ohne Netz steht.
var hand_pct: int = 0
var off_grid: bool = false
## Puffer: belegt und Fassungsvermögen (Annahme: Lose; Lager: Teile), 0 = kein Puffer.
var buffer_used: int = 0
var buffer_cap: int = 0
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
## Störung: Restzeit in Sekunden (Status "halted"), sonst 0.
var halt_left_s: float = 0.0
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
## Annahme: Zulauf-Zeilen als `[Key, Argumente]` (Abholer, Hand, Hinweis; Paket K1). Argumente
## roh: bei CARD_FEED_HAUL Stämme/min und Sekunden seit der letzten Lieferung.
var feed_lines: Array[Array] = []
## Verkaufsstelle: ja/nein, verkaufte Teile und Erlös je Minute (Planungsrechner; −1 = unbekannt).
var sell_point: bool = false
var sell_goods_min: float = -1.0
var sell_money_min: float = -1.0
## Letzter Verkauf (Playtest B5): Teile, Geld, Sekunden her; −1 = noch keiner.
var sell_last_qty: int = 0
var sell_last_money: float = 0.0
var sell_last_ago_s: float = -1.0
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
		if w.sim.is_halted(part_id):
			c.status = "halted"
			c.halt_left_s = c._halt_left_s(s, w, part_id)
		c._fill_machine(s, w, p, def, plan)
	if c.belt:
		c._fill_belts(s, p)
	if c.station:
		c._fill_station(s, w, part_id)
	var net_i: int = w.sim.power.net_index(part_id)
	if net_i >= 0:
		c.phi = float(w.sim.power.phi(net_i)) / 1024.0
	c.off_grid = net_i < 0
	c._fill_io(s, w, p, def, plan)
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


# --- Fabrik-Umbau Paket B: braucht/liefert, Eingang, Stillstandsgrund, Puffer ------------------


func _rate(good: String, soll: float, ist: float, role: String) -> Rate:
	var r: Rate = Rate.new()
	r.good = good
	r.soll = soll
	r.ist = ist
	r.role = role
	return r


func _fill_io(
	s: GameSession,
	w: FactoryWorks,
	p: FactoryMap.Part,
	def: DefsFactory3.PartDef,
	plan: FactoryPlan.Result
) -> void:
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	hand_pct = def.unpowered_pct
	match def.kind:
		DefsFactory3.KIND_MACHINE:
			_fill_machine_io(fd, w, p, def)
		DefsFactory3.KIND_INTAKE:
			io_key = "CARD_IO_INTAKE"
			buffer_used = contents.get("log", 0) as int
			buffer_cap = def.buffer
			_fill_feed_lines(s, w, p.id)
			if plan != null and plan.intake_offer_s > 0.0:
				outputs.append(_rate("log", plan.intake_taken_s * 60.0, -1.0, "main"))
			if w.net.segment_from(p.id, "out_main") == null:
				_why("CARD_WHY_INTAKE_OPEN")
			elif buffer_cap > 0 and buffer_used >= buffer_cap:
				_why("CARD_WHY_INTAKE_FULL")
			else:
				var acc: int = w.sim.intake_acc(p.id)
				if acc > 0:
					_why("CARD_WHY_INTAKE_LOT", [acc, fd.lot_stems])
			if not w.has_buyer(p.id):
				feed_lines.append(["CARD_FEED_NO_BUYER", []])
		DefsFactory3.KIND_STORAGE, DefsFactory3.KIND_STATION:
			io_key = (
				"CARD_IO_STORAGE" if def.kind == DefsFactory3.KIND_STORAGE else "CARD_IO_STATION"
			)
			if def.is_sell_point():
				io_key = "CARD_IO_SELL_POINT"
				_fill_sell(s, plan, def, w, p.id)
			buffer_used = 0
			for good: String in contents:
				buffer_used += contents[good] as int
			buffer_cap = (
				def.stacks * def.stack_size if def.kind == DefsFactory3.KIND_STORAGE else def.buffer
			)
			_fill_feed(fd, w, p, plan)
			if (
				buffer_cap > 0
				and buffer_used >= buffer_cap
				and def.kind == DefsFactory3.KIND_STORAGE
			):
				_why("CARD_WHY_STORE_FULL")
		DefsFactory3.KIND_PLANT:
			io_key = "CARD_IO_PLANT"
			io_args = [def.radius_m, FactoryNodes.idiv(def.power_kw, 1000)]
		_:
			if def.is_belt():
				io_key = "CARD_IO_BELT"


## Zulauf der Annahme [param part_id]: Abholer (Rate, zuletzt), von Hand eingelegt, Hinweis je Lage.
func _fill_feed_lines(s: GameSession, w: FactoryWorks, part_id: int) -> void:
	var haulers: bool = false
	for n: Variant in s.state.progress.piles.crews.values():
		if (n as int) > 0:
			haulers = true
	if not haulers:
		feed_lines.append(["CARD_FEED_NO_HAULERS", []])
	else:
		var ago: float = w.fed_ago_s(part_id)
		if ago < 0.0:
			feed_lines.append(["CARD_FEED_HAUL_NONE", []])
		else:
			# Stämme/min und Sekunden seit der letzten Lieferung (die Karte formatiert sie).
			feed_lines.append(["CARD_FEED_HAUL", [w.fed_per_min(part_id), ago]])
		feed_lines.append(["CARD_FEED_HINT", []])
		_fill_deliverers(s, w, part_id)
	var hand: int = w.fed_hand.get(part_id, 0)
	if hand > 0:
		feed_lines.append(["CARD_FEED_HAND", [hand]])


## Restzeit (s) der längsten Störung, die die Maschine [param part_id] anhält (Baum/Protest am
## Teil, Gewitter im selben Stromnetz).
func _halt_left_s(s: GameSession, w: FactoryWorks, part_id: int) -> float:
	var net_i: int = w.sim.power.net_index(part_id)
	var left: int = 0
	for n: IncidentState.Incident in s.state.incidents.list:
		var hit: bool = n.part == part_id
		if n.kind == "storm" and net_i >= 0 and w.sim.power.net_index(n.part) == net_i:
			hit = true
		if hit and (n.kind == "tree_fall" or n.kind == "protest" or n.kind == "storm"):
			left = maxi(left, n.left)
	return float(left) / 10.0


## Wer liefert an die Annahme [param part_id] (HR-Tafel): je Abholer-Art zugewiesene und
## automatische Köpfe und die mögliche Menge (Stämme/min). `[CARD_FEED_WHO, [Art, zugewiesen,
## automatisch, Stämme/min]]`. Die Standard-Köpfe verteilen sich nach freiem Platz auf alle
## Annahmen: hier zählt nur ihr Anteil an dieser (Kommazahl).
func _fill_deliverers(s: GameSession, w: FactoryWorks, part_id: int) -> void:
	var h: DefsProgress.HaulersDef = s.defs.progress.haulers
	var hr: HrBoard = s.state.progress.hr
	var ids: PackedInt32Array = w.intake_ids()
	var d: float = s.sim.haul.front_distance(s.state, s.state.felled, h)
	var haul_mods: HaulMods = s.eco.modifiers(s.state).haul
	var load_mult: float = haul_mods.carrier_load_mult
	# Wie HaulSim.capacity_at: Abholer-Faktor und Personal-Zuweisung (R2-05).
	var mult: float = haul_mods.hauler_mult
	if not s.state.progress.piles.crews.is_empty():
		mult *= StaffEffects.haul_mult(s.defs, s.state)
	var part_share: float = _auto_share(w, ids, part_id)
	for k: DefsProgress.HaulerKind in h.kinds:
		if k.id == "truck":
			continue
		var n: int = s.state.progress.piles.crews.get(k.id, 0) as int
		var mine: int = mini(hr.count(k.id, HrBoard.intake_target(part_id)), n)
		var auto: float = float(hr.auto_count(k.id, n, ids)) * part_share
		if float(mine) + auto <= 0.0:
			continue
		var per_min: float = (
			(float(mine) + auto)
			* k.rate_at(d, load_mult if k.id == "carrier" else 1.0)
			* mult
			* 60.0
		)
		feed_lines.append(["CARD_FEED_WHO", [k.id, mine, auto, per_min]])


## Anteil der Standard-Abholer an der Annahme [param part_id]: nach freiem Platz aller Annahmen
## (sind alle voll, zu gleichen Teilen).
func _auto_share(w: FactoryWorks, ids: PackedInt32Array, part_id: int) -> float:
	if ids.size() <= 1:
		return 1.0 if ids.has(part_id) else 0.0
	var total: int = 0
	for other: int in ids:
		total += w.sim.intake_free(other)
	if total <= 0:
		return 1.0 / float(ids.size())
	return float(w.sim.intake_free(part_id)) / float(total)


## Verkaufsstelle: was der Plan am Markt verkauft (Teile und Geld je Minute).
func _fill_sell(
	s: GameSession,
	plan: FactoryPlan.Result,
	def: DefsFactory3.PartDef,
	w: FactoryWorks,
	part_id: int
) -> void:
	sell_point = true
	sell_last_ago_s = w.sale_ago_s(part_id)
	if sell_last_ago_s >= 0.0:
		var last: Vector2 = w.sale_last.get(part_id, Vector2.ZERO)
		sell_last_qty = roundi(last.x)
		sell_last_money = last.y
	if plan == null:
		return
	var goods: float = 0.0
	var sold: Dictionary = plan.sell_rate.get(def.market, {})
	for k: Variant in sold:
		goods += sold[k] as float
	sell_goods_min = goods * 60.0
	var per: float = FactoryWorks.money_per_unit(s.defs, s.eco.modifiers(s.state).price_mult)
	sell_money_min = plan.sale_value_s * per * 60.0


func _why(key: String, args: Array = []) -> void:
	why_key = key
	why_args = args


## Maschine: Nennrate je Minute (100 % Strom, gewählte Schicht), Eingang mit Ist/Soll, Grund.
func _fill_machine_io(
	fd: DefsFactory3.Factory3Def, w: FactoryWorks, p: FactoryMap.Part, def: DefsFactory3.PartDef
) -> void:
	var rec: DefsFactory3.RecipeDef = fd.recipe(p.recipe)
	if rec == null or rec.cycle_ticks <= 0:
		return
	var nominal: float = 60.0 * float(fd.tick_hz) / float(rec.cycle_ticks) * float(p.shift) / 100.0
	for i: int in rec.in_goods.size():
		spec_in.append(_rate(rec.in_goods[i], nominal * float(rec.in_qty[i]), -1.0, "in"))
	for i: int in rec.out_goods.size():
		spec_out.append(_rate(rec.out_goods[i], nominal * float(rec.out_qty[i]), -1.0, "main"))
	for i: int in rec.side_goods.size():
		spec_out.append(_rate(rec.side_goods[i], nominal * float(rec.side_qty[i]), -1.0, "side"))
	# Eingang: Soll aus den Soll-Zyklen des Plans, Ist aus der Erzeugung (Zyklen = Ausgang / Menge).
	var ist_cycles: float = 0.0
	if not rates.is_empty() and not rec.out_qty.is_empty() and rec.out_qty[0] > 0:
		ist_cycles = rates[0].ist / float(rec.out_qty[0])
	for i: int in rec.in_goods.size():
		var soll: float = cycles_min * float(rec.in_qty[i])
		inputs.append(_rate(rec.in_goods[i], soll, ist_cycles * float(rec.in_qty[i]), "in"))
	_machine_why(fd, w, p, def, rec)


func _machine_why(
	fd: DefsFactory3.Factory3Def,
	w: FactoryWorks,
	p: FactoryMap.Part,
	def: DefsFactory3.PartDef,
	rec: DefsFactory3.RecipeDef
) -> void:
	match status:
		"missing":
			var seg: FactoryNet.Segment = w.net.segment_into(p.id, "in")
			if seg == null:
				_why("CARD_WHY_NO_INPUT")
				return
			var up: FactoryMap.Part = w.map.part(seg.from_id) if seg.from_id >= 0 else null
			var up_def: DefsFactory3.PartDef = fd.part(up.type) if up != null else null
			var first: String = rec.in_goods[0] if not rec.in_goods.is_empty() else ""
			if up_def != null and up_def.kind == DefsFactory3.KIND_INTAKE and first == "log":
				var acc: int = w.sim.intake_acc(up.id)
				if acc > 0:
					_why("CARD_WHY_INTAKE_LOT", [acc, fd.lot_stems])
				else:
					_why("CARD_WHY_INTAKE_EMPTY")
			else:
				_why("CARD_WHY_WAIT_GOOD", [first])
		"out_full":
			_why(
				(
					"CARD_WHY_OUT_FULL"
					if w.net.segment_from(p.id, "out_main") != null
					else "CARD_WHY_OUT_OPEN"
				)
			)
		"wrong_item":
			_why("CARD_WHY_WRONG")
		"halted":
			_why("CARD_WHY_HALTED", [ceili(halt_left_s)])
		"no_power":
			var plant: DefsFactory3.PartDef = fd.part("power_wood")
			_why("CARD_WHY_NO_POWER", [plant.radius_m if plant != null else 40])
		"throttled":
			if off_grid and def.unpowered_pct > 0:
				_why("CARD_WHY_HAND", [def.unpowered_pct])
			else:
				_why("CARD_WHY_BROWNOUT")
		"running":
			if off_grid and def.unpowered_pct > 0:
				_why("CARD_WHY_HAND", [def.unpowered_pct])


## Lager/Station: Eingangsrate aus der Quelle am Eingang (Maschine: Plan-Rate ihres Rezepts).
func _fill_feed(
	fd: DefsFactory3.Factory3Def, w: FactoryWorks, p: FactoryMap.Part, plan: FactoryPlan.Result
) -> void:
	var seg: FactoryNet.Segment = w.net.segment_into(p.id, "in")
	if seg == null:
		return
	var up: FactoryMap.Part = w.map.part(seg.from_id) if seg.from_id >= 0 else null
	if up == null or plan == null:
		return
	var rec: DefsFactory3.RecipeDef = fd.recipe(up.recipe)
	var cyc: float = (plan.cycles.get(up.id, 0.0) as float) * 60.0
	if rec == null or cyc <= 0.0:
		return
	var port_goods: PackedStringArray = (
		rec.out_goods if seg.from_port == "out_main" else rec.side_goods
	)
	var qty: PackedInt32Array = rec.out_qty if seg.from_port == "out_main" else rec.side_qty
	for i: int in port_goods.size():
		inputs.append(_rate(port_goods[i], cyc * float(qty[i]), -1.0, "in"))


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
