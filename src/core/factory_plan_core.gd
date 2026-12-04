class_name FactoryPlanCore
extends RefCounted
## Kern des Planungsrechners ([FactoryPlan]): Graph, Gleichgewichtsiteration und Knotenlogik.
## Ausgelagert wegen der Dateigröße; Strom-Fixpunkt, Ergebnis und die öffentliche Schnittstelle
## stehen in [FactoryPlan].

const MAX_ITER: int = 64
const MAX_POWER_ROUNDS: int = 24
const POWER_BISECT_STEPS: int = 36
const EPS: float = 1e-9
const UNLIMITED: float = 1.0e12
## Schlüssel "jedes andere Gut" in einer Aufnahme-Tabelle.
const ANY: int = -1
## Lagen des Zustands.
const NO_NET: int = -1

var fd: DefsFactory3.Factory3Def
var ctx: FactoryPlanContext
var _map: FactoryMap
var _net: FactoryNet
var _log: int = -1
## Knoten (Index nach aufsteigender Teil-ID).
var _ids: PackedInt32Array = []
var _part: Array[FactoryMap.Part] = []
var _def: Array[DefsFactory3.PartDef] = []
var _rec: Array[DefsFactory3.RecipeDef] = []
var _in_e: Array[Dictionary] = []
var _out_e: Array[Dictionary] = []
var _topo: PackedInt32Array = []
## Mögliche Güter je Kante (nach Güterindex sortiert).
var _epos: Array[PackedInt32Array] = []
## Kanten.
var _src: PackedInt32Array = []
var _dst: PackedInt32Array = []
var _sport: PackedStringArray = []
var _dport: PackedStringArray = []
var _cap: PackedFloat64Array = []
var _seg: PackedInt64Array = []
var _off: Array[Dictionary] = []
var _acc: Array[Dictionary] = []
var _s: PackedFloat64Array = []
var _lim: PackedByteArray = []
## Strom.
var _node_net: PackedInt32Array = []
var _phi: PackedFloat64Array = []
var _load: PackedFloat64Array = []
var _duty: PackedFloat64Array = []
var _gen: PackedFloat64Array = []
var _diesel_ok: PackedByteArray = []
## Annahmen: Zuteilung je Knoten (Lose/s).
var _intake_take: PackedFloat64Array = []
## Angebote der ersten, optimistischen Vorwärtsrechnung (ohne Rückstau): Grundlage der Anteile
## an Zusammenführungen ([method _share_merger]).
var _pot: Array[Dictionary] = []
## Zyklen je s je Maschine beim letzten Vorwärtslauf (Knotenindex).
var _cycle_now: PackedFloat64Array = []


## Gewichtung nach Bedarf: waterfill für [param total] auf Ausgänge mit Obergrenzen [param caps]
## (gleiche Anteile, Rest an freie Ausgänge).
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
			var room: float = maxf(caps[i] - out[i], 0.0)
			if room <= share:
				out[i] += room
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


func _build() -> void:
	for p: FactoryMap.Part in _map.parts_sorted():
		var d: DefsFactory3.PartDef = fd.part(p.type)
		if d != null and not d.is_belt() and not d.is_structure():
			_add_node(p, d)
	var idx: Dictionary[int, int] = {}
	for n: int in _ids.size():
		idx[_ids[n]] = n
	for n: int in _ids.size():
		for pn: String in DefsFactory3.OUTPUT_PORTS:
			if not _def[n].ports.has(pn):
				continue
			var sg: FactoryNet.Segment = _net.segment_from(_ids[n], pn)
			if sg != null:
				_add_edge(n, pn, sg, idx)
	_topo_order()
	var count: int = _src.size()
	_off.clear()
	_acc.clear()
	for e: int in count:
		_off.append({})
		_acc.append({ANY: UNLIMITED})
	_s.resize(count)
	_s.fill(1.0)
	_lim.resize(count)
	_lim.fill(0)


