class_name FactoryPlan
extends FactoryPlanCore
## Planungsrechner des Werks (M5.9 Teil 1, Paket C; Konzept `docs/HOLZWIRTSCHAFT.md` 6.1, 11.1;
## umgebaut aus [FactoryFlow]): rechnet aus einer [FactoryMap] und ihrem [FactoryNet] den
## Gleichgewichtszustand im Dauerbetrieb (Teile je Sekunde) samt Strom-Fixpunkt und Märkten.
## Keine Item-Simulation: Der Balancing-Simulator rechnet das Werk damit statt mit 10-Hz-Takten,
## der Test-Orakel-Assert W6 vergleicht ihn mit der echten Item-Simulation (± 3 %).
##
## Modell:
## - Knoten = Teile mit Ports, Kanten = Bandsegmente des Netzes (Ketten verschiedener Stufe zu einer
##   Kante verschmolzen, Kapazität = langsamste Stufe, Link = ein Teil je Takt).
## - Gemischte Bänder: Eine Kante trägt eine Zusammensetzung (Gut → Rate). Nimmt das Ende nur
##   einen Teil davon an, blockiert das falsche Teil am Kopf alles: Skalierung der Kante
##   s = min(1, Kapazität / Angebot, min über Güter von Aufnahme / Angebot).
## - Rechnung: erst ein Vorwärtslauf ohne Rückstau (optimistisches Angebot), dann abwechselnd
##   Aufnahme rückwärts und Angebot vorwärts in fester topologischer Reihenfolge (Kahn, kleinster
##   Index zuerst, Zyklen nach Index gebrochen) bis zum Fixpunkt (größter Fixpunkt).
## - Maschine: Zyklen je s = min(φ · Schicht / Zyklus, kleinste Zutat / Menge, Rückstau Haupt- und
##   verbundener Seitenausgang). Unverbundener Seitenausgang → Reststoff-Haufen bzw. Fackel,
##   unverbundener Hauptausgang → Stillstand. Weichen, Zusammenführung, Lager, Sortierweiche
##   wie in Abschnitt 4.2 (Reihum = gleiche Anteile mit Überlauf an freie Ausgänge).
## - Strom (6.1): Netze = Zusammenhangskomponenten sich überlappender Kreise von Kraftwerken und
##   Verteilerkästen; je Netz D (Maschinen · Auslastung · Schicht^1,6) und A (Kraftwerke nach
##   Brennstoffzulauf), φ = min(1, A / D), Last = D / A. Kraftwerke nehmen nur so viel Brennstoff
##   auf, wie die Last braucht. Fixpunkt wie in [FactoryFlow]: monoton fallendes φ, danach
##   Bisektion mit fester Schrittzahl.
## - Annahme: Zulauf = Weltstämme / Losgröße (Lose je s) wird auf die Annahmen verteilt (Wasser-
##   füllung nach Platz); was keine Annahme aufnimmt, geht als Rohholz an den Händler ([member
##   Result.overflow_s]).
## - Verladestation: Durchsatz der Route ([method FactoryLogistics.Route.items_per_s]), verkauft
##   am Markt der Route.
##
## Reine Logik ohne Nodes, deterministisch (feste Reihenfolgen, keine Hash-Iteration über
## Ergebnisse), alles in double.

var _nets: Array[PackedInt32Array] = []
var _net_d: PackedFloat64Array = []
var _net_a: PackedFloat64Array = []
var _falling: bool = false


## Preis-Rahmen für [method income_per_s].
class PriceCtx:
	extends RefCounted
	## Statistik-Bäume je Los (Etikett-Bäume eines Stamm-Loses).
	var lot_trees: float = 1.0
	var price_mult: float = 1.0
	## Fremdvergabe-Stückpreis ([method FactoryLogistics.raw_unit]).
	var raw_unit: float = 1.0


