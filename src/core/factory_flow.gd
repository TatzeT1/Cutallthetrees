class_name FactoryFlow
extends RefCounted
## Fluss-Rechner des Werks (M5.7 Holzwirtschaft Teil 1, `docs/HOLZWIRTSCHAFT.md` 6.2): rechnet
## den Gleichgewichtszustand bei Vollast (Quellen unbegrenzt, nur durch die Werksnorm der Bänder
## begrenzt) samt Strombilanz und anteiliger Drosselung. Keine Item-Simulation, keine Lager.
##
## Ablauf:
## 1. Graph aus dem Layout: Knoten = Bauteile in der Reihenfolge (Ebene, y, x), Kanten = ein
##    Ausgang und ein Eingang an derselben Stelle mit entgegengesetzter Normale. Kapazität jeder
##    Kante = Werksnorm. Ein Band trägt genau ein Gut (Sortenreinheit).
## 2. Güter vorwärts verteilen (Rezept-Automatik je Eingangsgut).
## 3. Abwechselnd rückwärts „Aufnahme“ a und vorwärts „Angebot“ o je Kante, Fluss = min(o, a),
##    in fester topologischer Reihenfolge (Zyklen nach Knotennummer gebrochen), bis die größte
##    Änderung < 1e-9 ist (höchstens [constant MAX_ITER]). Start optimistisch (o = a = Norm):
##    größter Fixpunkt.
##    Weiche: gleichmäßig mit Überlauf an freie Ausgänge; Überlaufweiche: erst geradeaus;
##    Zusammenführung: gleichmäßiger Anteil je Eingang, wenn der Ausgang begrenzt.
##    Maschine: Ausgang = min(Rate · φ, knappster Eingang / Verhältnis, Aufnahme des
##    Hauptausgangs); Nebenausgänge blockieren nie (Überschuss = Reststoff, Rohgas = Fackel).
## 4. Strom außen: φ = 1, Bedarf D (Nennleistung aller Maschinen) und Angebot A (Kraftwerke nach
##    Brennstoffzulauf) rechnen, φ = min(φ, A / D) (fällt monoton), Last = D·φ / A (Asche
##    lastabhängig); höchstens [constant MAX_POWER_ROUNDS] Runden. Fällt φ danach noch
##    (sich selbst speisende Ketten), wird der Fixpunkt φ = min(1, A(φ) / D) auf [0, φ] per
##    Bisektion mit fester Schrittzahl [constant POWER_BISECT_STEPS] bestimmt (A ist monoton
##    in φ, A(0) ≥ 0). Nach dem letzten φ läuft der Fluss immer noch einmal mit der Last.
##
## Gezählt wird die Erzeugung eines Stufenguts (Hauptausgang), auch wenn es weiterverarbeitet
## wird; Möbel mit Wertgewicht. Alles in double, feste Reihenfolge, keine Hash-Iteration.

const MAX_ITER: int = 64
const MAX_POWER_ROUNDS: int = 16
const POWER_BISECT_STEPS: int = 40
const EPS: float = 1e-9
## Unbegrenzte Aufnahme einer Senke (St/s).
const UNLIMITED: float = 1.0e12
## Status je Bauteil.
const STATUS_IDLE: int = 0
const STATUS_RUNNING: int = 1
const STATUS_MISSING_INPUT: int = 2
const STATUS_OUTPUT_BLOCKED: int = 3
const STATUS_THROTTLED: int = 4
const STATUS_NO_RECIPE: int = 5

