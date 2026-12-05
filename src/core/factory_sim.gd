class_name FactorySim
extends RefCounted
## Item-Simulation des Werks (M5.9 Teil 1, Paket B; Konzept `docs/HOLZWIRTSCHAFT.md` 4, 9.2 bis
## 9.4): 10-Hz-Takt über Bandsegmente ([FactorySegments]), Maschinen, Verteiler (Weiche,
## Überlaufweiche, Sortierweiche, Zusammenführung), Lager, Annahme (Lose mit Etikett),
## Kraftwerke und Strom im Umkreis ([FactoryPower]). Streng deterministisch: nur Ganzzahlen,
## Iteration nur über ID-sortierte Listen, kein Zufall, keine Dictionary-Iteration in der Logik.
##
## Teile-Code = Gut-Index | Etikett << 12 ([method code_of]). Je Takt ([method tick]):
## 1. Netze (φ aus dem Bedarf des vorigen Takts, Kraftwerke verbrennen), 2. Maschinen und
## Kraftwerke in ID-Reihenfolge (Eingänge ziehen, Fortschritt, Ausgänge schieben), 3. übrige
## Knoten in ID-Reihenfolge, Übergänge zwischen Bandstufen, 4. Segmente bewegen, 5. Ereignisse.
## Ein Ausgang liegt entweder an einem Segment oder (Link, Länge 0) direkt an einem Knoten.
## Befehle des Hosts ([method intake_offer], [method insert_log], [method store_add], ...) wirken
## zwischen zwei Takten. Zustand: [method to_dict] / [method from_dict] ([FactorySimIO]).

const K_MACHINE: int = 0
const K_SPLIT: int = 1
const K_OVER: int = 2
const K_SORT: int = 3
const K_MERGE: int = 4
const K_INTAKE: int = 5
const K_STORE: int = 6
const K_PLANT: int = 7
## Maschinen-Status (Statusleuchte).
const ST_IDLE: int = 0
const ST_RUN: int = 1
const ST_MISSING: int = 2
const ST_OUT_FULL: int = 3
const ST_WRONG: int = 4
const ST_THROTTLED: int = 5
const ST_NO_POWER: int = 6
const STATUS_NAMES: PackedStringArray = [
	"idle", "running", "missing", "out_full", "wrong_item", "throttled", "no_power"
]
## Ausgangs-Reihenfolge von Weichen: links, geradeaus, rechts (Indizes von OUTPUT_PORTS).
const SPLIT_ORDER: PackedInt32Array = [1, 0, 2]
## Eingänge der Zusammenführung (in, in_left, in_side).
const MERGE_IN: PackedInt32Array = [0, 2, 3]
## Takte im selben Problemzustand bis zum Ereignis.
const JAM_TICKS: int = 10
## Takte je Statistik-Eimer und Zahl der Eimer.
const BUCKET_TICKS: int = 10
const HIST: int = 60
## Teilstellen der Station als Lager: Stapel.
const STATION_STACKS: int = 8
const EVENT_TYPES: PackedStringArray = ["sale", "jam", "no_power", "spill", "flare"]

var fd: DefsFactory3.Factory3Def
var net: FactoryNet
var map: FactoryMap
var rt: FactoryNodes.RecipeTable
var segs: FactorySegments
var power: FactoryPower
var tick_no: int = 0

# Knoten (Slot s), Ein-/Ausgänge nach Port-Index (INPUT_PORTS bzw. OUTPUT_PORTS).
var n_id: PackedInt32Array = []
var n_kind: PackedInt32Array = []
var n_in: PackedInt32Array = []
var n_out: PackedInt32Array = []
var n_lnk: PackedInt32Array = []
var n_ptr: PackedInt32Array = []
var n_buf: PackedInt32Array = []
var n_ibuf: PackedInt32Array = []
var n_obj: Array[RefCounted] = []
var n_spill: PackedInt32Array = []
var n_aux: PackedInt32Array = []
# Maschinen.
var m_rec: PackedInt32Array = []
var m_run: PackedInt32Array = []
var m_prog: PackedInt32Array = []
var m_tag: PackedInt32Array = []
var m_in0: PackedInt32Array = []
var m_in1: PackedInt32Array = []
var m_outm: PackedInt32Array = []
var m_outs: PackedInt32Array = []
var m_stat: PackedInt32Array = []
var m_cnt: PackedInt32Array = []
var m_net: PackedInt32Array = []
var m_pow: PackedInt32Array = []
var m_shift: PackedInt32Array = []
## Fabrik-Umbau Paket B: Handbetrieb ohne Netz in 1/1024 (aus `unpowered_pct` der Bauteil-Daten).
var m_hand: PackedInt32Array = []
var m_tagq: Array[PackedByteArray] = []
# Statistik: je Gut produziert, verkauft, verbrannt (3 × Güterzahl).
var st_cur: PackedInt32Array = []
var st_tot: PackedInt64Array = []
var st_hist: Array[PackedInt32Array] = []
var st_pos: int = 0
var st_filled: int = 0