func _add_node(p: FactoryMap.Part, d: DefsFactory3.PartDef) -> void:
	_ids.append(p.id)
	_part.append(p)
	_def.append(d)
	_rec.append(null)
	_in_e.append({})
	_out_e.append({})


func _add_edge(n: int, port: String, sg: FactoryNet.Segment, idx: Dictionary[int, int]) -> void:
	var cur: FactoryNet.Segment = sg
	var cap: float = _seg_cap(cur)
	for _step: int in 64:
		if cur.to_id < 0 or _net.is_node(cur.to_id):
			break
		var lane: int = 1 if cur.to_port == "in_upper" else 0
		var nxt: FactoryNet.Segment = _net.segment_of_belt(cur.to_id, lane)
		if nxt == null or nxt == cur:
			cur = null
			break
		cap = minf(cap, _seg_cap(nxt))
		cur = nxt
	var e: int = _src.size()
	var dst: int = -1
	var dport: String = ""
	if cur != null and cur.to_id >= 0 and idx.has(cur.to_id):
		dst = idx[cur.to_id]
		dport = cur.to_port
	_src.append(n)
	_dst.append(dst)
	_sport.append(port)
	_dport.append(dport)
	_cap.append(cap)
	_seg.append(sg.id)
	_out_e[n][port] = e
	if dst >= 0:
		_in_e[dst][dport] = e


func _seg_cap(sg: FactoryNet.Segment) -> float:
	if sg.is_link() or sg.mk <= 0:
		return float(fd.tick_hz)
	return fd.belt_per_min(sg.mk) / 60.0


## Kahn mit kleinstem Index zuerst; Zyklen: kleinster übriger Index.
func _topo_order() -> void:
	var n_nodes: int = _ids.size()
	var indeg: PackedInt32Array = []
	indeg.resize(n_nodes)
	indeg.fill(0)
	for e: int in _src.size():
		if _dst[e] >= 0:
			indeg[_dst[e]] += 1
	var done: PackedByteArray = []
	done.resize(n_nodes)
	done.fill(0)
	var ready: PackedInt32Array = []
	for n: int in n_nodes:
		if indeg[n] == 0:
			ready.append(n)
	var next_free: int = 0
	while _topo.size() < n_nodes:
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
		for pn: String in DefsFactory3.OUTPUT_PORTS:
			if not _out_e[pick].has(pn):
				continue
			var m: int = _dst[_out_e[pick][pn]]
			if m < 0:
				continue
			indeg[m] -= 1
			if indeg[m] == 0 and done[m] == 0:
				ready.insert(ready.bsearch(m), m)


## Rezepte: festes Rezept, sonst das erste freigeschaltete, dessen Zutaten ankommen können.
func _assign_recipes() -> void:
	var possible: Array[Dictionary] = []
	for n: int in _ids.size():
		possible.append({})
	for n: int in _topo:
		var d: DefsFactory3.PartDef = _def[n]
		var have: Dictionary = {}
		for pn: String in DefsFactory3.INPUT_PORTS:
			if _in_e[n].has(pn):
				have.merge(possible[_src[_in_e[n][pn]]], true)
		if d.kind == DefsFactory3.KIND_INTAKE:
			possible[n] = {_log: true}
			continue
		if d.is_machine():
			_rec[n] = _pick_recipe(n, have)
			if _rec[n] != null:
				var outs: Dictionary = {}
				for g: String in _rec[n].out_goods:
					outs[fd.item_index(g)] = true
				for g: String in _rec[n].side_goods:
					outs[fd.item_index(g)] = true
				possible[n] = outs
			continue
		if d.is_plant():
			possible[n] = {fd.item_index("ash"): true}
			continue
		possible[n] = have
	_epos.clear()
	for e: int in _src.size():
		_epos.append(_edge_goods(possible, e))