var f: DefsFactory.FactoryDef
var ctx: Context
## Knoten (Index = Reihenfolge Ebene, y, x).
var _ent: Array[FactoryLayout.Entity] = []
var _layout_idx: PackedInt32Array = []
var _part: Array[DefsFactory.PartDef] = []
var _recipe: Array[DefsFactory.RecipeDef] = []
var _fuel: PackedStringArray = []
## Port-Name -> Kante je Knoten.
var _in: Array[Dictionary] = []
var _out: Array[Dictionary] = []
var _topo: PackedInt32Array = []
## Kanten.
var _src: PackedInt32Array = []
var _dst: PackedInt32Array = []
var _cap: PackedFloat64Array = []
var _good: PackedStringArray = []
var _o: PackedFloat64Array = []
var _a: PackedFloat64Array = []
var _phi: float = 1.0
var _load: float = 1.0
var _diesel_share: PackedFloat64Array = []


## Rahmen der Rechnung: freigeschaltete Veredelung, Werksnorm, Baureihe, Diesel-Vertrag.
class Context:
	extends RefCounted
	var level: int = 0
	var belt: float = 30.0
	var series: float = 1.0
	var diesel: float = 0.0
	var shift_exp: float = 1.6
	## Nur für Tests der reinen Logistik: Strom ignorieren (φ bleibt 1).
	var ignore_power: bool = false

	## Rahmen aus dem Ausbaustand der Veredelung [param p_level].
	static func for_level(fd: DefsFactory.FactoryDef, p_level: int) -> Context:
		var c: Context = Context.new()
		var ph: DefsFactory.PhaseDef = fd.phase(p_level)
		c.level = p_level
		c.belt = ph.belt
		c.series = ph.series
		c.diesel = ph.diesel
		c.shift_exp = fd.shift_power_exp
		return c


## Ergebnis (Abschnitt 6.2, Punkt 6).
class Result:
	extends RefCounted
	## Kapazität je Stufe 0 … 9 (St/s, Möbel wertgewichtet; Stufe 9 = Stufe 8).
	var stage_cap: PackedFloat64Array = []
	var demand_mw: float = 0.0
	var supply_mw: float = 0.0
	var phi: float = 1.0
	var load_factor: float = 1.0
	## Je Bauteil in Layout-Reihenfolge: Hauptausgang (Einheiten/s), Status, Rezept.
	var rate: PackedFloat64Array = []
	var status: PackedInt32Array = []
	var recipe: PackedStringArray = []
	## Erzeugung, Überlauf (Reststoff-Haufen) und Fackel je Gut (Einheiten/s).
	var produced: Dictionary[String, float] = {}
	var spill: Dictionary[String, float] = {}
	var fuel_burn: Dictionary[String, float] = {}
	var flare: float = 0.0
	## Darstellung (M5.7 Teil 3, [FactoryVisual]), je Bauteil in Layout-Reihenfolge: Gut und
	## Fluss am Eingang (Bänder, Weichen, Rampen), Stau (das Gut steht, weil die Maschine dahinter
	## nichts abgeben kann oder das Band ins Leere läuft), Überlauf des Nebenausgangs und sein Gut.
	var in_good: PackedStringArray = []
	var in_flow: PackedFloat64Array = []
	var jam: PackedByteArray = []
	var side_spill: PackedFloat64Array = []
	var side_good: PackedStringArray = []
	var nodes: int = 0
	var edges: int = 0
	var iterations: int = 0
	var rounds: int = 0

	## Kapazität der Stufe [param k] (0, wenn außerhalb).
	func cap(k: int) -> float:
		return stage_cap[k] if k >= 0 and k < stage_cap.size() else 0.0

	## Bilanz eines Guts: Erzeugung minus Verbrauch ist [method spill_of] (Überlauf).
	func spill_of(good: String) -> float:
		return spill.get(good, 0.0)


## Rechnet [param layout] mit den Daten [param fd] im Rahmen [param p_ctx].
static func solve(fd: DefsFactory.FactoryDef, layout: FactoryLayout, p_ctx: Context) -> Result:
	var s: FactoryFlow = FactoryFlow.new()
	s.f = fd
	s.ctx = p_ctx
	return s._run(layout)