var slot_of: Dictionary[int, int] = {}
var free_nodes: PackedInt32Array = []
var node_ids: PackedInt32Array = []
var mach_order: PackedInt32Array = []
var node_order: PackedInt32Array = []
var parts_cache: Dictionary[int, FactoryMap.Part] = {}
var known: Dictionary[int, FactoryNet.Segment] = {}
var junc_a: PackedInt32Array = []
var junc_b: PackedInt32Array = []
var phi: PackedInt32Array = []
var gcount: int = 0
## Aliase auf [member FactorySegments.node_work] und node_want.
var r_cyc: PackedInt32Array = []
var r_g0: PackedInt32Array = []
var r_q0: PackedInt32Array = []
var r_g1: PackedInt32Array = []
var r_q1: PackedInt32Array = []
var r_main: PackedInt32Array = []
var r_og: PackedInt32Array = []
var r_oq: PackedInt32Array = []
var r_sg: PackedInt32Array = []
var r_sq: PackedInt32Array = []
var r_sink: PackedInt32Array = []
var r_cap0: PackedInt32Array = []
var r_cap1: PackedInt32Array = []
var r_capm: PackedInt32Array = []
var r_caps: PackedInt32Array = []
var work: PackedByteArray = []
var want_out: PackedByteArray = []
## Testmodus: alle Knoten in jedem Takt bearbeiten (Gegenprobe zur Schlaf-Heuristik).
var always_step: bool = false
## Laufzeit (Gegenwind, [Incidents]): je Knoten-Slot 1 = Teil steht still (umgestürzter Baum,
## Protest, Stromausfall); steht nicht im Spielstand, [method apply_halts] setzt es neu.
var halt: PackedByteArray = []
var halt_any: bool = false

var _events: Array[Dictionary] = []
## Ereignisse außerhalb des Takts (Einlegen an der Verkaufsstelle): erscheinen im nächsten Takt.
var _late_events: Array[Dictionary] = []
var _fuel_kj: PackedInt32Array = []
var _ash: int = -1
var _log: int = -1


## Sortierweiche: Filterart je Ausgang (0 nichts, 1 Liste, 2 Rest, 3 Überlauf) und Güterlisten.
class SorterCfg:
	extends RefCounted
	var types: PackedInt32Array = [2, 2, 2]
	var goods: Array[PackedInt32Array] = [
		PackedInt32Array(), PackedInt32Array(), PackedInt32Array()
	]

	func has_good(idx: int, g: int) -> bool:
		return goods[idx].has(g)


func _init(p_fd: DefsFactory3.Factory3Def, p_net: FactoryNet, p_map: FactoryMap) -> void:
	fd = p_fd
	map = p_map
	rt = FactoryNodes.RecipeTable.new(fd)
	r_cyc = rt.cyc
	r_g0 = rt.g0
	r_q0 = rt.q0
	r_g1 = rt.g1
	r_q1 = rt.q1
	r_main = rt.main
	r_og = rt.og
	r_oq = rt.oq
	r_sg = rt.sg
	r_sq = rt.sq
	r_sink = rt.sink
	r_cap0 = rt.cap0
	r_cap1 = rt.cap1
	r_capm = rt.capm
	r_caps = rt.caps
	segs = FactorySegments.new(fd.min_gap_u)
	work = segs.node_work
	want_out = segs.node_want
	power = FactoryPower.new(fd)
	gcount = fd.items.size()
	_ash = fd.item_index("ash")
	_log = fd.item_index("log")
	for it: DefsFactory3.ItemDef in fd.items:
		_fuel_kj.append(it.fuel_kj())
	st_cur.resize(3 * gcount)
	st_tot.resize(3 * gcount)
	for i: int in HIST:
		var h: PackedInt32Array = PackedInt32Array()
		h.resize(3 * gcount)
		st_hist.append(h)
	FactorySimBuild.sync(self, p_net, true)


# --- Codes -----------------------------------------------------------------------------------


## Teile-Code aus Gut-ID und Etikett (−1 bei unbekanntem Gut).
func code_of(good: String, tag: int) -> int:
	var g: int = fd.item_index(good)
	return -1 if g < 0 else g | (clampi(tag, 0, 255) << 12)


## Gut-ID eines Codes.
func good_of(code: int) -> String:
	var g: int = code & FactoryNodes.GOOD_MASK
	return fd.items[g].id if g < gcount else ""


## Etikett eines Codes.
static func tag_of(code: int) -> int:
	return code >> 12


# --- Befehle ---------------------------------------------------------------------------------


## Freier Platz der Annahme [param id] in Tausendstel-Weltstämmen (0 bei unbekannter Annahme).
func intake_free(id: int) -> int:
	var it: FactoryNodes.Intake = _intake(id)
	return it.free_milli() if it != null else 0


## Freie Los-Plätze der Annahme [param id] (Schacht: so viele Lose passen noch hinein).
func intake_lots_free(id: int) -> int:
	var it: FactoryNodes.Intake = _intake(id)
	return maxi(it.buffer - it.lots.size(), 0) if it != null else 0


