class_name FactoryNodes
extends RefCounted
## Hilfsklassen der Item-Simulation (M5.9 Teil 1, Paket B; `docs/HOLZWIRTSCHAFT.md` 1.3, 9.3):
## Etikett-Tabellen (t ↔ Wert 2^(t/8) in Hundertstel-Bäumen), Rezept-Tabelle, Lager
## ([class Store]) und Annahme ([class Intake]). Alles ganzzahlig; die Tabellen entstehen nur aus
## exakt gerundeten IEEE-Operationen (kein pow), also auf jedem Rechner gleich.

## 2^(j/8), j = 0 … 7.
const FRAC: Array[float] = [
	1.0,
	1.0905077326652577,
	1.189207115002721,
	1.2968395546510096,
	1.4142135623730951,
	1.5422108254079407,
	1.681792830507429,
	1.8340080864093424,
]
## Anzahl der Etiketten (8 bit).
const TAGS: int = 256
## Bits des Guts im Teile-Code.
const GOOD_MASK: int = 4095

static var _b_h: PackedInt64Array = PackedInt64Array()
static var _mid: PackedFloat64Array = PackedFloat64Array()


## Wert des Etiketts [param t] in Hundertstel Statistik-Bäumen (100 · 2^(t/8)).
static func tag_value_h(t: int) -> int:
	return _b_h[t & 255] if t >= 0 and t < TAGS else _b_h[clampi(t, 0, TAGS - 1)]


## Etikett zu einem Wert in Hundertstel-Bäumen: round(8 · log2(v / 100)), 0 … 255.
static func tag_from_h(v: int) -> int:
	if v <= 100:
		return 0
	var f: float = float(v)
	var lo: int = 0
	var hi: int = TAGS - 1
	while lo < hi:
		var m: int = (lo + hi) >> 1
		if f <= _mid[m]:
			hi = m
		else:
			lo = m + 1
	return lo


static func _static_init() -> void:
	var b: PackedInt64Array = PackedInt64Array()
	for t: int in TAGS:
		var e: float = float(1 << (t >> 3))
		b.append(roundi(100.0 * FRAC[t & 7] * e))
	var mid: PackedFloat64Array = PackedFloat64Array()
	for t: int in TAGS - 1:
		mid.append(sqrt(float(b[t]) * float(b[t + 1])))
	mid.append(1.0e30)
	_mid = mid
	_b_h = b


## Ganzzahl-Division (zur 0 hin gerundet).
static func idiv(a: int, b: int) -> int:
	@warning_ignore("integer_division")
	return a / b


## a · b / c ohne 64-bit-Überlauf für 0 ≤ a, 0 < c, 0 ≤ b ≤ c (a/c · b + Rest).
static func mul_div(a: int, b: int, c: int) -> int:
	if c <= 0:
		return 0
	return idiv(a, c) * b + idiv((a % c) * b, c)


## Rezept-Tabelle: ganzzahlige Felder je Rezept-Index (Reihenfolge von fd.recipes).
class RecipeTable:
	extends RefCounted
	var cyc: PackedInt32Array = []
	var g0: PackedInt32Array = []
	var q0: PackedInt32Array = []
	var g1: PackedInt32Array = []
	var q1: PackedInt32Array = []
	## Index (0/1) der Haupt-Zutat (größter Holzanteil · Menge).
	var main: PackedInt32Array = []
	var og: PackedInt32Array = []
	var oq: PackedInt32Array = []
	var sg: PackedInt32Array = []
	var sq: PackedInt32Array = []
	## 0 = Reststoff-Haufen, 1 = Fackel.
	var sink: PackedInt32Array = []
	var cap0: PackedInt32Array = []
	var cap1: PackedInt32Array = []
	var capm: PackedInt32Array = []
	var caps: PackedInt32Array = []
	var by_id: Dictionary[String, int] = {}

	func _init(fd: DefsFactory3.Factory3Def) -> void:
		for i: int in fd.recipes.size():
			var r: DefsFactory3.RecipeDef = fd.recipes[i]
			by_id[r.id] = i
			cyc.append(r.cycle_ticks)
			var a0: int = fd.item_index(r.in_goods[0]) if r.in_goods.size() > 0 else -1
			var a1: int = fd.item_index(r.in_goods[1]) if r.in_goods.size() > 1 else -1
			g0.append(a0)
			g1.append(a1)
			q0.append(r.in_qty[0] if a0 >= 0 else 0)
			q1.append(r.in_qty[1] if a1 >= 0 else 0)
			var m: int = 0
			if a1 >= 0:
				var w0: float = fd.items[a0].wood * float(r.in_qty[0])
				var w1: float = fd.items[a1].wood * float(r.in_qty[1])
				m = 1 if w1 > w0 else 0
			main.append(m)
			cap0.append(maxi(2 * q0[i], 2) if a0 >= 0 else 0)
			cap1.append(maxi(2 * q1[i], 2) if a1 >= 0 else 0)
			var o: int = fd.item_index(r.out_goods[0]) if r.out_goods.size() > 0 else -1
			og.append(o)
			oq.append(r.out_qty[0] if o >= 0 else 0)
			capm.append(maxi(2 * oq[i], 2))
			var sgi: int = fd.item_index(r.side_goods[0]) if r.side_goods.size() > 0 else -1
			sg.append(sgi)
			sq.append(r.side_qty[0] if sgi >= 0 else 0)
			caps.append(maxi(2 * sq[i], 2) if sgi >= 0 else 0)
			sink.append(1 if r.side_sink == DefsFactory3.SINK_FLARE else 0)

	func index_of(id: String) -> int:
		return by_id.get(id, -1)