func _run(layout: FactoryLayout) -> Result:
	var r: Result = Result.new()
	r.stage_cap.resize(DefsFactory.STAGES)
	r.stage_cap.fill(0.0)
	r.rate.resize(layout.entities.size())
	r.rate.fill(0.0)
	r.status.resize(layout.entities.size())
	r.status.fill(STATUS_IDLE)
	r.recipe.resize(layout.entities.size())
	var n_ent: int = layout.entities.size()
	r.in_good.resize(n_ent)
	r.in_flow.resize(n_ent)
	r.in_flow.fill(0.0)
	r.jam.resize(n_ent)
	r.jam.fill(0)
	r.side_spill.resize(n_ent)
	r.side_spill.fill(0.0)
	r.side_good.resize(n_ent)
	_build(layout)
	r.nodes = _ent.size()
	r.edges = _src.size()
	_phi = 1.0
	_load = 1.0
	_solve_power(r)
	r.phi = _phi
	r.load_factor = _load
	_collect(r)
	_collect_view(r)
	return r


## Strombilanz (Punkt 4): setzt φ und Last, Fluss und D/A passen danach zum letzten φ.
func _solve_power(r: Result) -> void:
	r.iterations += _iterate()
	r.rounds = 1
	var d: float = _demand()
	var a: float = _supply()
	if not ctx.ignore_power and d > 0.0 and a < d:
		var falling: bool = true
		while r.rounds < MAX_POWER_ROUNDS:
			var np: float = minf(_phi, a / d)
			if _phi - np < 1e-12:
				falling = false
				break
			_phi = np
			r.rounds += 1
			r.iterations += _iterate()
			a = _supply()
		if falling and minf(_phi, a / d) < _phi - 1e-12:
			# Kein Fixpunkt in Sicht: Bisektion zwischen 0 (zulässig) und φ (unzulässig).
			var lo: float = 0.0
			var hi: float = _phi
			for i: int in POWER_BISECT_STEPS:
				_phi = (lo + hi) * 0.5
				r.iterations += _iterate()
				if _supply() >= d * _phi:
					lo = _phi
				else:
					hi = _phi
			_phi = lo
			r.rounds += POWER_BISECT_STEPS
	_load = 1.0 if a <= 0.0 else minf(1.0, d * _phi / a)
	# Letzter Lauf mit endgültigem φ und Last (Asche lastabhängig).
	r.iterations += _iterate()
	r.demand_mw = d
	r.supply_mw = _supply()


# --- Graph -----------------------------------------------------------------------------------


func _build(layout: FactoryLayout) -> void:
	var order: Array[int] = []
	for i: int in layout.entities.size():
		if f.part(layout.entities[i].type) != null:
			order.append(i)
	order.sort_custom(
		func(a: int, b: int) -> bool:
			return layout.entities[a].order_key() < layout.entities[b].order_key()
	)
	for i: int in order:
		var e: FactoryLayout.Entity = layout.entities[i]
		_ent.append(e)
		_layout_idx.append(i)
		_part.append(f.part(e.type))
		_recipe.append(null)
		_fuel.append("")
		_in.append({})
		_out.append({})
	# Ports an derselben Stelle verbinden (Ausgang -> Eingang, Normalen entgegengesetzt).
	var at: Dictionary[Vector3i, Array] = {}
	for n: int in _ent.size():
		for p: FactoryLayout.Port in FactoryLayout.ports_of(_part[n], _ent[n]):
			if not at.has(p.pos):
				at[p.pos] = []
			at[p.pos].append([n, p])
	for n: int in _ent.size():
		for p: FactoryLayout.Port in FactoryLayout.ports_of(_part[n], _ent[n]):
			if p.is_input:
				continue
			for other: Array in at[p.pos]:
				var m: int = other[0]
				var q: FactoryLayout.Port = other[1]
				if m != n and q.is_input and q.normal == -p.normal and not _in[m].has(q.name):
					_add_edge(n, p.name, m, q.name)
	_topo_order()
	_assign_goods()