## Legt ein fertiges Los mit dem Etikett [param tag] in die Annahme [param id] (Schacht, Quelle
## der Röhre); false, wenn kein Platz ist.
func intake_push_lot(id: int, tag: int) -> bool:
	var it: FactoryNodes.Intake = _intake(id)
	if it == null or it.lots.size() >= it.buffer:
		return false
	it.lots.append(tag)
	work[slot_of[id]] = 1
	return true


## Ganze Stämme im angefangenen Los der Annahme [param id] (ohne fertige Lose; sonst 0).
func intake_acc(id: int) -> int:
	var it: FactoryNodes.Intake = _intake(id)
	return FactoryNodes.idiv(it.acc_stems, 1000) if it != null else 0


## true, wenn Teil [param id] durch eine Störung (Baum, Protest, Gewitter) stillsteht.
func is_halted(id: int) -> bool:
	var s: int = slot_of.get(id, -1)
	return halt_any and s >= 0 and s < halt.size() and halt[s] == 1


## true, wenn das Lager [param id] noch ein Teil aufnehmen kann (Stapel frei oder nicht voll).
func store_has_room(id: int) -> bool:
	var st: FactoryNodes.Store = _store(id)
	if st == null:
		return false
	if st.good.size() < st.stacks:
		return true
	for i: int in st.good.size():
		if st.cnt[i] < st.stack_size:
			return true
	return false


## Liefert [param stems_milli] Tausendstel-Weltstämme mit dem Gesamtwert [param value_h]
## (Hundertstel Statistik-Bäume) an die Annahme; gibt die angenommene Menge zurück.
func intake_offer(id: int, stems_milli: int, value_h: int) -> int:
	var it: FactoryNodes.Intake = _intake(id)
	if it == null:
		return 0
	work[slot_of[id]] = 1
	return it.offer(stems_milli, value_h)


## Ganze Stämme in der Annahme [param id] einschließlich des angefangenen Loses (0 bei anderen
## Teilen): von Hand eingelegte Stämme zählen erst ab 12 als fertiges Los, hier aber sofort.
func intake_stems(id: int) -> int:
	var it: FactoryNodes.Intake = _intake(id)
	if it == null:
		return 0
	return it.lots.size() * fd.lot_stems + FactoryNodes.idiv(it.acc_stems, 1000)


## Legt ein einzelnes Teil von Hand auf ein Band oder in einen Knoten (E am Band/an der Maschine).
func insert_log(id: int, code: int) -> bool:
	if code < 0 or (code & FactoryNodes.GOOD_MASK) >= gcount:
		return false
	var s: int = slot_of.get(id, -1)
	if s >= 0:
		return _accept(s, 0, code)
	var seg: FactoryNet.Segment = net.segment_of_belt(id, 0)
	if seg == null:
		return false
	var sl: int = segs.slot_of.get(seg.id, -1)
	if sl < 0:
		return false
	var pos: int = 0
	var bl: PackedInt32Array = segs.belts[sl]
	var ln: PackedInt32Array = segs.belt_len[sl]
	for i: int in bl.size():
		if bl[i] == id:
			return segs.insert_at(sl, pos + (ln[i] >> 1), code)
		pos += ln[i]
	return false


## Legt [param qty] Teile mit Etikett [param tag] ins Lager/die Station; gibt die Zahl zurück.
func store_add(id: int, good: String, qty: int, tag: int) -> int:
	var st: FactoryNodes.Store = _store(id)
	var g: int = fd.item_index(good)
	var n: int = 0
	if st != null and g >= 0:
		work[slot_of[id]] = 1
		if st.market != "":
			# Verkaufsstelle: Einlegen verkauft sofort (Ereignis erscheint im nächsten Takt).
			var code: int = (clampi(tag, 0, 255) << 12) | g
			for _i: int in qty:
				_sell(slot_of[id], st, code, true)
			return qty
		while n < qty and st.add(g, clampi(tag, 0, 255)):
			n += 1
	return n


## Entnimmt bis zu [param qty] Teile des Guts [param good] aus Lager/Station: `{good, qty, value_h,
## tag}` (Wert in Hundertstel-Bäumen, mittleres Etikett).
func take_from_store(id: int, good: String, qty: int) -> Dictionary:
	var out: Dictionary = {"good": good, "qty": 0, "value_h": 0, "tag": 0}
	var st: FactoryNodes.Store = _store(id)
	var g: int = fd.item_index(good)
	if st == null or g < 0:
		return out
	var n: int = 0
	var v: int = 0
	while n < qty and st.peek_good(g) >= 0:
		v += st.pop_picked(false)
		n += 1
	out["qty"] = n
	out["value_h"] = v
	if n > 0:
		out["tag"] = FactoryNodes.tag_from_h(FactoryNodes.idiv(v, n))
	return out