## Güter, die auf Kante [param e] überhaupt vorkommen können (aus der statischen Vorwärtsrechnung).
func _edge_goods(possible: Array[Dictionary], e: int) -> PackedInt32Array:
	var n: int = _src[e]
	var gs: Dictionary = possible[n]
	if _def[n].is_machine() and _rec[n] != null:
		gs = {}
		var names: PackedStringArray = (
			_rec[n].out_goods if _sport[e] == "out_main" else _rec[n].side_goods
		)
		for g: String in names:
			gs[fd.item_index(g)] = true
	var keys: Array[int] = []
	for g: int in gs:
		keys.append(g)
	keys.sort()
	var out: PackedInt32Array = []
	out.append_array(keys)
	return out


## Aufnahme von [param amount] für Gut [param g] auf die Eingangskanten [param edges]: wer nicht
## mehr anbietet als übrig bleibt, wird nie unter sein Angebot gedrückt (sonst bliebe ein Gut
## bei Null hängen), sonst gleiche Anteile.
func _shares(amount: float, edges: PackedInt32Array, g: int) -> PackedFloat64Array:
	var wants: PackedFloat64Array = []
	var total: float = 0.0
	for e: int in edges:
		var w: float = _off[e].get(g, 0.0)
		wants.append(w)
		total += w
	if total <= amount:
		var out: PackedFloat64Array = []
		for w: float in wants:
			out.append(maxf(amount - (total - w), 0.0))
		return out
	return waterfill(amount, wants)


func _pick_recipe(n: int, have: Dictionary) -> DefsFactory3.RecipeDef:
	var p: FactoryMap.Part = _part[n]
	if p.recipe != "":
		var fixed: DefsFactory3.RecipeDef = fd.recipe(p.recipe)
		if fixed != null and fixed.machine == p.type and ctx.is_unlocked(fixed.unlock):
			return fixed
	var first: DefsFactory3.RecipeDef = null
	for r: DefsFactory3.RecipeDef in fd.recipes_for(p.type):
		if not ctx.is_unlocked(r.unlock):
			continue
		if first == null:
			first = r
		var ok: bool = not have.is_empty()
		for g: String in r.in_goods:
			ok = ok and have.has(fd.item_index(g))
		if ok:
			return r
	return first


## φ des Netzes von Knoten [param n] (ohne Netz: Handbetrieb-Anteil, sonst 0; bei ignorierter
## Versorgung 1).
func _phi_of(n: int) -> float:
	if ctx.ignore_power:
		return 1.0
	var k: int = _node_net[n]
	var phi_net: float = _phi[k] if k >= 0 else 0.0
	# Handbetrieb (Paket B): Maschinen mit unpowered_pct laufen mindestens mit diesem Anteil.
	return maxf(phi_net, float(_def[n].unpowered_pct) / 100.0)


# --- Gleichgewicht -----------------------------------------------------------------------------


func _acc_of(e: int, g: int) -> float:
	var d: Dictionary = _acc[e]
	return d.get(g, d.get(ANY, 0.0))


## Was ein Ausgang für Gut [param g] höchstens aufnimmt (Band und Gegenstelle); 0 ohne Kante.
func _room(n: int, port: String, g: int) -> float:
	if not _out_e[n].has(port):
		return 0.0
	var e: int = _out_e[n][port]
	return minf(_cap[e], _acc_of(e, g))


func _total(d: Dictionary) -> float:
	var t: float = 0.0
	for g: int in d:
		var v: float = d[g]
		t += v
	return t


## Summe der Angebote aller Eingangskanten von [param n] je Gut.
func _offered(n: int) -> Dictionary:
	var out: Dictionary = {}
	for pn: String in DefsFactory3.INPUT_PORTS:
		if _in_e[n].has(pn):
			var e: int = _in_e[n][pn]
			for g: int in _off[e]:
				out[g] = out.get(g, 0.0) + (_off[e][g] as float)
	return out


## Was von den Angeboten ankommt (Angebot · Skalierung) je Gut.
func _delivered(n: int) -> Dictionary:
	var out: Dictionary = {}
	for pn: String in DefsFactory3.INPUT_PORTS:
		if _in_e[n].has(pn):
			var e: int = _in_e[n][pn]
			for g: int in _off[e]:
				out[g] = out.get(g, 0.0) + (_off[e][g] as float) * _s[e]
	return out


