class_name Plantation
extends RefCounted
## Plantage (FORTSCHRITT 7.3/7.4): Lose, Wachstum, Pflanzen, Ernte, Aggregat. Reine Logik.
##
## Los = `[cx:int, cz:int, takt:int, art:String, bits:String, q:int]`; `bits` = Base64 von 225 Bit
## (29 Bytes, Slot s = Byte s>>3, Bit s&7). Alter = (tick - takt) · 0,1 s · q/1000. Das Alter eines
## Loses gilt für alle seine Bäume (Handpflanzungen innerhalb `lot_merge_s` teilen ein Los).
##
## Bodenermüdung (FORTSCHRITT 7.5): `q` (Promille, 1000 = bester Boden) ist die Bodenqualität des
## Chunks beim Pflanzen und bremst das Wachstum des Loses. Jede Ernte senkt die Qualität des
## Chunks (`soil`: "cx,cz" -> [q, takt]); Bodensanierung ([member soil_rec]) hebt sie mit der Zeit,
## Dünger ([member wear_mult]) mindert den Verschleiß.

const SLOTS: int = 225
const BYTES: int = 29
const B64_LEN: int = 40
const TICK_S: float = 0.1
## Virtueller Chunk für das Aggregat (Simulator/Offline), weit weg von echten Chunks.
const AGG_CX: int = 1000000
const AGG_ART: String = "auto"
## Höchstzahl gespeicherter Chunk-Böden.
const MAX_SOIL: int = 8192

var lots: Array = []
var staff: Dictionary = {}
var auto: bool = false
var planted: int = 0
var harvested: int = 0
var earned: float = 0.0
## Bodenqualität je Chunk: "cx,cz" -> [q:float (Promille), takt:int].
var soil: Dictionary = {}
## Wirkung der gekauften Knoten, vor jeder Rechnung gesetzt (nicht gespeichert): Wiederherstellung
## in Prozentpunkten je Minute und Faktor auf den Verschleiß.
var soil_rec: float = 0.0
var wear_mult: float = 1.0
## Schwerpunkt-Faktoren des Personals (M6 Teil 3, [StaffEffects]) auf Pflanz- und Erntetempo,
## ebenfalls vor jeder Rechnung gesetzt und nicht gespeichert.
var plant_focus: float = 1.0
var harvest_focus: float = 1.0

# Nicht serialisiert (Rundungsreste und Zeiger des Aggregats; Verlust beim Laden < 1 Baum).
var _carry_plant: float = 0.0
var _carry_harvest: float = 0.0
## Aggregat: Chunks des virtuellen Bodens mit freien Plätzen (cz -> true) und der nächste
## unberührte Chunk; -1 = noch nicht eingerichtet (wird beim ersten Pflanzen aus den Losen gelesen).
var _free_chunks: Dictionary = {}
var _next_chunk: int = -1
## Zwischengespeicherte Baumzahl (-1 = unbekannt, wird bei Bedarf gezählt).
var _stock: int = -1

# --- Bitset (225 Bit als Base64) ---


## Leeres Bitset als Base64.
static func bits_empty() -> String:
	var b: PackedByteArray = PackedByteArray()
	b.resize(BYTES)
	return Marshalls.raw_to_base64(b)


## Base64 -> 29 Bytes; ungültige Länge ergibt ein leeres Bitset.
static func bits_to_bytes(bits: String) -> PackedByteArray:
	var b: PackedByteArray = PackedByteArray()
	if bits.length() == B64_LEN:
		b = Marshalls.base64_to_raw(bits)
	if b.size() != BYTES:
		b = PackedByteArray()
		b.resize(BYTES)
	return b