## Teile im Lager/in der Station [param id] (0 bei anderen Teilen).
func store_count(id: int) -> int:
	var st: FactoryNodes.Store = _store(id)
	return st.count if st != null else 0


## Entnimmt bis zu [param n] Teile reihum über die Stapel (Lkw beladen) und hängt Gut-Index und
## Etikett an die Listen; gibt die Zahl zurück.
func take_codes(id: int, n: int, goods: PackedInt32Array, tags: PackedByteArray) -> int:
	var st: FactoryNodes.Store = _store(id)
	var k: int = 0
	while st != null and k < n and st.count > 0:
		var code: int = st.peek()
		st.pop_picked(true)
		goods.append(code & FactoryNodes.GOOD_MASK)
		tags.append(code >> 12)
		k += 1
	if k > 0:
		work[slot_of[id]] = 1
	return k


## Verkaufsstation: ankommende Teile werden als Ereignis `sale` verkauft statt gelagert ("" = aus).
func set_market(id: int, market: String) -> bool:
	var st: FactoryNodes.Store = _store(id)
	if st == null or n_kind[slot_of[id]] != K_STORE:
		return false
	st.market = market
	work[slot_of[id]] = 1
	return true


func set_diesel_level(level: int) -> void:
	power.set_diesel_level(level)


## Status der Maschine [param id] als Text aus [constant STATUS_NAMES] ("" bei anderen Teilen).
func status_of(id: int) -> String:
	var s: int = slot_of.get(id, -1)
	if s < 0 or n_kind[s] != K_MACHINE:
		return ""
	return STATUS_NAMES[m_stat[s]]


## Inhalt von Teil [param id] (Puffer, Lager) als {Gut: Anzahl}, z. B. für den Abriss.
func part_contents(id: int) -> Dictionary:
	var out: Dictionary = {}
	var s: int = slot_of.get(id, -1)
	if s < 0:
		return out
	var kind: int = n_kind[s]
	if kind == K_MACHINE and m_rec[s] >= 0:
		var r: int = m_rec[s]
		_add_count(out, r_g0[r], m_in0[s])
		_add_count(out, r_g1[r], m_in1[s])
		_add_count(out, r_og[r], m_outm[s])
		_add_count(out, r_sg[r], m_outs[s])
	elif kind == K_STORE:
		var st: FactoryNodes.Store = _store(id)
		for i: int in st.good.size():
			_add_count(out, st.good[i], st.cnt[i])
	elif kind == K_INTAKE:
		_add_count(out, _log, (n_obj[s] as FactoryNodes.Intake).lots.size())
	elif n_buf[s] >= 0:
		_add_count(out, n_buf[s] & FactoryNodes.GOOD_MASK, 1)
	return out


func _add_count(d: Dictionary, g: int, n: int) -> void:
	if g >= 0 and n > 0:
		var key: String = fd.items[g].id
		d[key] = d.get(key, 0) + n


func _intake(id: int) -> FactoryNodes.Intake:
	var s: int = slot_of.get(id, -1)
	return n_obj[s] as FactoryNodes.Intake if s >= 0 and n_kind[s] == K_INTAKE else null


func _store(id: int) -> FactoryNodes.Store:
	var s: int = slot_of.get(id, -1)
	return n_obj[s] as FactoryNodes.Store if s >= 0 and n_kind[s] == K_STORE else null


# --- Takt ------------------------------------------------------------------------------------


## Ein Takt (10 Hz); gibt die Ereignisse zurück: Dictionaries mit den festen Feldern `type`
## (sale, jam, no_power, spill, flare), `tick`, `part` (Teil-ID), `good` (Gut-ID oder ""), `tag`,
## `qty`, `market`.
func tick() -> Array[Dictionary]:
	tick_no += 1
	_events = _late_events
	_late_events = []
	power.step()
	for s: int in mach_order:
		if halt_any and s < halt.size() and halt[s] == 1:
			if n_kind[s] == K_MACHINE:
				m_stat[s] = ST_NO_POWER
			work[s] = 1
			continue
		if n_kind[s] == K_MACHINE:
			if work[s] == 1 or always_step:
				_step_machine(s)
		elif work[s] == 1 or always_step:
			_step_plant(s)
	for s: int in node_order:
		if work[s] == 0 and not always_step:
			continue
		if halt_any and s < halt.size() and halt[s] == 1:
			continue
		var kind: int = n_kind[s]
		if kind == K_STORE:
			_step_store(s)
		elif kind == K_SPLIT or kind == K_OVER:
			_step_split(s, kind == K_OVER)
		elif kind == K_MERGE:
			_step_merge(s)
		elif kind == K_INTAKE:
			_step_intake(s)
		else:
			_step_sort(s)
	var gaps_all: Array[PackedInt32Array] = segs.gaps
	var speed_all: PackedInt32Array = segs.speed
	for j: int in junc_a.size():
		var a: int = junc_a[j]
		var gp: PackedInt32Array = gaps_all[a]
		if not gp.is_empty() and gp[0] <= speed_all[a] and segs.tail[junc_b[j]] >= segs.min_gap:
			segs.insert(junc_b[j], segs.take(a))
	segs.step()
	if tick_no % BUCKET_TICKS == 0:
		_flush()
	return _events