func _iterate() -> int:
	var count: int = _src.size()
	for e: int in count:
		_off[e] = {}
		_acc[e] = {ANY: UNLIMITED} if _dst[e] >= 0 else {}
		_s[e] = 1.0
		_lim[e] = 0
	_forward_pass()
	_pot = _off.duplicate(true)
	var prev: PackedFloat64Array = _signature()
	for it: int in MAX_ITER:
		for i: int in range(_topo.size() - 1, -1, -1):
			_backward(_topo[i])
		_forward_pass()
		var cur: PackedFloat64Array = _signature()
		var delta: float = 0.0
		for i: int in cur.size():
			delta = maxf(delta, absf(cur[i] - prev[i]))
		prev = cur
		if delta < EPS:
			return it + 1
	return MAX_ITER


func _signature() -> PackedFloat64Array:
	var sig: PackedFloat64Array = []
	for e: int in _src.size():
		sig.append(_total(_off[e]))
		sig.append(_s[e])
	return sig


func _forward_pass() -> void:
	_allocate_intakes()
	for n: int in _topo:
		_forward(n)


## Verteilt den Zulauf (Lose/s) auf die Annahmen nach ihrem freien Platz.
func _allocate_intakes() -> void:
	_intake_take.resize(_ids.size())
	_intake_take.fill(0.0)
	var list: Array[int] = []
	var caps: PackedFloat64Array = []
	for n: int in _ids.size():
		if _def[n].kind != DefsFactory3.KIND_INTAKE:
			continue
		list.append(n)
		var c: float = 0.0
		for pn: String in DefsFactory3.OUTPUT_PORTS:
			c += _room(n, pn, _log)
		caps.append(c)
	var share: PackedFloat64Array = waterfill(_lots_s(), caps)
	for i: int in list.size():
		_intake_take[list[i]] = share[i]


func _lots_s() -> float:
	return ctx.intake_stems_s / float(maxi(fd.lot_stems, 1))


func _set_off(n: int, port: String, comp: Dictionary) -> void:
	if not _out_e[n].has(port):
		return
	var e: int = _out_e[n][port]
	var clean: Dictionary = {}
	for g: int in comp:
		var v: float = comp[g]
		if v > EPS:
			clean[g] = v
	_off[e] = clean
	_rescale(e)


## Skalierung der Kante: Kapazität und Aufnahme (falsches Teil am Kopf blockiert alles).
func _rescale(e: int) -> void:
	var total: float = _total(_off[e])
	_lim[e] = 0
	if total <= EPS:
		_s[e] = 1.0
		return
	var sc: float = 1.0
	if _cap[e] < total:
		sc = _cap[e] / total
		_lim[e] = 1
	for g: int in _off[e]:
		var v: float = _off[e][g]
		var ratio: float = _acc_of(e, g) / v
		if ratio < sc:
			sc = ratio
			_lim[e] = 2
	_s[e] = maxf(sc, 0.0)


func _forward(n: int) -> void:
	var d: DefsFactory3.PartDef = _def[n]
	match d.kind:
		DefsFactory3.KIND_INTAKE:
			_fwd_intake(n)
		DefsFactory3.KIND_MACHINE:
			_fwd_machine(n)
		DefsFactory3.KIND_PLANT:
			_fwd_plant(n)
		DefsFactory3.KIND_SPLITTER, DefsFactory3.KIND_OVERFLOW, DefsFactory3.KIND_SORTER:
			_route_goods(n, _delivered(n))
		DefsFactory3.KIND_MERGER, DefsFactory3.KIND_STORAGE:
			_route_goods(n, _delivered(n))