func _add_edge(n: int, port: String, m: int, mport: String) -> void:
	var e: int = _src.size()
	_src.append(n)
	_dst.append(m)
	_cap.append(ctx.belt)
	_good.append("")
	_o.append(ctx.belt)
	_a.append(ctx.belt)
	_out[n][port] = e
	_in[m][mport] = e


## Kahn mit kleinster Knotennummer zuerst; Zyklen: kleinste übrige Nummer.
func _topo_order() -> void:
	var indeg: PackedInt32Array = []
	indeg.resize(_ent.size())
	indeg.fill(0)
	for e: int in _src.size():
		indeg[_dst[e]] += 1
	var done: PackedByteArray = []
	done.resize(_ent.size())
	done.fill(0)
	var ready: PackedInt32Array = []
	for n: int in _ent.size():
		if indeg[n] == 0:
			ready.append(n)
	var next_free: int = 0
	while _topo.size() < _ent.size():
		var pick: int = -1
		if not ready.is_empty():
			pick = ready[0]
			ready.remove_at(0)
		else:
			while done[next_free] != 0:
				next_free += 1
			pick = next_free
		if done[pick] != 0:
			continue
		done[pick] = 1
		_topo.append(pick)
		for port: String in _out[pick]:
			var m: int = _dst[_out[pick][port]]
			indeg[m] -= 1
			if indeg[m] == 0 and done[m] == 0:
				ready.insert(ready.bsearch(m), m)


## Güter vorwärts verteilen, Rezepte und Brennstoffe festlegen (bis nichts mehr ändert).
func _assign_goods() -> void:
	for _pass: int in _ent.size() + 1:
		var changed: bool = false
		for n: int in _topo:
			var goods: Dictionary[String, String] = _out_goods(n)
			for port: String in _out[n]:
				var e: int = _out[n][port]
				var g: String = goods.get(port, "")
				if _good[e] != g:
					_good[e] = g
					changed = true
		if not changed:
			return


func _in_good(n: int, port: String) -> String:
	return _good[_in[n][port]] if _in[n].has(port) else ""


func _out_goods(n: int) -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	var m: DefsFactory.PartDef = _part[n]
	match m.kind:
		DefsFactory.KIND_SOURCE:
			for p: String in _out[n]:
				out[p] = "log"
		DefsFactory.KIND_BELT, DefsFactory.KIND_SPLITTER, DefsFactory.KIND_OVERFLOW:
			var g: String = _in_good(n, "in")
			for p: String in _out[n]:
				out[p] = g
		DefsFactory.KIND_MERGER:
			out["out_main"] = _merger_good(n)
		DefsFactory.KIND_MACHINE:
			_recipe[n] = _pick_recipe(n)
			if _recipe[n] != null:
				out["out_main"] = _recipe[n].out_good
				out["out_side"] = _recipe[n].side_good
		DefsFactory.KIND_PLANT:
			var g: String = _in_good(n, "in")
			_fuel[n] = g if m.fuels.has(g) else ""
			if m.ash_per_mws > 0.0:
				out["out_side"] = "ash"
	return out


func _merger_good(n: int) -> String:
	for p: String in DefsFactory.INPUT_PORTS:
		var g: String = _in_good(n, p)
		if g != "":
			return g
	return ""


## Rezept: fest gewählt (falls passend), sonst Automatik je Eingangsgut, sonst Standard.
func _pick_recipe(n: int) -> DefsFactory.RecipeDef:
	var m: DefsFactory.PartDef = _part[n]
	var e: FactoryLayout.Entity = _ent[n]
	if e.recipe != "":
		var fixed: DefsFactory.RecipeDef = f.recipe(e.recipe)
		if fixed != null and fixed.machine == m.id and fixed.unlock_level <= ctx.level:
			return fixed
	var g: String = _in_good(n, "in")
	var fallback: DefsFactory.RecipeDef = null
	var dflt: DefsFactory.RecipeDef = f.recipe(m.default_recipe)
	if dflt != null and dflt.unlock_level <= ctx.level and (g == "" or dflt.accepts(g)):
		return dflt
	for r: DefsFactory.RecipeDef in f.recipes_for(m.id):
		if r.unlock_level > ctx.level:
			continue
		if g != "" and r.accepts(g):
			return r
		if fallback == null:
			fallback = r
	return fallback if g == "" else null