func _ev(
	type: String, s: int, good: int, tag: int, qty: int, market: String = "", later: bool = false
) -> void:
	(
		(_late_events if later else _events)
		. append(
			{
				"type": type,
				"tick": tick_no,
				"part": n_id[s],
				"good": fd.items[good].id if good >= 0 else "",
				"tag": tag,
				"qty": qty,
				"market": market,
			}
		)
	)


func _flush() -> void:
	var h: PackedInt32Array = st_hist[st_pos]
	h = st_cur.duplicate()
	st_hist[st_pos] = h
	for i: int in st_cur.size():
		st_tot[i] += st_cur[i]
	st_cur.fill(0)
	st_pos = (st_pos + 1) % HIST
	st_filled = mini(st_filled + 1, HIST)
	for s: int in mach_order:
		var n: int = n_spill[s]
		if n > 0:
			n_spill[s] = 0
			if n_kind[s] == K_PLANT:
				_ev("spill", s, _ash, 0, n)
			else:
				var r: int = m_rec[s]
				if r >= 0:
					_ev("flare" if r_sink[r] == 1 else "spill", s, r_sg[r], m_tag[s], n)


func _connected(s: int, o: int) -> bool:
	return n_out[s * 4 + o] >= 0 or n_lnk[s * 4 + o] >= 0


## Schiebt [param code] an Ausgang [param o] von Knoten [param s] (Segment oder Link).
func _push(s: int, o: int, code: int) -> bool:
	var sg: int = n_out[s * 4 + o]
	if sg >= 0:
		want_out[s] = 1
		return segs.insert(sg, code)
	var l: int = n_lnk[s * 4 + o]
	if l >= 0:
		return _accept(l >> 3, l & 7, code)
	return false


## Nimmt Knoten [param t] das Teil am Eingang [param port] an?
func _accept(t: int, port: int, code: int) -> bool:
	var kind: int = n_kind[t]
	var g: int = code & FactoryNodes.GOOD_MASK
	var ok: bool = false
	if kind == K_MACHINE:
		ok = _accept_machine(t, g, code)
	elif kind == K_STORE:
		var st: FactoryNodes.Store = n_obj[t] as FactoryNodes.Store
		if st.market != "":
			_sell(t, st, code)
			ok = true
		else:
			ok = st.add(g, code >> 12)
	elif kind == K_MERGE:
		if n_ibuf[t * 5 + port] < 0:
			n_ibuf[t * 5 + port] = code
			ok = true
	elif kind == K_PLANT:
		var pi: int = n_aux[t]
		if power.can_fuel(pi, g):
			_burn(pi, g)
			ok = true
	elif kind != K_INTAKE and n_buf[t] < 0:
		n_buf[t] = code
		ok = true
	if ok:
		work[t] = 1
	return ok


func _accept_machine(t: int, g: int, code: int) -> bool:
	var r: int = m_rec[t]
	if r < 0:
		return false
	if g == r_g0[r] and m_in0[t] < r_cap0[r]:
		m_in0[t] += 1
		if r_main[r] == 0:
			m_tagq[t].append(code >> 12)
		return true
	if g == r_g1[r] and m_in1[t] < r_cap1[r]:
		m_in1[t] += 1
		if r_main[r] == 1:
			m_tagq[t].append(code >> 12)
		return true
	return false


func _burn(pi: int, g: int) -> void:
	power.add_fuel(pi, _fuel_kj[g])
	st_cur[2 * gcount + g] += 1


func _sell(s: int, st: FactoryNodes.Store, code: int, later: bool = false) -> void:
	var g: int = code & FactoryNodes.GOOD_MASK
	st_cur[gcount + g] += 1
	_ev("sale", s, g, code >> 12, 1, st.market, later)


# --- Maschinen -------------------------------------------------------------------------------