func _backward(n: int) -> void:
	var d: DefsFactory3.PartDef = _def[n]
	match d.kind:
		DefsFactory3.KIND_MACHINE:
			_bwd_machine(n)
		DefsFactory3.KIND_PLANT:
			_bwd_plant(n)
		DefsFactory3.KIND_STATION:
			_bwd_station(n)
		DefsFactory3.KIND_SPLITTER, DefsFactory3.KIND_OVERFLOW, DefsFactory3.KIND_SORTER:
			_bwd_route(n)
		DefsFactory3.KIND_MERGER:
			_bwd_route(n)
		DefsFactory3.KIND_STORAGE:
			if d.is_sell_point():
				_bwd_sell(n)
			else:
				_bwd_route(n)
		_:
			pass


# --- Annahme -----------------------------------------------------------------------------------


func _fwd_intake(n: int) -> void:
	var ports: PackedStringArray = []
	var caps: PackedFloat64Array = []
	for pn: String in DefsFactory3.OUTPUT_PORTS:
		if _out_e[n].has(pn):
			ports.append(pn)
			caps.append(_room(n, pn, _log))
	var shares: PackedFloat64Array = waterfill(_intake_take[n], caps)
	for i: int in ports.size():
		_set_off(n, ports[i], {_log: shares[i]})


# --- Maschine ----------------------------------------------------------------------------------


func _c_max(n: int) -> float:
	var r: DefsFactory3.RecipeDef = _rec[n]
	if r == null or r.cycle_ticks <= 0:
		return 0.0
	return _phi_of(n) * float(_part[n].shift) / 100.0 * float(fd.tick_hz) / float(r.cycle_ticks)


## Zyklen-Obergrenze durch Rückstau der Ausgänge: [Haupt, Seite].
func _out_limits(n: int) -> PackedFloat64Array:
	var r: DefsFactory3.RecipeDef = _rec[n]
	var main: float = 0.0
	if _out_e[n].has("out_main") and r.out_goods.size() > 0:
		main = _room(n, "out_main", fd.item_index(r.out_goods[0])) / float(r.out_qty[0])
	var side: float = UNLIMITED
	if not r.side_goods.is_empty() and _out_e[n].has("out_side"):
		side = _room(n, "out_side", fd.item_index(r.side_goods[0])) / float(r.side_qty[0])
	return PackedFloat64Array([main, side])


func _fwd_machine(n: int) -> void:
	var r: DefsFactory3.RecipeDef = _rec[n]
	if r == null:
		_duty[n] = 0.0
		return
	var have: Dictionary = _delivered(n)
	var avail: float = UNLIMITED
	for i: int in r.in_goods.size():
		var g: int = fd.item_index(r.in_goods[i])
		avail = minf(avail, (have.get(g, 0.0) as float) / float(r.in_qty[i]))
	var cmax: float = _c_max(n)
	var lim: PackedFloat64Array = _out_limits(n)
	var base: float = minf(cmax, avail)
	var c_main: float = minf(base, lim[1])
	_set_off(n, "out_main", {fd.item_index(r.out_goods[0]): c_main * float(r.out_qty[0])})
	if not r.side_goods.is_empty():
		var c_side: float = minf(base, lim[0])
		_set_off(n, "out_side", {fd.item_index(r.side_goods[0]): c_side * float(r.side_qty[0])})
	var c_all: float = minf(base, minf(lim[0], lim[1]))
	_duty[n] = 0.0
	if cmax > 0.0:
		_duty[n] = clampf(minf(avail, minf(lim[0], lim[1])) / cmax, 0.0, 1.0)
	_cycle_now[n] = c_all


## Eingangskanten von [param n], auf denen Gut [param g] vorkommen kann.
func _in_edges_with(n: int, g: int) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for pn: String in DefsFactory3.INPUT_PORTS:
		if _in_e[n].has(pn):
			var e: int = _in_e[n][pn]
			if _epos[e].has(g):
				out.append(e)
	return out