static func bytes_to_bits(b: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(b)


## Bit `slot` (0..224) gesetzt?
static func bits_get(bits: String, slot: int) -> bool:
	if slot < 0 or slot >= SLOTS:
		return false
	return _byte_get(bits_to_bytes(bits), slot)


## Neues Bitset mit gesetztem/gelöschtem Bit `slot`.
static func bits_set(bits: String, slot: int, on: bool) -> String:
	var b: PackedByteArray = bits_to_bytes(bits)
	if slot >= 0 and slot < SLOTS:
		_byte_set(b, slot, on)
	return Marshalls.raw_to_base64(b)


## Anzahl gesetzter Bits.
static func bits_count(bits: String) -> int:
	return _byte_count(bits_to_bytes(bits))


static func _byte_get(b: PackedByteArray, slot: int) -> bool:
	return (b[slot >> 3] >> (slot & 7)) & 1 == 1


static func _byte_set(b: PackedByteArray, slot: int, on: bool) -> void:
	var m: int = 1 << (slot & 7)
	if on:
		b[slot >> 3] = b[slot >> 3] | m
	else:
		b[slot >> 3] = b[slot >> 3] & ~m & 0xFF


static func _byte_count(b: PackedByteArray) -> int:
	var n: int = 0
	for s: int in SLOTS:
		if _byte_get(b, s):
			n += 1
	return n


# --- Wachstum und Wert ---


## 0 Sämling, 1 Jungbaum, 2 hiebsreif, 3 voll (Grenzen `growth_s`).
static func growth_stage(f: DefsProgress.ForestryDef, age_s: float) -> int:
	for i: int in 3:
		if age_s < f.growth_s[i]:
			return i
	return 3


## Erntewert als Anteil: 0 vor hiebsreif, `harvest_value[0]` ab hiebsreif, `[1]` ab voll.
static func value_share(f: DefsProgress.ForestryDef, age_s: float) -> float:
	var st: int = growth_stage(f, age_s)
	if st < 2:
		return 0.0
	return f.harvest_value[st - 2]


## Wert eines vollen Plantagenbaums (Statistik-Bäume).
static func full_value(f: DefsProgress.ForestryDef, n_stat: float, cert: float) -> float:
	return f.tree_weight * f.price_factor * cert * n_stat


## Setzlingspreis in Geld, gegeben der Wert eines vollen Baums in Geld.
static func sapling_cost(f: DefsProgress.ForestryDef, full_value_money: float) -> float:
	return full_value_money * f.sapling_cost_frac


# --- Raten (geschlossene Form) ---


## Gepflanzte Bäume/s aller Einheiten laut `staff_in` (id -> Anzahl).
static func plant_rate(f: DefsProgress.ForestryDef, staff_in: Dictionary) -> float:
	var r: float = 0.0
	for k: DefsProgress.ForestryKind in f.kinds:
		r += k.plant_rate * float(staff_in.get(k.id, 0) as int)
	return r


## Geerntete Bäume/s aller Einheiten laut `staff_in`.
static func harvest_rate(f: DefsProgress.ForestryDef, staff_in: Dictionary) -> float:
	var r: float = 0.0
	for k: DefsProgress.ForestryKind in f.kinds:
		r += k.harvest_rate * float(staff_in.get(k.id, 0) as int)
	return r


# --- Zustand ---


## Alle Bäume (gepflanzt, egal welcher Reife).
func count() -> int:
	var n: int = 0
	for lot: Array in lots:
		n += bits_count(str(lot[4]))
	return n


## Verwirft die zwischengespeicherte Baumzahl (nach Eingriffen von außen, z. B. Waldbrand).
func invalidate_stock() -> void:
	_stock = -1


## Baumzahl aus dem Zwischenspeicher (zählt nur beim ersten Aufruf nach dem Laden).
func stock() -> int:
	if _stock < 0:
		_stock = count()
	return _stock


## Wachstumszeit bis hiebsreif (s) im Gleichgewicht mit Wuchsfaktor [param growth_mult],
## Verschleißfaktor [param wear_factor] und Bodensanierung [param rec] (Prozentpunkte je Minute):
## Die Bodenqualität pendelt sich dort ein, wo die Erholung während der Reifezeit den Verschleiß
## einer Ernte ausgleicht (zwischen Untergrenze und 1; ohne Sanierung bleibt sie an der
## Untergrenze).
static func steady_ripe_s(
	f: DefsProgress.ForestryDef, growth_mult: float, wear_factor: float, rec: float
) -> float:
	var base: float = f.growth_s[1] * growth_mult
	var wear: float = f.wear_per_cycle * wear_factor
	var q: float = 1.0
	if wear > 0.0:
		q = f.soil_floor if rec <= 0.0 else clampf(base * rec / (6000.0 * wear), f.soil_floor, 1.0)
	return base / q


## Bäume im Chunk (cx, cz).
func count_chunk(cx: int, cz: int) -> int:
	var n: int = 0
	for lot: Array in lots:
		if (lot[0] as int) == cx and (lot[1] as int) == cz:
			n += bits_count(str(lot[4]))
	return n


## Hiebsreife Bäume (Wertanteil > 0).
func count_ripe(f: DefsProgress.ForestryDef, tick: int) -> int:
	var n: int = 0
	for lot: Array in lots:
		if value_share(f, _age(lot, tick)) > 0.0:
			n += bits_count(str(lot[4]))
	return n


## Sekunden, bis das nächste noch nicht hiebsreife Los reif wird (−1 = kein junges Los).
func next_ripe_s(f: DefsProgress.ForestryDef, tick: int) -> float:
	var best: float = -1.0
	for lot: Array in lots:
		var age: float = _age(lot, tick)
		if growth_stage(f, age) >= 2:
			continue
		var q: float = float(lot[5] as int) / 1000.0 if lot.size() > 5 else 1.0
		var left: float = (f.growth_s[1] - age) / maxf(q, 0.01)
		best = left if best < 0.0 else minf(best, left)
	return best


## Summe der Wertanteile aller Bäume (Erntewert des Bestands in Vollbäumen).
func total_value(f: DefsProgress.ForestryDef, tick: int) -> float:
	var v: float = 0.0
	for lot: Array in lots:
		v += value_share(f, _age(lot, tick)) * float(bits_count(str(lot[4])))
	return v


func is_occupied(cx: int, cz: int, slot: int) -> bool:
	for lot: Array in lots:
		if (lot[0] as int) == cx and (lot[1] as int) == cz and bits_get(str(lot[4]), slot):
			return true
	return false


static func _age(lot: Array, tick: int) -> float:
	var q: float = float(lot[5] as int) / 1000.0 if lot.size() > 5 else 1.0
	return float(tick - (lot[2] as int)) * TICK_S * q


# --- Boden ---


static func _soil_key(cx: int, cz: int) -> String:
	return "%d,%d" % [cx, cz]


## Bodenqualität des Chunks in Promille zum Takt [param tick] (mit Bodensanierung seit der letzten
## Ernte; 1000 = unberührt).
func soil_q(cx: int, cz: int, tick: int) -> float:
	var e: Variant = soil.get(_soil_key(cx, cz), null)
	if not (e is Array):
		return 1000.0
	var a: Array = e
	var dt_s: float = maxf(float(tick - (a[1] as int)) * TICK_S, 0.0)
	return minf(1000.0, (a[0] as float) + soil_rec * 10.0 / 60.0 * dt_s)


## Verschleiß durch [param n] Ernten im Chunk.
func _wear(f: DefsProgress.ForestryDef, cx: int, cz: int, n: int, tick: int) -> void:
	if n <= 0 or not f.wear_per_cycle > 0.0:
		return
	var q: float = soil_q(cx, cz, tick)
	var loss: float = f.wear_per_cycle * 1000.0 / float(SLOTS) * wear_mult * float(n)
	soil[_soil_key(cx, cz)] = [maxf(q - loss, f.soil_floor * 1000.0), tick]


## Neues Los mit der Bodenqualität des Chunks (Index in `lots`).
func _new_lot(cx: int, cz: int, tick: int, art: String) -> int:
	var q: int = clampi(roundi(soil_q(cx, cz, tick)), 1, 1000)
	lots.append([cx, cz, tick, art, bits_empty(), q])
	return lots.size() - 1


## Mittlere Bodenqualität (0..1) aller Lose, nach Bäumen gewichtet; 1 ohne Bäume.
func mean_quality() -> float:
	var n: int = 0
	var s: float = 0.0
	for lot: Array in lots:
		var c: int = bits_count(str(lot[4]))
		n += c
		s += float(c) * (float(lot[5] as int) / 1000.0 if lot.size() > 5 else 1.0)
	return s / float(n) if n > 0 else 1.0


func _find_lot(f: DefsProgress.ForestryDef, cx: int, cz: int, art: String, tick: int) -> int:
	var frist: float = f.lot_merge_s / TICK_S
	for i: int in range(lots.size() - 1, -1, -1):
		var lot: Array = lots[i]
		if (lot[0] as int) != cx or (lot[1] as int) != cz or str(lot[3]) != art:
			continue
		var dt: int = tick - (lot[2] as int)
		if dt >= 0 and float(dt) <= frist:
			return i
	return -1


## Setzt einen Baum auf Slot 0..224. False bei besetztem/ungültigem Slot oder voller Los-Tabelle.
func plant(
	f: DefsProgress.ForestryDef, cx: int, cz: int, slot: int, art: String, tick: int
) -> bool:
	if slot < 0 or slot >= SLOTS or is_occupied(cx, cz, slot):
		return false
	var i: int = _find_lot(f, cx, cz, art, tick)
	if i < 0:
		if lots.size() >= f.max_lots:
			return false
		i = _new_lot(cx, cz, tick, art)
	var lot: Array = lots[i]
	lot[4] = bits_set(str(lot[4]), slot, true)
	planted += 1
	if _stock >= 0:
		_stock += 1
	return true


## Füllt bis zu `n` freie Slots eines Chunks (aufsteigend). Gibt die Zahl der gesetzten Bäume
## zurück, -1 wenn Chunk Platz hätte, aber max_lots erreicht ist.
func _fill_chunk(
	f: DefsProgress.ForestryDef, cx: int, cz: int, art: String, tick: int, n: int
) -> int:
	var occ: PackedByteArray = PackedByteArray()
	occ.resize(BYTES)
	for lot: Array in lots:
		if (lot[0] as int) == cx and (lot[1] as int) == cz:
			var lb: PackedByteArray = bits_to_bytes(str(lot[4]))
			for j: int in BYTES:
				occ[j] = occ[j] | lb[j]
	var free: Array[int] = []
	for s: int in SLOTS:
		if free.size() >= n:
			break
		if not _byte_get(occ, s):
			free.append(s)
	if free.is_empty():
		return 0
	var i: int = _find_lot(f, cx, cz, art, tick)
	if i < 0:
		if lots.size() >= f.max_lots:
			return -1
		i = _new_lot(cx, cz, tick, art)
	var lot2: Array = lots[i]
	var b: PackedByteArray = bits_to_bytes(str(lot2[4]))
	for s: int in free:
		_byte_set(b, s, true)
	lot2[4] = bytes_to_bits(b)
	planted += free.size()
	if _stock >= 0:
		_stock += free.size()
	return free.size()


## Lose in Ernte-Reihenfolge: ältestes (reifstes) zuerst, bei Gleichstand nach Index.
func _ripe_order(f: DefsProgress.ForestryDef, tick: int) -> Array[int]:
	var idx: Array[int] = []
	for i: int in lots.size():
		if value_share(f, _age(lots[i] as Array, tick)) > 0.0:
			idx.append(i)
	idx.sort_custom(
		func(a: int, b: int) -> bool:
			var ta: int = (lots[a] as Array)[2] as int
			var tb: int = (lots[b] as Array)[2] as int
			return ta < tb or (ta == tb and a < b)
	)
	return idx


## Erntet einen bestimmten Slot. Gibt den Wertanteil zurück, 0.0 wenn leer oder nicht hiebsreif.
func harvest_slot(f: DefsProgress.ForestryDef, cx: int, cz: int, slot: int, tick: int) -> float:
	if slot < 0 or slot >= SLOTS:
		return 0.0
	for i: int in lots.size():
		var lot: Array = lots[i]
		if (lot[0] as int) != cx or (lot[1] as int) != cz or not bits_get(str(lot[4]), slot):
			continue
		var share: float = value_share(f, _age(lot, tick))
		if share <= 0.0:
			return 0.0
		lot[4] = bits_set(str(lot[4]), slot, false)
		harvested += 1
		if _stock > 0:
			_stock -= 1
		_wear(f, cx, cz, 1, tick)
		if bits_count(str(lot[4])) == 0:
			lots.remove_at(i)
		return share
	return 0.0


## Erntet bis zu `n` Bäume, reifste (älteste, ab voll zuerst) zuerst, je Los nach Slot
## aufsteigend. Ergebnis: Liste `[cx, cz, slot, wertanteil]`.
func harvest_ripe(f: DefsProgress.ForestryDef, n: int, tick: int) -> Array:
	var out: Array = []
	_harvest(f, n, tick, out)
	return out


## Kern der Ernte; füllt `out` und gibt die Summe der Wertanteile zurück.
func _harvest(f: DefsProgress.ForestryDef, n: int, tick: int, out: Array) -> float:
	var left: int = n
	var total: float = 0.0
	var emptied: Array[int] = []
	for i: int in _ripe_order(f, tick):
		if left <= 0:
			break
		var lot: Array = lots[i]
		var share: float = value_share(f, _age(lot, tick))
		var b: PackedByteArray = bits_to_bytes(str(lot[4]))
		var remaining: int = 0
		var taken: int = 0
		for s: int in SLOTS:
			if not _byte_get(b, s):
				continue
			if left > 0:
				_byte_set(b, s, false)
				left -= 1
				taken += 1
				harvested += 1
				total += share
				out.append([lot[0] as int, lot[1] as int, s, share])
			else:
				remaining += 1
		lot[4] = bytes_to_bits(b)
		if _stock >= taken:
			_stock -= taken
		_wear(f, lot[0] as int, lot[1] as int, taken, tick)
		if taken > 0 and _next_chunk >= 0 and (lot[0] as int) == AGG_CX:
			_free_chunks[lot[1] as int] = true
		if remaining == 0:
			emptied.append(i)
	for k: int in range(emptied.size() - 1, -1, -1):
		lots.remove_at(emptied[k])
	return total


# --- Aggregat (Simulator/Offline) ---


## Näherung für `dt` Sekunden: erst Ernte (`harvest_rate`, reifste zuerst), dann Pflanzung
## (`plant_rate`; mit `auto` mindestens so viele, wie geerntet wurden; höchstens [param cap_trees]
## Bäume im Bestand, −1 = unbegrenzt) in freie Slots eines virtuellen Chunks (Art "auto").
## Rundungsreste werden mitgeführt, alles deterministisch.
## Ergebnis: `planted` (int), `harvested` (int), `share` (Summe der Wertanteile der Ernte).
func advance_aggregate(
	f: DefsProgress.ForestryDef, dt: float, tick: int, cap_trees: int = -1
) -> Dictionary:
	_carry_harvest += harvest_rate(f, staff) * harvest_focus * dt
	var nh: int = floori(_carry_harvest)
	_carry_harvest -= float(nh)
	var h_before: int = harvested
	var share: float = 0.0
	if nh > 0:
		var sink: Array = []
		share = _harvest(f, nh, tick, sink)
	var got: int = harvested - h_before
	_carry_plant += plant_rate(f, staff) * plant_focus * dt
	var np: int = floori(_carry_plant)
	_carry_plant -= float(np)
	if auto:
		np = maxi(np, got)
	# Die Pflanzfläche wächst mit der Kahlfläche: nicht mehr Bäume als Plätze ([param cap_trees]).
	if cap_trees >= 0:
		np = mini(np, maxi(cap_trees - stock(), 0))
	var p_before: int = planted
	_plant_virtual(f, np, tick)
	return {"planted": planted - p_before, "harvested": got, "share": share}


func _plant_virtual(f: DefsProgress.ForestryDef, n: int, tick: int) -> void:
	if n <= 0:
		return
	if _next_chunk < 0:
		_init_virtual()
	var left: int = n
	var guard: int = ceili(float(n) / float(SLOTS)) + _free_chunks.size() + 4
	while left > 0 and guard > 0:
		guard -= 1
		# Ältesten (niedrigsten) Chunk mit freien Plätzen neu bepflanzen, sonst einen frischen.
		var cz: int = _next_chunk
		for c: Variant in _free_chunks:
			cz = mini(cz, c as int)
		var k: int = _fill_chunk(f, AGG_CX, cz, AGG_ART, tick, left)
		if k < 0:
			return
		left -= k
		if left > 0:
			# Der Chunk ist jetzt voll (weniger freie Plätze als gewünscht).
			_free_chunks.erase(cz)
		else:
			_free_chunks[cz] = true
		if cz >= _next_chunk:
			_next_chunk = cz + 1


## Liest den Zustand des virtuellen Bodens aus den Losen: belegte Plätze je Chunk, freie Chunks
## unterhalb des nächsten unberührten.
func _init_virtual() -> void:
	var occupied: Dictionary = {}
	var top: int = -1
	for lot: Array in lots:
		if (lot[0] as int) == AGG_CX:
			var cz: int = lot[1] as int
			occupied[cz] = (occupied.get(cz, 0) as int) + bits_count(str(lot[4]))
			top = maxi(top, cz)
	_free_chunks.clear()
	_next_chunk = top + 1
	for cz: int in range(0, _next_chunk):
		if (occupied.get(cz, 0) as int) < SLOTS:
			_free_chunks[cz] = true


# --- Spielstand ---


func to_dict() -> Dictionary:
	var l: Array = []
	for lot: Array in lots:
		l.append(
			[
				lot[0] as int,
				lot[1] as int,
				lot[2] as int,
				str(lot[3]),
				str(lot[4]),
				lot[5] as int if lot.size() > 5 else 1000
			]
		)
	var s: Dictionary = {}
	for id: Variant in staff:
		s[str(id)] = (staff[id] as int)
	var so: Dictionary = {}
	for k: Variant in soil:
		var a: Array = soil[k]
		so[str(k)] = [a[0] as float, a[1] as int]
	return {
		"lots": l,
		"staff": s,
		"soil": so,
		"auto": auto,
		"planted": planted,
		"harvested": harvested,
		"earned": earned,
	}


## Liest einen (ggf. JSON-geparsten) Block; fehlerhafte Einträge werden verworfen.
static func from_dict(d: Dictionary) -> Plantation:
	var p: Plantation = Plantation.new()
	var raw_lots: Variant = d.get("lots", [])
	if raw_lots is Array:
		for e: Variant in raw_lots:
			if e is Array and (e as Array).size() >= 5:
				var a: Array = e
				var raw: String = str(a[4])
				var bits: String = raw if _is_b64(raw) else bits_empty()
				var q: int = (
					clampi(roundi(a[5] as float), 1, 1000)
					if a.size() > 5 and _is_num(a[5])
					else 1000
				)
				p.lots.append([a[0] as int, a[1] as int, a[2] as int, str(a[3]), bits, q])
	var raw_staff: Variant = d.get("staff", {})
	if raw_staff is Dictionary:
		for id: Variant in raw_staff:
			p.staff[str(id)] = (raw_staff[id] as int)
	var raw_soil: Variant = d.get("soil", {})
	if raw_soil is Dictionary:
		for k: Variant in raw_soil:
			var v: Variant = raw_soil[k]
			if (
				typeof(k) == TYPE_STRING
				and v is Array
				and (v as Array).size() >= 2
				and _is_num((v as Array)[0])
				and _is_num((v as Array)[1])
				and p.soil.size() < MAX_SOIL
			):
				var sa: Array = v
				var sq: float = clampf(sa[0] as float, 1.0, 1000.0)
				p.soil[str(k)] = [sq, roundi(sa[1] as float)]
	p.auto = (d.get("auto", false) as bool)
	p.planted = (d.get("planted", 0) as int)
	p.harvested = (d.get("harvested", 0) as int)
	p.earned = (d.get("earned", 0.0) as float)
	return p


static func _is_num(v: Variant) -> bool:
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return false
	var x: float = v
	return is_finite(x)


static func _is_b64(s: String) -> bool:
	if s.length() != B64_LEN:
		return false
	var re: RegEx = RegEx.create_from_string("^[A-Za-z0-9+/]{39}=$")
	return re.search(s) != null