# --- Gleichgewicht ---------------------------------------------------------------------------


func _ein(n: int, port: String) -> int:
	var e: int = _in[n][port]
	return e


func _eout(n: int, port: String) -> int:
	var e: int = _out[n][port]
	return e


func _flow(e: int) -> float:
	return minf(_o[e], _a[e])


func _iterate() -> int:
	for e: int in _src.size():
		_o[e] = _cap[e]
		_a[e] = _cap[e]
	_diesel_share = _diesel_alloc()
	for it: int in MAX_ITER:
		var delta: float = 0.0
		for i: int in range(_topo.size() - 1, -1, -1):
			var n: int = _topo[i]
			for port: String in _in[n]:
				var e: int = _in[n][port]
				var v: float = minf(_cap[e], maxf(_accept(n, port), 0.0))
				delta = maxf(delta, absf(v - _a[e]))
				_a[e] = v
		for n: int in _topo:
			for port: String in _out[n]:
				var e: int = _out[n][port]
				var v: float = minf(_cap[e], maxf(_offer(n, port), 0.0))
				delta = maxf(delta, absf(v - _o[e]))
				_o[e] = v
		if delta < EPS:
			return it + 1
	return MAX_ITER


func _sum_in(n: int) -> float:
	var s: float = 0.0
	for port: String in _in[n]:
		s += _flow(_ein(n, port))
	return s


func _accept(n: int, port: String) -> float:
	var m: DefsFactory.PartDef = _part[n]
	match m.kind:
		DefsFactory.KIND_SINK:
			return UNLIMITED
		DefsFactory.KIND_BELT, DefsFactory.KIND_SPLITTER, DefsFactory.KIND_OVERFLOW:
			var s: float = 0.0
			for p: String in _out[n]:
				s += _a[_out[n][p]]
			return s
		DefsFactory.KIND_MERGER:
			return _merger_accept(n, port)
		DefsFactory.KIND_MACHINE:
			return _machine_accept(n, port)
		DefsFactory.KIND_PLANT:
			return _fuel_need(n) if port == "in" and _fuel[n] != "" else 0.0
	return 0.0


func _merger_accept(n: int, port: String) -> float:
	if not _out[n].has("out_main") or _good[_in[n][port]] != _merger_good(n):
		return 0.0
	var c: float = _a[_out[n]["out_main"]]
	var ports: PackedStringArray = []
	var demand: PackedFloat64Array = []
	var total: float = 0.0
	for p: String in DefsFactory.INPUT_PORTS:
		if _in[n].has(p) and _good[_in[n][p]] == _merger_good(n):
			ports.append(p)
			demand.append(_o[_in[n][p]])
			total += _o[_in[n][p]]
	var me: int = ports.find(port)
	if total <= c:
		return c - (total - demand[me])
	return waterfill(c, demand)[me]


func _machine_accept(n: int, port: String) -> float:
	var r: DefsFactory.RecipeDef = _recipe[n]
	if r == null or not _out[n].has("out_main"):
		return 0.0
	var g: String = _in_good(n, port)
	var lim: float = minf(_rate(n), _a[_out[n]["out_main"]] / r.out_qty)
	if port == "in":
		if not r.accepts(g):
			return 0.0
		if r.has_in2():
			lim = minf(lim, _offered_in2(n, r) / r.in2_qty)
		return lim * r.in_qty
	if port == "in_2" and r.has_in2() and r.in2_goods.has(g):
		var o1: float = (
			_o[_in[n]["in"]] if _in[n].has("in") and r.accepts(_in_good(n, "in")) else 0.0
		)
		return minf(lim, o1 / r.in_qty) * r.in2_qty
	return 0.0