func _bwd_machine(n: int) -> void:
	var r: DefsFactory3.RecipeDef = _rec[n]
	if r == null:
		for pn: String in DefsFactory3.INPUT_PORTS:
			if _in_e[n].has(pn):
				_acc[_in_e[n][pn]] = {}
		return
	var offered: Dictionary = _offered(n)
	var lim: PackedFloat64Array = _out_limits(n)
	var cmax: float = _c_max(n)
	for pn0: String in DefsFactory3.INPUT_PORTS:
		if _in_e[n].has(pn0):
			_acc[_in_e[n][pn0]] = {}
	for i: int in r.in_goods.size():
		var g: int = fd.item_index(r.in_goods[i])
		var pot: float = minf(cmax, minf(lim[0], lim[1]))
		for j: int in r.in_goods.size():
			if j != i:
				var h: int = fd.item_index(r.in_goods[j])
				pot = minf(pot, (offered.get(h, 0.0) as float) / float(r.in_qty[j]))
		var accept: float = pot * float(r.in_qty[i])
		var edges: PackedInt32Array = _in_edges_with(n, g)
		var split: PackedFloat64Array = _shares(accept, edges, g)
		for k: int in edges.size():
			(_acc[edges[k]] as Dictionary)[g] = split[k]
	for pn: String in DefsFactory3.INPUT_PORTS:
		if _in_e[n].has(pn):
			var e2: int = _in_e[n][pn]
			_rescale(e2)


# --- Kraftwerk ---------------------------------------------------------------------------------


func _fuel_mw(g: int) -> float:
	var it: DefsFactory3.ItemDef = fd.items[g]
	return float(it.fuel_mws)


func _fwd_plant(n: int) -> void:
	var d: DefsFactory3.PartDef = _def[n]
	var k: int = _node_net[n]
	var pmw: float = float(d.power_kw) / 1000.0
	if d.solar:
		# Fake-Solar: liefert (in ganzen kW) nichts.
		_gen[n] = 0.0
		return
	if d.diesel:
		_gen[n] = pmw * _load[k] if _diesel_ok[n] != 0 and k >= 0 else 0.0
		return
	var burnt_items: float = 0.0
	var energy: float = 0.0
	var got: Dictionary = _delivered(n)
	for g: int in got:
		if d.fuels.has(fd.items[g].id):
			burnt_items += got[g] as float
			energy += (got[g] as float) * _fuel_mw(g) * float(d.efficiency_pct) / 100.0
	_gen[n] = energy if k >= 0 else 0.0
	if d.ash_every > 0 and _out_e[n].has("out_side"):
		_set_off(n, "out_side", {fd.item_index("ash"): burnt_items / float(d.ash_every)})


func _bwd_plant(n: int) -> void:
	var d: DefsFactory3.PartDef = _def[n]
	if not _in_e[n].has("in"):
		return
	var e: int = _in_e[n]["in"]
	var k: int = _node_net[n]
	var ld: float = _load[k] if k >= 0 else 0.0
	var e_off: float = 0.0
	var offered: Dictionary = _off[e]
	for g: int in offered:
		if d.fuels.has(fd.items[g].id):
			e_off += (offered[g] as float) * _fuel_mw(g) * float(d.efficiency_pct) / 100.0
	var want: float = ld * float(d.power_kw) / 1000.0
	var acc: Dictionary = {}
	for g: int in _epos[e]:
		var w: float = _fuel_mw(g) * float(d.efficiency_pct) / 100.0
		if not d.fuels.has(fd.items[g].id) or w <= 0.0:
			acc[g] = 0.0
		elif e_off <= want:
			acc[g] = want / w
		else:
			acc[g] = (offered.get(g, 0.0) as float) * want / e_off
	_acc[e] = acc
	_rescale(e)


# --- Verladestation ----------------------------------------------------------------------------


func _route_of(n: int) -> FactoryLogistics.Route:
	return ctx.routes.get(_ids[n])