## Ergebnis (Raten in Teilen je Sekunde, Strom in MW).
class Result:
	extends RefCounted
	## Erzeugung je Gut (Haupt- und Nebenausgang, Asche; Rohholz = Annahme-Zufuhr).
	var goods_rate: Dictionary[String, float] = {}
	## Verkauf: Markt → Gut → Rate.
	var sell_rate: Dictionary[String, Dictionary] = {}
	## Je Brennstoff-Gut: Erzeugung − Rezept-Verbrauch − Verbrennung − Verkauf (Überschuss > 0).
	var fuel_balance: Dictionary[String, float] = {}
	var burn: Dictionary[String, float] = {}
	var consumed: Dictionary[String, float] = {}
	var spill: Dictionary[String, float] = {}
	var flare: float = 0.0
	## φ des knappsten Netzes (1, wenn alles versorgt), je Netz, Bedarf und Angebot in MW.
	var phi: float = 1.0
	var phi_net: PackedFloat64Array = []
	var demand_mw: float = 0.0
	var supply_mw: float = 0.0
	var unpowered: int = 0
	## Zyklen je s je Maschine (Teil-ID).
	var cycles: Dictionary[int, float] = {}
	## Annahme: Angebot, aufgenommen und Rohholz-Überlauf in Losen je s.
	var intake_offer_s: float = 0.0
	var intake_taken_s: float = 0.0
	var overflow_s: float = 0.0
	## Verkaufswert in P₀-Einheiten je Baum je s ohne Rohholz, Rohholz-Lose je s am Händler.
	var sale_value_s: float = 0.0
	var log_sold_s: float = 0.0
	## "none", "intake", "power", "unpowered", "belt:<Segment>" oder "node:<Teil>".
	var bottleneck: String = "intake"
	var nodes: int = 0
	var edges: int = 0
	var iterations: int = 0
	var rounds: int = 0

	## Verkaufte Menge von [param good] über alle Märkte.
	func sold(good: String) -> float:
		var t: float = 0.0
		for m: String in sell_rate:
			t += (sell_rate[m] as Dictionary).get(good, 0.0)
		return t

	## Anteil der Annahme, der als Rohholz überläuft (0 … 1).
	func overflow_share() -> float:
		return overflow_s / intake_offer_s if intake_offer_s > EPS else 0.0


## Rechnet [param map] mit den Daten [param p_fd] im Rahmen [param p_ctx].
static func solve(
	p_fd: DefsFactory3.Factory3Def, map: FactoryMap, p_ctx: FactoryPlanContext
) -> Result:
	var s: FactoryPlan = FactoryPlan.new()
	s.fd = p_fd
	s.ctx = p_ctx
	s._map = map
	s._net = p_ctx.net if p_ctx.net != null else FactoryNet.build(p_fd, map)
	return s._run()


## Einkommen je Sekunde: Σ Verkauf · V · Markt-Faktor · Bäume je Los · Preis-Multiplikator plus
## Rohholz (Händler und Überlauf) zum Fremdvergabe-Preis (Abschnitt 1.2, 1.4).
static func income_per_s(r: Result, pc: PriceCtx) -> float:
	return (r.sale_value_s + r.log_sold_s * pc.raw_unit) * pc.lot_trees * pc.price_mult


func _run() -> Result:
	var r: Result = Result.new()
	_log = fd.item_index("log")
	_build()
	r.nodes = _ids.size()
	r.edges = _src.size()
	_build_power()
	_assign_recipes()
	_solve_power(r)
	_collect(r)
	return r


# --- Strom-Netze -------------------------------------------------------------------------------


func _build_power() -> void:
	var n_nodes: int = _ids.size()
	_node_net.resize(n_nodes)
	_node_net.fill(NO_NET)
	var members: Array[int] = []
	for n: int in n_nodes:
		if _def[n].radius_m > 0:
			members.append(n)
	var parent: Dictionary[int, int] = {}
	for m: int in members:
		parent[m] = m
	for i: int in members.size():
		for j: int in range(i + 1, members.size()):
			var a: int = members[i]
			var b: int = members[j]
			var reach: float = float(_def[a].radius_m + _def[b].radius_m)
			if _center(a).distance_squared_to(_center(b)) <= reach * reach:
				_union(parent, a, b)
	var comp_of: Dictionary[int, int] = {}
	var comps: Array[PackedInt32Array] = []
	for m: int in members:
		var root: int = _find(parent, m)
		if not comp_of.has(root):
			comp_of[root] = comps.size()
			comps.append(PackedInt32Array())
		var members_of: PackedInt32Array = comps[comp_of[root]]
		members_of.append(m)
		comps[comp_of[root]] = members_of
	_nets = comps
	for m: int in members:
		_node_net[m] = comp_of[_find(parent, m)]
	for n: int in n_nodes:
		if _node_net[n] != NO_NET or not _def[n].is_machine():
			continue
		for k: int in _nets.size():
			var hit: bool = false
			for m: int in _nets[k]:
				var rr: float = float(_def[m].radius_m)
				hit = hit or _center(n).distance_squared_to(_center(m)) <= rr * rr
			if hit:
				_node_net[n] = k
				break
	_phi.resize(_nets.size())
	_phi.fill(1.0)
	_load.resize(_nets.size())
	_load.fill(1.0)
	_net_d.resize(_nets.size())
	_net_a.resize(_nets.size())
	_duty.resize(n_nodes)
	_duty.fill(0.0)
	_cycle_now.resize(n_nodes)
	_cycle_now.fill(0.0)
	_gen.resize(n_nodes)
	_gen.fill(0.0)
	_diesel_ok.resize(n_nodes)
	_diesel_ok.fill(0)
	var has_tank: bool = false
	for n: int in n_nodes:
		has_tank = has_tank or _def[n].kind == DefsFactory3.KIND_TANK
	var pool: int = ctx.diesel_aggregates(fd) if has_tank else 0
	for n: int in n_nodes:
		if _def[n].is_plant() and _def[n].diesel and pool > 0:
			_diesel_ok[n] = 1
			pool -= 1