func _offered_in2(n: int, r: DefsFactory.RecipeDef) -> float:
	if not _in[n].has("in_2") or not r.in2_goods.has(_in_good(n, "in_2")):
		return 0.0
	return _o[_in[n]["in_2"]]


func _offer(n: int, port: String) -> float:
	var m: DefsFactory.PartDef = _part[n]
	var v: float = 0.0
	match m.kind:
		DefsFactory.KIND_SOURCE:
			v = _cap[_eout(n, port)]
		DefsFactory.KIND_BELT, DefsFactory.KIND_MERGER:
			v = _sum_in(n)
		DefsFactory.KIND_SPLITTER, DefsFactory.KIND_OVERFLOW:
			v = _split_offer(n, port, m.kind == DefsFactory.KIND_OVERFLOW)
		DefsFactory.KIND_MACHINE:
			var r: DefsFactory.RecipeDef = _recipe[n]
			if r != null and port == "out_main":
				v = _supply_limit(n, r) * r.out_qty
			elif r != null and r.side_good != "":
				v = _production(n, r) * r.side_qty
		DefsFactory.KIND_PLANT:
			v = m.ash_per_mws * _plant_mw(n) * _load
	return v


func _split_offer(n: int, port: String, overflow: bool) -> float:
	var total: float = _sum_in(n)
	var ports: PackedStringArray = []
	var caps: PackedFloat64Array = []
	for p: String in DefsFactory.OUTPUT_PORTS:
		if _out[n].has(p) and not (overflow and p == "out_main"):
			ports.append(p)
			caps.append(_a[_out[n][p]])
	if overflow and _out[n].has("out_main"):
		var straight: float = minf(total, _a[_out[n]["out_main"]])
		if port == "out_main":
			return straight
		total -= straight
	var i: int = ports.find(port)
	return waterfill(total, caps)[i] if i >= 0 else 0.0


## Verteilt [param total] gleichmäßig auf Ausgänge mit Obergrenzen [param caps]; was ein
## Ausgang nicht nimmt, geht an die übrigen (Wasserfüllung).
static func waterfill(total: float, caps: PackedFloat64Array) -> PackedFloat64Array:
	var out: PackedFloat64Array = []
	out.resize(caps.size())
	out.fill(0.0)
	var open: Array[int] = []
	for i: int in caps.size():
		open.append(i)
	var left: float = maxf(total, 0.0)
	while not open.is_empty() and left > EPS:
		var share: float = left / open.size()
		var still: Array[int] = []
		var used: float = 0.0
		for i: int in open:
			var room: float = caps[i] - out[i]
			if room <= share:
				out[i] = caps[i]
				used += room
			else:
				still.append(i)
		if still.size() == open.size():
			for i: int in open:
				out[i] += share
			return out
		left -= used
		open = still
	return out


## Rate des Rezepts bei Baureihe, Schichtmodell und Drosselung (Ausgabe-Einheiten/s).
func _rate(n: int) -> float:
	var r: DefsFactory.RecipeDef = _recipe[n]
	if r == null:
		return 0.0
	return r.rate * ctx.series * float(_ent[n].shift) / 100.0 * _phi


## Ausgang ohne Blockade durch den Hauptausgang.
func _supply_limit(n: int, r: DefsFactory.RecipeDef) -> float:
	var lim: float = _rate(n)
	lim = minf(lim, (_flow(_ein(n, "in")) if _in[n].has("in") else 0.0) / r.in_qty)
	if r.has_in2():
		lim = minf(lim, (_flow(_ein(n, "in_2")) if _in[n].has("in_2") else 0.0) / r.in2_qty)
	return lim


## Tatsächliche Erzeugung (auch durch den Hauptausgang begrenzt).
func _production(n: int, r: DefsFactory.RecipeDef) -> float:
	if not _out[n].has("out_main"):
		return 0.0
	return minf(_supply_limit(n, r), _a[_out[n]["out_main"]] / r.out_qty)