func _bwd_station(n: int) -> void:
	if not _in_e[n].has("in"):
		return
	var e: int = _in_e[n]["in"]
	var rt: FactoryLogistics.Route = _route_of(n)
	var thr: float = 0.0
	var market: DefsFactory3.MarketDef = null
	if rt != null:
		var harbor_ok: bool = ctx.is_unlocked("harbor")
		if rt.problem(fd, harbor_ok) == FactoryLogistics.ROUTE_OK:
			thr = rt.items_per_s(fd.tick_hz)
			market = fd.market(rt.market)
	var offered: Dictionary = _off[e]
	var total: float = _total(offered)
	var acc: Dictionary = {}
	for g: int in _epos[e]:
		var takes: bool = market != null and (market.takes_log or g != _log)
		if not takes:
			acc[g] = 0.0
		elif total <= thr:
			acc[g] = thr
		else:
			acc[g] = thr * (offered.get(g, 0.0) as float) / total
	_acc[e] = acc
	_rescale(e)


## Verkaufsstelle: nimmt jede Menge der Waren, die der Markt abnimmt, ohne Rückstau.
func _bwd_sell(n: int) -> void:
	if not _in_e[n].has("in"):
		return
	var e: int = _in_e[n]["in"]
	var market: DefsFactory3.MarketDef = fd.market(_def[n].market)
	var acc: Dictionary = {}
	for g: int in _epos[e]:
		var takes: bool = market != null and (market.takes_log or g != _log)
		acc[g] = UNLIMITED if takes else 0.0
	_acc[e] = acc
	_rescale(e)


# --- Weichen, Zusammenführung, Lager ------------------------------------------------------------


## Ausgänge, an die Gut [param g] gehen darf, in Reihenfolge der Ports.
func _eligible(n: int, g: int) -> PackedStringArray:
	var d: DefsFactory3.PartDef = _def[n]
	var open: PackedStringArray = []
	for pn: String in DefsFactory3.OUTPUT_PORTS:
		if _out_e[n].has(pn):
			open.append(pn)
	if d.kind != DefsFactory3.KIND_SORTER or _part[n].filters.size() != FactoryMap.FILTER_COUNT:
		return open
	var order: PackedStringArray = ["out_left", "out_main", "out_side"]
	var exact: PackedStringArray = []
	var rest: PackedStringArray = []
	var over: PackedStringArray = []
	var id: String = fd.items[g].id
	for i: int in order.size():
		if not open.has(order[i]):
			continue
		var f: String = _part[n].filters[i]
		if f == "*":
			rest.append(order[i])
		elif f == "!":
			over.append(order[i])
		elif f != "" and f.split("|").has(id):
			exact.append(order[i])
	var out: PackedStringArray = exact if not exact.is_empty() else rest
	out.append_array(over)
	return out


func _route_goods(n: int, have: Dictionary) -> void:
	var d: DefsFactory3.PartDef = _def[n]
	var used: Dictionary = {}
	var out: Dictionary = {}
	var goods: Array[int] = []
	for g: int in have:
		goods.append(g)
	goods.sort()
	for g: int in goods:
		var amount: float = have[g]
		var ports: PackedStringArray = _eligible(n, g)
		if d.kind == DefsFactory3.KIND_OVERFLOW and ports.has("out_main"):
			var room_m: float = _spare(n, "out_main", g, used)
			var x: float = minf(amount, room_m)
			_add_use(out, used, "out_main", g, x)
			amount -= x
			ports.remove_at(ports.find("out_main"))
		_split(n, ports, g, amount, out, used)
	for pn: String in DefsFactory3.OUTPUT_PORTS:
		if _out_e[n].has(pn):
			var comp: Dictionary = out.get(pn, {})
			_set_off(n, pn, comp)


func _spare(n: int, port: String, g: int, used: Dictionary) -> float:
	return maxf(_room(n, port, g) - (used.get(port, 0.0) as float), 0.0)


func _add_use(out: Dictionary, used: Dictionary, port: String, g: int, x: float) -> void:
	if x <= 0.0:
		return
	if not out.has(port):
		out[port] = {}
	(out[port] as Dictionary)[g] = ((out[port] as Dictionary).get(g, 0.0) as float) + x
	used[port] = (used.get(port, 0.0) as float) + x