func _step_machine(s: int) -> void:
	var r: int = m_rec[s]
	if r < 0:
		return
	var in0: int = m_in0[s]
	var in1: int = m_in1[s]
	var cap0: int = r_cap0[r]
	var cap1: int = r_cap1[r]
	var wrong: bool = false
	if in0 < cap0 or in1 < cap1:
		var base: int = s * 5
		for k: int in 2:
			var sg: int = n_in[base + k]
			if sg < 0:
				continue
			var gp: PackedInt32Array = segs.gaps[sg]
			if gp.is_empty() or gp[0] > segs.speed[sg]:
				continue
			var code: int = segs.items[sg][0]
			var g: int = code & FactoryNodes.GOOD_MASK
			if g == r_g0[r] and in0 < cap0:
				segs.take(sg)
				in0 += 1
				if r_main[r] == 0:
					m_tagq[s].append(code >> 12)
			elif g == r_g1[r] and in1 < cap1:
				segs.take(sg)
				in1 += 1
				if r_main[r] == 1:
					m_tagq[s].append(code >> 12)
			else:
				wrong = true
	var run: int = m_run[s]
	var prog: int = m_prog[s]
	var st: int = ST_RUN
	if run == 0:
		m_in0[s] = in0
		m_in1[s] = in1
		st = _try_start(s, r)
		run = m_run[s]
		in0 = m_in0[s]
		in1 = m_in1[s]
		prog = 0
		if run == 0 and wrong:
			st = ST_WRONG
	if run == 1:
		var nt: int = m_net[s]
		var ph: int = 0
		if nt >= 0:
			ph = phi[nt]
			power.dem[nt] += m_pow[s]
		ph = maxi(ph, m_hand[s])
		if ph == 0:
			st = ST_NO_POWER
		else:
			st = ST_RUN if ph >= 1024 else ST_THROTTLED
			prog += ph * m_shift[s]
			var target: int = r_cyc[r] * 102400
			if prog >= target:
				m_in0[s] = in0
				m_in1[s] = in1
				m_prog[s] = prog - target
				m_run[s] = 0
				_finish(s, r)
				var again: int = _try_start(s, r)
				run = m_run[s]
				if run == 0:
					st = again
				in0 = m_in0[s]
				in1 = m_in1[s]
				prog = m_prog[s]
	m_in0[s] = in0
	m_in1[s] = in1
	m_run[s] = run
	m_prog[s] = prog
	if m_outm[s] > 0 or m_outs[s] > 0:
		_push_outputs(s, r)
	m_stat[s] = st
	var keep: bool = run == 1 or st == ST_WRONG
	if run == 0 and st != ST_OUT_FULL and in0 >= r_q0[r] and in1 >= r_q1[r]:
		keep = true
	if st == ST_OUT_FULL and m_cnt[s] < JAM_TICKS:
		keep = true
	elif (m_outm[s] > 0 and n_lnk[s * 4] >= 0) or (m_outs[s] > 0 and n_lnk[s * 4 + 2] >= 0):
		keep = true
	work[s] = 1 if keep else 0
	if st >= ST_OUT_FULL and st != ST_THROTTLED:
		var c: int = m_cnt[s] + 1
		m_cnt[s] = c
		if c == JAM_TICKS:
			var gj: int = -1
			if st == ST_WRONG:
				gj = _head_good(s)
			_ev("no_power" if st == ST_NO_POWER else "jam", s, gj, 0, 0)
	else:
		m_cnt[s] = 0


## Startet einen Zyklus, wenn alle Zutaten da sind und die verbundenen Ausgänge Platz haben;
## sonst bleibt der Fortschritt bei 0. Gibt den Status zurück (läuft / fehlt / Ausgang voll).
func _try_start(s: int, r: int) -> int:
	var in0: int = m_in0[s]
	var in1: int = m_in1[s]
	if in0 < r_q0[r] or in1 < r_q1[r]:
		m_prog[s] = 0
		return ST_MISSING
	var side: bool = r_sg[r] >= 0 and _connected(s, 2)
	if m_outm[s] + r_oq[r] > r_capm[r] or (side and m_outs[s] + r_sq[r] > r_caps[r]):
		m_prog[s] = 0
		return ST_OUT_FULL
	m_run[s] = 1
	m_in0[s] = in0 - r_q0[r]
	m_in1[s] = in1 - r_q1[r]
	var qm: int = r_q0[r] if r_main[r] == 0 else r_q1[r]
	var tq: PackedByteArray = m_tagq[s]
	m_tag[s] = tq[0] if not tq.is_empty() else 0
	m_tagq[s] = tq.slice(qm)
	return ST_RUN


func _head_good(s: int) -> int:
	for k: int in 2:
		var sg: int = n_in[s * 5 + k]
		if sg >= 0:
			var code: int = segs.ready_code(sg)
			if code >= 0:
				return code & FactoryNodes.GOOD_MASK
	return -1


func _finish(s: int, r: int) -> void:
	m_outm[s] += r_oq[r]
	st_cur[r_og[r]] += r_oq[r]
	var sg: int = r_sg[r]
	if sg >= 0:
		st_cur[sg] += r_sq[r]
		if _connected(s, 2):
			m_outs[s] += r_sq[r]
		else:
			n_spill[s] += r_sq[r]


func _push_outputs(s: int, r: int) -> void:
	var tag: int = m_tag[s] << 12
	if m_outm[s] > 0 and _push(s, 0, r_og[r] | tag):
		m_outm[s] -= 1
	if m_outs[s] > 0 and _push(s, 2, r_sg[r] | tag):
		m_outs[s] -= 1