## Lager: Stapel (Gut, Anzahl, Summe der Etiketten-Werte in Hundertstel-Bäumen). Ausgabe reihum;
## ein ausgelagertes Teil bekommt das mittlere Etikett, der Rundungsrest bleibt im Stapel
## (leere Stapel geben ihn an [member carry] ab), so geht kein Wert verloren.
class Store:
	extends RefCounted
	var stacks: int = 0
	var stack_size: int = 0
	var good: PackedInt32Array = []
	var cnt: PackedInt32Array = []
	var sum: PackedInt64Array = []
	var rr: int = 0
	var carry: int = 0
	## Markt (nur Stationen): ankommende Teile werden verkauft statt gelagert.
	var market: String = ""
	## Gesamtzahl der Teile.
	var count: int = 0
	var _pick: int = -1
	var _cached: int = -1

	func _init(p_stacks: int = 1, p_size: int = 1) -> void:
		stacks = p_stacks
		stack_size = p_size

	func total() -> int:
		return count

	func count_of(g: int) -> int:
		var n: int = 0
		for i: int in good.size():
			if good[i] == g:
				n += cnt[i]
		return n

	func accepts(g: int) -> bool:
		if good.size() < stacks:
			return true
		for i: int in good.size():
			if good[i] == g and cnt[i] < stack_size:
				return true
		return false

	## Legt ein Teil ab; false, wenn kein Stapel Platz hat.
	func add(g: int, tag: int) -> bool:
		var b: int = FactoryNodes.tag_value_h(tag)
		_cached = -1
		for i: int in good.size():
			if good[i] == g and cnt[i] < stack_size:
				cnt[i] += 1
				sum[i] += b
				count += 1
				return true
		if good.size() >= stacks:
			return false
		var s: int = b + carry
		if s >= 1:
			carry = 0
		else:
			s = b
		good.append(g)
		cnt.append(1)
		sum.append(s)
		count += 1
		return true

	## Code des nächsten Teils (reihum über die Stapel) ohne es zu entnehmen, −1 wenn leer.
	func peek() -> int:
		if _cached >= 0:
			return _cached
		if good.is_empty():
			return -1
		_pick = rr % good.size()
		_cached = _code_at(_pick)
		return _cached

	## Code des nächsten Teils vom Gut [param g] oder −1.
	func peek_good(g: int) -> int:
		_cached = -1
		for i: int in good.size():
			if good[i] == g:
				_pick = i
				return _code_at(i)
		return -1

	func _code_at(i: int) -> int:
		var avg: int = FactoryNodes.idiv(sum[i], cnt[i])
		return good[i] | (FactoryNodes.tag_from_h(avg) << 12)

	## Entnimmt das mit [method peek] gewählte Teil; gibt seinen Wert (Hundertstel-Bäume) zurück.
	func pop_picked(advance: bool) -> int:
		var i: int = _pick
		var tag: int = FactoryNodes.tag_from_h(FactoryNodes.idiv(sum[i], cnt[i]))
		var b: int = FactoryNodes.tag_value_h(tag)
		sum[i] -= b
		cnt[i] -= 1
		count -= 1
		_cached = -1
		if cnt[i] == 0:
			carry += sum[i]
			good.remove_at(i)
			cnt.remove_at(i)
			sum.remove_at(i)
			if advance and not good.is_empty():
				rr = i % good.size()
			elif not good.is_empty():
				rr = rr % good.size()
		elif advance:
			rr = (i + 1) % good.size()
		_pick = -1
		return b

	## Summe aller Werte (Stapel + Rest) in Hundertstel-Bäumen.
	func value_h() -> int:
		var v: int = carry
		for s: int in sum:
			v += s
		return v

	func row() -> Array:
		var st: Array = []
		for i: int in good.size():
			st.append([good[i], cnt[i], sum[i]])
		return [rr, carry, market, st]

	func load_row(a: Array) -> bool:
		if a.size() != 4 or typeof(a[3]) != TYPE_ARRAY or typeof(a[2]) != TYPE_STRING:
			return false
		rr = maxi(FactoryMap.as_int(a[0]), 0)
		var cr: int = FactoryMap.as_int(a[1])
		carry = cr if cr != FactoryMap.BAD_INT else 0
		market = a[2]
		good = PackedInt32Array()
		cnt = PackedInt32Array()
		sum = PackedInt64Array()
		count = 0
		_cached = -1
		for e: Variant in a[3] as Array:
			if typeof(e) != TYPE_ARRAY or (e as Array).size() != 3:
				continue
			var t: Array = e
			var g: int = FactoryMap.as_int(t[0])
			var c: int = FactoryMap.as_int(t[1])
			var sm: int = FactoryMap.as_int(t[2])
			if g < 0 or c < 1 or c > stack_size or sm == FactoryMap.BAD_INT:
				continue
			if good.size() >= stacks:
				break
			good.append(g)
			cnt.append(c)
			sum.append(sm)
			count += c
		rr = rr % maxi(good.size(), 1)
		return true