func _split(
	n: int, ports: PackedStringArray, g: int, amount: float, out: Dictionary, used: Dictionary
) -> void:
	if ports.is_empty() or amount <= 0.0:
		return
	var caps: PackedFloat64Array = []
	for pn: String in ports:
		caps.append(_spare(n, pn, g, used))
	var shares: PackedFloat64Array = waterfill(amount, caps)
	for i: int in ports.size():
		_add_use(out, used, ports[i], g, shares[i])


func _bwd_route(n: int) -> void:
	var d: DefsFactory3.PartDef = _def[n]
	var edges: PackedInt32Array = []
	for pn: String in DefsFactory3.INPUT_PORTS:
		if _in_e[n].has(pn):
			var ie: int = _in_e[n][pn]
			edges.append(ie)
	var goods: Dictionary = {}
	for e: int in edges:
		for g: int in _epos[e]:
			goods[g] = true
	var merging: bool = d.kind == DefsFactory3.KIND_MERGER or d.kind == DefsFactory3.KIND_STORAGE
	var room: Dictionary = {}
	for g: int in goods:
		room[g] = _route_room(n, g)
	for e: int in edges:
		_acc[e] = {}
	for g: int in goods:
		var with_g: PackedInt32Array = _in_edges_with(n, g)
		var split: PackedFloat64Array = _shares(room[g] as float, with_g, g)
		for k: int in with_g.size():
			if merging:
				(_acc[with_g[k]] as Dictionary)[g] = split[k]
			else:
				(_acc[with_g[k]] as Dictionary)[g] = room[g]
	if d.kind == DefsFactory3.KIND_MERGER and edges.size() > 1 and _out_e[n].has("out_main"):
		_share_merger(n, edges, room)
	for e: int in edges:
		_rescale(e)


## Zusammenführung: Die Eingänge teilen sich das eine Ausgangsband (Kapazität und Aufnahme
## insgesamt, nicht je Gut): gleiche Anteile mit Überlauf an Eingänge, die weniger anbieten
## (wie das Reihum der Item-Simulation); passt alles hinein, bekommt jede Kante den Rest als Luft
## (nie unter ihr Angebot gedrückt). Grundlage sind die optimistischen Angebote vor dem Rückstau
## ([member _pot]), nicht die gedrosselten: sonst schwingt die Rechnung oder rutscht ab.
## Jede Kante wird auf ihren Anteil gedrosselt, ihre Zusammensetzung bleibt.
func _share_merger(n: int, edges: PackedInt32Array, room: Dictionary) -> void:
	var total_room: float = 0.0
	for g: int in room:
		total_room += room[g] as float
	total_room = minf(total_room, _cap[_out_e[n]["out_main"]])
	var offers: PackedFloat64Array = []
	for e: int in edges:
		offers.append(_total(_pot[e]))
	var all_offered: float = 0.0
	for w: float in offers:
		all_offered += w
	var shares: PackedFloat64Array = []
	if all_offered <= total_room + EPS:
		for w: float in offers:
			shares.append(maxf(total_room - (all_offered - w), 0.0))
	else:
		shares = waterfill(total_room, offers)
	for i: int in edges.size():
		if offers[i] <= EPS:
			continue
		var e: int = edges[i]
		var acc: Dictionary = _acc[e]
		for g: int in _pot[e]:
			var want: float = (_pot[e][g] as float) * shares[i] / offers[i]
			acc[g] = minf(acc.get(g, UNLIMITED) as float, want)


## Wie viel von Gut [param g] der Knoten insgesamt an seine Ausgänge abgeben kann.
func _route_room(n: int, g: int) -> float:
	var d: DefsFactory3.PartDef = _def[n]
	var t: float = 0.0
	for pn: String in _eligible(n, g):
		t += _room(n, pn, g)
	if d.kind == DefsFactory3.KIND_MERGER and _out_e[n].has("out_main"):
		return _room(n, "out_main", g)
	return t