func _center(n: int) -> Vector2:
	var c: Vector2i = FactoryMap.center_m(_def[n], _part[n])
	return Vector2(c)


static func _find(parent: Dictionary[int, int], x: int) -> int:
	var r: int = x
	while parent[r] != r:
		r = parent[r]
	return r


static func _union(parent: Dictionary[int, int], a: int, b: int) -> void:
	var ra: int = _find(parent, a)
	var rb: int = _find(parent, b)
	if ra != rb:
		parent[maxi(ra, rb)] = mini(ra, rb)


func _solve_power(r: Result) -> void:
	var rounds: int = 0
	r.iterations += _iterate()
	rounds += 1
	_measure_power()
	if not ctx.ignore_power:
		var settled: bool = false
		while rounds < MAX_POWER_ROUNDS and not settled:
			settled = _update_power(false)
			r.iterations += _iterate()
			rounds += 1
			_measure_power()
		if not settled and _falling:
			_bisect(r)
	r.rounds = rounds


## Setzt φ und Last aus D und A; gibt true zurück, wenn beides unverändert blieb. Mit
## [param dry] wird nur geprüft, ob φ noch fällt.
func _update_power(dry: bool) -> bool:
	var stable: bool = true
	_falling = false
	for k: int in _nets.size():
		var d: float = _net_d[k]
		var a: float = _net_a[k]
		var np: float = _phi[k]
		if d > 0.0 and _load[k] >= 1.0 - 1e-9:
			np = minf(_phi[k], a / d)
		var nl: float = 0.0
		if d > 0.0:
			nl = 1.0 if a <= 0.0 else clampf(_load[k] * d / a, 0.0, 1.0)
		if _phi[k] - np > 1e-12:
			_falling = true
		if _phi[k] - np > 1e-12 or absf(_load[k] - nl) > 1e-9:
			stable = false
			if not dry:
				_phi[k] = np
				_load[k] = nl
	return stable


## Kein Fixpunkt in Sicht: je Netz φ ∈ [0, φ] per Bisektion, Netze nacheinander (feste Reihenfolge).
func _bisect(r: Result) -> void:
	for _sweep: int in 2:
		for k: int in _nets.size():
			if _net_d[k] <= 0.0:
				continue
			var lo: float = 0.0
			var hi: float = _phi[k]
			_load[k] = 1.0
			for i: int in POWER_BISECT_STEPS:
				_phi[k] = (lo + hi) * 0.5
				r.iterations += _iterate()
				_measure_power()
				if _net_a[k] >= _net_d[k] * _phi[k]:
					lo = _phi[k]
				else:
					hi = _phi[k]
			_phi[k] = lo
			r.rounds += POWER_BISECT_STEPS
	r.iterations += _iterate()
	_measure_power()


func _measure_power() -> void:
	_net_d.fill(0.0)
	_net_a.fill(0.0)
	for n: int in _ids.size():
		var k: int = _node_net[n]
		if k < 0:
			continue
		if _def[n].is_machine():
			var sh: float = float(_part[n].shift) / 100.0
			_net_d[k] += float(_def[n].power_kw) / 1000.0 * pow(sh, fd.shift_power_exp) * _duty[n]
		elif _def[n].is_plant():
			_net_a[k] += _gen[n]


# --- Ergebnis ----------------------------------------------------------------------------------


func _collect(r: Result) -> void:
	r.phi_net = _phi.duplicate()
	for k: int in _nets.size():
		r.demand_mw += _net_d[k]
		r.supply_mw += _net_a[k]
		if _net_d[k] > 0.0:
			r.phi = minf(r.phi, _phi[k])
	for n: int in _ids.size():
		_collect_node(r, n)
	_collect_balance(r)
	r.intake_offer_s = _lots_s() if _has_intake() else 0.0
	r.overflow_s = maxf(r.intake_offer_s - r.intake_taken_s, 0.0)
	r.log_sold_s += r.overflow_s
	if r.intake_offer_s > 0.0:
		r.goods_rate["log"] = r.intake_taken_s
	r.bottleneck = _bottleneck(r)


func _has_intake() -> bool:
	for n: int in _ids.size():
		if _def[n].kind == DefsFactory3.KIND_INTAKE:
			return true
	return false


func _add_rate(m: Dictionary, key: String, v: float) -> void:
	if v > 0.0:
		m[key] = (m.get(key, 0.0) as float) + v