func _step_plant(s: int) -> void:
	var pi: int = n_aux[s]
	var sg: int = n_in[s * 5]
	if sg >= 0:
		var code: int = segs.ready_code(sg)
		if code >= 0 and power.can_fuel(pi, code & FactoryNodes.GOOD_MASK):
			segs.take(sg)
			_burn(pi, code & FactoryNodes.GOOD_MASK)
	var ao: int = power.pl_ash_out[pi]
	if ao > 0:
		if _connected(s, 2):
			if _push(s, 2, _ash):
				power.pl_ash_out[pi] = ao - 1
		else:
			n_spill[s] += ao
			power.pl_ash_out[pi] = 0
	work[s] = 1 if power.pl_ash_out[pi] > 0 or _heads_ready(s, 1) else 0


# --- Übrige Knoten ---------------------------------------------------------------------------


## true, wenn an einem der ersten [param n] Eingänge ein Kopfteil bereitliegt.
func _heads_ready(s: int, n: int) -> bool:
	for k: int in n:
		var sg: int = n_in[s * 5 + k]
		if sg >= 0:
			var gp: PackedInt32Array = segs.gaps[sg]
			if not gp.is_empty() and gp[0] <= segs.speed[sg]:
				return true
	return false


func _head_ready(s: int, port: int) -> int:
	var sg: int = n_in[s * 5 + port]
	return segs.ready_code(sg) if sg >= 0 else -1


func _step_split(s: int, overflow: bool) -> void:
	var buf: int = n_buf[s]
	if buf >= 0:
		var p: int = n_ptr[s]
		if overflow and _push(s, 0, buf):
			buf = -1
		elif overflow:
			# nur links/rechts reihum (Index 0 und 2 in SPLIT_ORDER)
			for k: int in 2:
				var idx: int = 0 if (p + k) % 2 == 0 else 2
				if _push(s, SPLIT_ORDER[idx], buf):
					n_ptr[s] = (p + k + 1) % 2
					buf = -1
					break
		else:
			for k: int in 3:
				var idx: int = (p + k) % 3
				if _push(s, SPLIT_ORDER[idx], buf):
					n_ptr[s] = (idx + 1) % 3
					buf = -1
					break
		n_buf[s] = buf
	if buf < 0:
		var code: int = _head_ready(s, 0)
		if code >= 0:
			segs.take(n_in[s * 5])
			n_buf[s] = code
	work[s] = 1 if n_buf[s] >= 0 or _heads_ready(s, 1) else 0


func _step_sort(s: int) -> void:
	var buf: int = n_buf[s]
	if buf >= 0:
		var cfg: SorterCfg = n_obj[s] as SorterCfg
		var g: int = buf & FactoryNodes.GOOD_MASK
		var want: int = 2
		for idx: int in 3:
			if cfg.types[idx] == 1 and cfg.has_good(idx, g):
				want = 1
		var done: bool = false
		var p: int = n_ptr[s]
		for k: int in 3:
			var idx: int = (p + k) % 3
			if cfg.types[idx] == want and (want == 2 or cfg.has_good(idx, g)):
				if _push(s, SPLIT_ORDER[idx], buf):
					n_ptr[s] = (idx + 1) % 3
					done = true
					break
		if not done:
			for idx: int in 3:
				if cfg.types[idx] == 3 and _push(s, SPLIT_ORDER[idx], buf):
					done = true
					break
		if done:
			buf = -1
			n_buf[s] = -1
	if buf < 0:
		var code: int = _head_ready(s, 0)
		if code >= 0:
			segs.take(n_in[s * 5])
			n_buf[s] = code
	work[s] = 1 if n_buf[s] >= 0 or _heads_ready(s, 1) else 0


func _step_merge(s: int) -> void:
	var p: int = n_ptr[s]
	for k: int in 3:
		var idx: int = (p + k) % 3
		var ip: int = MERGE_IN[idx]
		var ib: int = n_ibuf[s * 5 + ip]
		var code: int = ib if ib >= 0 else _head_ready(s, ip)
		if code < 0:
			continue
		if _push(s, 0, code):
			if ib >= 0:
				n_ibuf[s * 5 + ip] = -1
			else:
				segs.take(n_in[s * 5 + ip])
			n_ptr[s] = (idx + 1) % 3
		break
	var pend: bool = n_ibuf[s * 5] >= 0 or n_ibuf[s * 5 + 2] >= 0 or n_ibuf[s * 5 + 3] >= 0
	work[s] = 1 if pend or _heads_ready(s, 4) else 0


func _step_intake(s: int) -> void:
	var it: FactoryNodes.Intake = n_obj[s] as FactoryNodes.Intake
	if it.acc_stems >= it.lot_milli:
		it.form()
	if it.lots.is_empty():
		work[s] = 1 if it.acc_stems >= it.lot_milli else 0
		return
	var p: int = it.ptr
	for k: int in 3:
		if it.lots.is_empty():
			break
		var o: int = (p + k) % 3
		if _connected(s, o) and _push(s, o, _log | (it.lots[0] << 12)):
			it.lots.remove_at(0)
			it.ptr = (o + 1) % 3
	work[s] = 1 if not it.lots.is_empty() or it.acc_stems >= it.lot_milli else 0