# --- Strom -----------------------------------------------------------------------------------


## Brennstoffbedarf eines Kraftwerks bei Volllast (Einheiten/s).
func _fuel_need(n: int) -> float:
	var it: DefsFactory.ItemDef = f.item(_fuel[n])
	if it == null or not it.fuel_mws > 0.0:
		return 0.0
	return _part[n].mw * ctx.series / (it.fuel_mws * _part[n].efficiency)


## Erzeugbare Leistung eines Kraftwerks (MW) nach Brennstoffzulauf.
func _plant_mw(n: int) -> float:
	var m: DefsFactory.PartDef = _part[n]
	if m.diesel:
		return m.mw * ctx.series * _diesel_share[n]
	var need: float = _fuel_need(n)
	if need <= 0.0 or not _in[n].has("in"):
		return 0.0
	return m.mw * ctx.series * minf(1.0, _flow(_ein(n, "in")) / need)


## Anteil je Diesel-Aggregat (0 … 1) aus dem Liefervertrag; nur mit Tanklager.
func _diesel_alloc() -> PackedFloat64Array:
	var out: PackedFloat64Array = []
	out.resize(_ent.size())
	out.fill(0.0)
	var has_tank: bool = false
	for n: int in _ent.size():
		has_tank = has_tank or _part[n].kind == DefsFactory.KIND_TANK
	var pool: float = ctx.diesel if has_tank else 0.0
	for n: int in _ent.size():
		var m: DefsFactory.PartDef = _part[n]
		if not m.diesel or m.fuels.is_empty():
			continue
		var it: DefsFactory.ItemDef = f.item(m.fuels[0])
		var need: float = m.mw * ctx.series / (it.fuel_mws * m.efficiency)
		var got: float = minf(need, pool)
		pool -= got
		_fuel[n] = m.fuels[0]
		out[n] = got / need if need > 0.0 else 0.0
	return out


func _demand() -> float:
	var d: float = 0.0
	for n: int in _ent.size():
		if _part[n].is_machine():
			var s: float = float(_ent[n].shift) / 100.0
			d += _part[n].power_mw * ctx.series * pow(s, ctx.shift_exp)
	return d


func _supply() -> float:
	var a: float = 0.0
	for n: int in _ent.size():
		if _part[n].is_plant():
			a += _plant_mw(n)
	return a


# --- Ergebnis --------------------------------------------------------------------------------


func _collect(r: Result) -> void:
	for n: int in _ent.size():
		var li: int = _layout_idx[n]
		var m: DefsFactory.PartDef = _part[n]
		if m.is_plant():
			var mw: float = _plant_mw(n)
			r.rate[li] = mw
			r.status[li] = STATUS_RUNNING if mw > 0.0 else STATUS_MISSING_INPUT
			if _fuel[n] != "":
				var it: DefsFactory.ItemDef = f.item(_fuel[n])
				var burn: float = mw * _load / (it.fuel_mws * m.efficiency)
				r.fuel_burn[_fuel[n]] = r.fuel_burn.get(_fuel[n], 0.0) + burn
			if m.ash_per_mws > 0.0:
				_add_out(r, n, "out_side", "ash", _offer(n, "out_side"))
			continue
		if not m.is_machine():
			continue
		var rc: DefsFactory.RecipeDef = _recipe[n]
		if rc == null:
			r.status[li] = STATUS_NO_RECIPE
			continue
		r.recipe[li] = rc.id
		var p: float = _production(n, rc)
		r.rate[li] = p * rc.out_qty
		r.produced[rc.out_good] = r.produced.get(rc.out_good, 0.0) + p * rc.out_qty
		if rc.side_good != "":
			_add_out(r, n, "out_side", rc.side_good, p * rc.side_qty)
		var it_out: DefsFactory.ItemDef = f.item(rc.out_good)
		if it_out != null and it_out.stage > 0:
			r.stage_cap[it_out.stage] += p * rc.out_qty * it_out.value_weight
		r.status[li] = _status(n, rc, p)
	r.stage_cap[DefsFactory.STAGES - 1] = r.stage_cap[DefsFactory.STAGES - 2]