func _collect_node(r: Result, n: int) -> void:
	var d: DefsFactory3.PartDef = _def[n]
	if d.kind == DefsFactory3.KIND_INTAKE:
		for pn: String in DefsFactory3.OUTPUT_PORTS:
			if _out_e[n].has(pn):
				var e: int = _out_e[n][pn]
				r.intake_taken_s += _total(_off[e]) * _s[e]
	elif d.is_machine():
		_collect_machine(r, n)
	elif d.is_plant():
		_collect_plant(r, n)
	elif d.kind == DefsFactory3.KIND_STATION and _in_e[n].has("in"):
		_collect_station(r, n)
	elif d.is_sell_point() and _in_e[n].has("in"):
		_collect_market(r, n, d.market)
	if (
		d.is_machine()
		and d.unpowered_pct <= 0
		and _node_net[n] < 0
		and not ctx.ignore_power
		and _rec[n] != null
	):
		r.unpowered += 1


func _collect_machine(r: Result, n: int) -> void:
	var rc: DefsFactory3.RecipeDef = _rec[n]
	if rc == null:
		return
	var c: float = _cycle_now[n]
	r.cycles[_ids[n]] = c
	for i: int in rc.in_goods.size():
		_add_rate(r.consumed, rc.in_goods[i], c * float(rc.in_qty[i]))
	for i: int in rc.out_goods.size():
		_add_rate(r.goods_rate, rc.out_goods[i], c * float(rc.out_qty[i]))
	for i: int in rc.side_goods.size():
		var made: float = c * float(rc.side_qty[i])
		_add_rate(r.goods_rate, rc.side_goods[i], made)
		if not _out_e[n].has("out_side"):
			if rc.side_sink == DefsFactory3.SINK_FLARE:
				r.flare += made
			else:
				_add_rate(r.spill, rc.side_goods[i], made)


func _collect_plant(r: Result, n: int) -> void:
	var d: DefsFactory3.PartDef = _def[n]
	if d.diesel or not _in_e[n].has("in"):
		return
	var e: int = _in_e[n]["in"]
	var burnt: float = 0.0
	for g: int in _off[e]:
		if d.fuels.has(fd.items[g].id):
			var v: float = (_off[e][g] as float) * _s[e]
			_add_rate(r.burn, fd.items[g].id, v)
			burnt += v
	if d.ash_every > 0:
		var ash: float = burnt / float(d.ash_every)
		_add_rate(r.goods_rate, "ash", ash)
		if not _out_e[n].has("out_side"):
			_add_rate(r.spill, "ash", ash)


func _collect_station(r: Result, n: int) -> void:
	var rt: FactoryLogistics.Route = _route_of(n)
	if rt != null:
		_collect_market(r, n, rt.market)


## Was am Eingang von [param n] ankommt, geht an den Markt [param market] (Verladestation mit
## Route oder Verkaufsstelle).
func _collect_market(r: Result, n: int, market: String) -> void:
	var e: int = _in_e[n]["in"]
	var m: DefsFactory3.MarketDef = fd.market(market)
	if m == null:
		return
	var sold: Dictionary = r.sell_rate.get(market, {})
	for g: int in _off[e]:
		var v: float = (_off[e][g] as float) * _s[e]
		if v <= 0.0:
			continue
		var it: DefsFactory3.ItemDef = fd.items[g]
		sold[it.id] = (sold.get(it.id, 0.0) as float) + v
		if g == _log:
			r.log_sold_s += v
		else:
			var factor: float = m.finance_factor if it.stage >= 4 else 1.0
			r.sale_value_s += v * it.value * factor
	r.sell_rate[market] = sold


func _collect_balance(r: Result) -> void:
	for it: DefsFactory3.ItemDef in fd.items:
		if it.fuel_mws <= 0:
			continue
		var made: float = r.goods_rate.get(it.id, 0.0)
		var bal: float = (
			made
			- (r.consumed.get(it.id, 0.0) as float)
			- (r.burn.get(it.id, 0.0) as float)
			- r.sold(it.id)
		)
		r.fuel_balance[it.id] = bal


func _bottleneck(r: Result) -> String:
	if r.unpowered > 0:
		return "unpowered"
	if r.phi < 1.0 - 1e-6:
		return "power"
	if r.overflow_s <= 1e-6:
		return "intake"
	var worst: float = 0.0
	var pick: int = -1
	for e: int in _src.size():
		var lost: float = _total(_off[e]) * (1.0 - _s[e])
		if _lim[e] != 0 and lost > worst + 1e-12:
			worst = lost
			pick = e
	if pick < 0:
		return "none"
	if _lim[pick] == 1:
		return "belt:%d" % _seg[pick]
	return "node:%d" % (_ids[_dst[pick]] if _dst[pick] >= 0 else _ids[_src[pick]])