## Annahme: Zulauf in Weltstämmen (Festkomma 1/1000) und Wert (Hundertstel-Bäume) wird zu Losen
## mit Etikett; der Rundungsfehler bleibt im Zähler und geht ins nächste Los.
class Intake:
	extends RefCounted
	var acc_stems: int = 0
	var acc_value: int = 0
	## Etiketten der fertigen Lose, älteste zuerst.
	var lots: PackedByteArray = []
	var ptr: int = 0
	var buffer: int = 200
	var lot_milli: int = 12000

	func _init(p_buffer: int = 200, p_lot_stems: int = 12) -> void:
		buffer = p_buffer
		lot_milli = p_lot_stems * 1000

	## Freier Platz in Tausendstel-Stämmen.
	func free_milli() -> int:
		return maxi((buffer - lots.size()) * lot_milli - acc_stems, 0)

	## Nimmt höchstens [param stems_milli] mit dem Wert [param value_h] an; gibt die Menge zurück.
	func offer(stems_milli: int, value_h: int) -> int:
		if stems_milli <= 0:
			return 0
		var take: int = mini(stems_milli, free_milli())
		if take <= 0:
			return 0
		var v: int = (
			value_h if take == stems_milli else FactoryNodes.mul_div(value_h, take, stems_milli)
		)
		acc_stems += take
		acc_value += v
		form()
		return take

	## Bildet Lose, solange ein ganzes Los im Zähler steckt und Platz im Puffer ist.
	func form() -> void:
		while acc_stems >= lot_milli and lots.size() < buffer:
			var lot_h: int = FactoryNodes.mul_div(acc_value, lot_milli, acc_stems)
			var tag: int = FactoryNodes.tag_from_h(lot_h)
			lots.append(tag)
			acc_stems -= lot_milli
			acc_value -= FactoryNodes.tag_value_h(tag)

	## Nimmt das jüngste fertige Los (Spieler holt Stämme am Schacht); sein Etikett, -1 ohne Los.
	func take_lot() -> int:
		if lots.is_empty():
			return -1
		var tag: int = lots[lots.size() - 1]
		lots.resize(lots.size() - 1)
		return tag

	func row() -> Array:
		return [acc_stems, acc_value, Array(lots), ptr]

	func load_row(a: Array) -> bool:
		if a.size() != 4 or typeof(a[2]) != TYPE_ARRAY:
			return false
		var s: int = FactoryMap.as_int(a[0])
		var v: int = FactoryMap.as_int(a[1])
		var p: int = FactoryMap.as_int(a[3])
		if s < 0 or v == FactoryMap.BAD_INT or p < 0:
			return false
		acc_stems = s
		acc_value = v
		ptr = p % 3
		lots = PackedByteArray()
		for t: Variant in a[2] as Array:
			var tag: int = FactoryMap.as_int(t)
			if tag >= 0 and tag < TAGS and lots.size() < buffer:
				lots.append(tag)
		return true