func _step_store(s: int) -> void:
	var st: FactoryNodes.Store = n_obj[s] as FactoryNodes.Store
	var base: int = s * 5
	for k: int in 2:
		var sg: int = n_in[base + k]
		if sg < 0:
			continue
		var gp: PackedInt32Array = segs.gaps[sg]
		if gp.is_empty() or gp[0] > segs.speed[sg]:
			continue
		var code: int = segs.items[sg][0]
		if st.market != "":
			segs.take(sg)
			_sell(s, st, code)
		elif st.accepts(code & FactoryNodes.GOOD_MASK):
			segs.take(sg)
			st.add(code & FactoryNodes.GOOD_MASK, code >> 12)
	if st.count > 0 and st.market == "":
		_store_out(s, st, 0)
		if st.count > 0:
			_store_out(s, st, 2)
	var linked: bool = n_lnk[s * 4] >= 0 or n_lnk[s * 4 + 2] >= 0
	work[s] = 1 if (st.count > 0 and linked) or _heads_ready(s, 2) else 0


func _store_out(s: int, st: FactoryNodes.Store, o: int) -> void:
	var sg: int = n_out[s * 4 + o]
	if sg >= 0:
		if segs.tail[sg] >= segs.min_gap and _push(s, o, st.peek()):
			st.pop_picked(true)
		else:
			want_out[s] = 1
	elif n_lnk[s * 4 + o] >= 0:
		var tn: int = n_lnk[s * 4 + o] >> 3
		if n_kind[tn] == K_PLANT and power.pl_pool[n_aux[tn]] >= power.pl_cap[n_aux[tn]]:
			return
		if _push(s, o, st.peek()):
			st.pop_picked(true)


# --- Rates -----------------------------------------------------------------------------------


## Raten der letzten [param window_ticks] Takte (ganze Eimer à 10 Takte, höchstens 600) in Teilen
## je Minute: `{window_ticks, produced, sold, burned}` mit {Gut: Rate} (nur Güter > 0).
func rates(window_ticks: int) -> Dictionary:
	var b: int = clampi(FactoryNodes.idiv(window_ticks, BUCKET_TICKS), 1, HIST)
	b = mini(b, st_filled)
	var sums: PackedInt64Array = PackedInt64Array()
	sums.resize(3 * gcount)
	for k: int in b:
		var h: PackedInt32Array = st_hist[posmod(st_pos - 1 - k, HIST)]
		for i: int in sums.size():
			sums[i] += h[i]
	var out: Dictionary = {"window_ticks": b * BUCKET_TICKS}
	var names: PackedStringArray = ["produced", "sold", "burned"]
	for c: int in 3:
		var d: Dictionary = {}
		for g: int in gcount:
			var n: int = sums[c * gcount + g]
			if n > 0:
				d[fd.items[g].id] = float(n) * 60.0 / float(b)
		out[names[c]] = d
	return out


# --- Zustand ---------------------------------------------------------------------------------


## Zustand als JSON-fähiges Dictionary (nur Ganzzahlen und Texte).
func to_dict() -> Dictionary:
	return FactorySimIO.to_dict(self)


## SHA-256 (Hex) über den gesamten Zustand ([method to_dict]).
func digest() -> String:
	return FactorySimIO.digest(self)


## Simulation aus einem Zustand: Teile und Netz stammen aus [param p_map] bzw. [param p_net].
static func from_dict(
	v: Variant, p_fd: DefsFactory3.Factory3Def, p_net: FactoryNet, p_map: FactoryMap
) -> FactorySim:
	var sim: FactorySim = FactorySim.new(p_fd, p_net, p_map)
	FactorySimIO.load_dict(sim, v)
	return sim


## Übernimmt Änderungen am Werk: [param p_net] ist das nach `net.update` aktuelle Netz; Teile auf
## geänderten Segmenten werden umgesetzt, Zustände unveränderter Knoten bleiben.
func rebuild(p_net: FactoryNet) -> void:
	halt_any = false
	FactorySimBuild.sync(self, p_net, false)


## Gegenwind: [param ids] = Teile, die stillstehen; [param net_parts] = Maschinen, deren ganzes
## Stromnetz ausfällt (alle Maschinen desselben Netzes stehen still). Ersetzt die vorige Maske.
func apply_halts(ids: PackedInt32Array, net_parts: PackedInt32Array) -> void:
	halt.resize(n_id.size())
	halt.fill(0)
	halt_any = false
	for id: int in ids:
		var s: int = slot_of.get(id, -1)
		if s >= 0:
			halt[s] = 1
			halt_any = true
	for id: int in net_parts:
		var s: int = slot_of.get(id, -1)
		if s < 0 or n_kind[s] != K_MACHINE:
			continue
		var nt: int = m_net[s]
		if nt < 0:
			# Maschine ohne Netz (Handbetrieb): ein Gewitter trifft kein Stromnetz.
			continue
		for m: int in mach_order:
			if n_kind[m] == K_MACHINE and m_net[m] == nt:
				halt[m] = 1
				halt_any = true