func _add_out(r: Result, n: int, port: String, good: String, amount: float) -> void:
	if good == "":
		return
	var used: float = _flow(_eout(n, port)) if _out[n].has(port) else 0.0
	var rest: float = maxf(amount - used, 0.0)
	r.produced[good] = r.produced.get(good, 0.0) + amount
	r.side_good[_layout_idx[n]] = good
	if rest > EPS:
		r.side_spill[_layout_idx[n]] += rest
		if good == "raw_gas":
			r.flare += rest
		else:
			r.spill[good] = r.spill.get(good, 0.0) + rest


func _status(n: int, rc: DefsFactory.RecipeDef, p: float) -> int:
	var full: float = rc.rate * ctx.series * float(_ent[n].shift) / 100.0
	if p >= full * (1.0 - 1e-6) and full > 0.0:
		return STATUS_RUNNING
	if _phi < 1.0 - 1e-9 and p >= _rate(n) * (1.0 - 1e-6):
		return STATUS_THROTTLED
	if _supply_limit(n, rc) > p + EPS:
		return STATUS_OUTPUT_BLOCKED
	if p <= EPS and not _out[n].has("out_main"):
		return STATUS_OUTPUT_BLOCKED
	return STATUS_MISSING_INPUT if p < full else STATUS_RUNNING


## Darstellungs-Felder (siehe [member Result.in_good]): Eingangsgut und -fluss je Bauteil. Ein
## Stau beginnt an einem Band, dem mehr angeboten wird, als es abgibt, wenn die Bandkette
## dahinter ins Leere läuft oder an einer Maschine endet, deren Hauptausgang weniger abnimmt,
## als sie erzeugen könnte. Dann staut die ganze Kette bis zur Maschine, und die Maschine meldet
## „Ausgang voll“.
func _collect_view(r: Result) -> void:
	for n: int in _ent.size():
		var li: int = _layout_idx[n]
		var port: String = "in" if _in[n].has("in") else ""
		if port == "":
			for p: String in DefsFactory.INPUT_PORTS:
				if _in[n].has(p):
					port = p
					break
		if port == "":
			continue
		var e: int = _in[n][port]
		r.in_good[li] = _good[e]
		r.in_flow[li] = _flow(e)
	for n: int in _ent.size():
		if _part[n].kind != DefsFactory.KIND_BELT or not _in[n].has("in"):
			continue
		var e: int = _in[n]["in"]
		if _o[e] > _a[e] + EPS:
			_mark_jam(n, r)


## Folgt der Bandkette ab [param n]; staut sie, werden alle Bänder bis zum Ende markiert und die
## Maschine dahinter meldet „Ausgang voll“.
func _mark_jam(n: int, r: Result) -> void:
	var chain: PackedInt32Array = []
	var cur: int = n
	var blocked: bool = false
	for _step: int in _ent.size():
		if _part[cur].kind != DefsFactory.KIND_BELT:
			blocked = _output_limited(cur)
			if blocked and _part[cur].is_machine():
				r.status[_layout_idx[cur]] = STATUS_OUTPUT_BLOCKED
			break
		chain.append(cur)
		if not _out[cur].has("out_main"):
			blocked = true
			break
		cur = _dst[_out[cur]["out_main"]]
	if blocked:
		for k: int in chain:
			r.jam[_layout_idx[k]] = 1


## true, wenn die Maschine [param n] weniger abgeben kann, als sie erzeugen könnte.
func _output_limited(n: int) -> bool:
	if not _part[n].is_machine() or _recipe[n] == null:
		return false
	if not _out[n].has("out_main"):
		return true
	return _a[_out[n]["out_main"]] / _recipe[n].out_qty + EPS < _rate(n)
