class_name FactorySegments
extends RefCounted
## Bandsegmente der Item-Simulation (M5.9 Teil 1, Paket B; Konzept `docs/HOLZWIRTSCHAFT.md` 9.2):
## Teile haben keine eigene Position, sondern stehen als Folge vom Kopf (Ausgang) zum Ende
## (Segmentanfang) mit Lücken dazwischen. Einheiten: 1 Feld = 240 E, Mindestabstand S = min_gap.
##
## Je Segment (Slot s):
## - items[s]: Teile-Codes vom Kopf zum Ende (Gut | Etikett << 12),
## - gaps[s]: für das Kopfteil der Abstand zum Segmentende, für jedes weitere Teil die freie Lücke
##   zum Vordermann ÜBER den Mindestabstand S hinaus (tatsächlicher Abstand = S + Lücke),
## - tail[s]: Abstand des letzten Teils vom Segmentanfang (leer: Länge); ein Knoten darf am Anfang
##   einfügen, wenn tail ≥ S,
## - act[s]: Index (≥ 1) der ersten Lücke > 0 hinter dem Kopf, sonst die Teilezahl.
## Ein Takt bewegt nur die erste Lücke (Factorio-Prinzip), alles dahinter wandert implizit mit;
## volle, gestaute oder leere Segmente schlafen, bis ein Knoten sie weckt ([method wake]).
## Ein Kopfteil gilt als bereit, wenn sein Abstand zum Ende höchstens dem Tempo entspricht
## (es käme in diesem Takt an); dann darf der Zielknoten es mit [method take] nehmen.
## Alles ganzzahlig, ohne Nodes. Die Reihenfolge der Segmente im Takt ist ohne Einfluss, weil
## Segmente sich im Bewegungsschritt nicht beeinflussen.

## Segment-ID -> Slot.
var slot_of: Dictionary[int, int] = {}
var seg_id: PackedInt32Array = []
var len_u: PackedInt32Array = []
var speed: PackedInt32Array = []
var tail: PackedInt32Array = []
var act: PackedInt32Array = []
var awake: PackedByteArray = []
var items: Array[PackedInt32Array] = []
var gaps: Array[PackedInt32Array] = []
## Bandteile, deren Längen und Spuren je Slot (für das Umsetzen der Teile bei Netzänderungen).
var belts: Array[PackedInt32Array] = []
var belt_len: Array[PackedInt32Array] = []
var belt_lane: Array[PackedInt32Array] = []
## Knoten am Segmentanfang (Quelle) und am Kopf (Ziel) oder −1.
var seg_src: PackedInt32Array = []
var seg_dst: PackedInt32Array = []
## Je Knoten: 1 = muss im nächsten Takt bearbeitet werden; 1 = wartet auf Platz am Segmentanfang.
## Das Segment setzt sie: Kopf bereit → Ziel arbeitet, Platz am Anfang → Quelle arbeitet.
var node_work: PackedByteArray = []
var node_want: PackedByteArray = []
var min_gap: int = 60

var _free: PackedInt32Array = []
var _awake_list: PackedInt32Array = []
var _spare: PackedInt32Array = []


func _init(p_min_gap: int = 60) -> void:
	min_gap = maxi(p_min_gap, 1)


## Legt ein Segment an (leer, wach) und gibt den Slot zurück.
func alloc(id: int, length_u: int, speed_u: int) -> int:
	var s: int
	if _free.is_empty():
		s = seg_id.size()
		seg_id.append(id)
		len_u.append(length_u)
		speed.append(speed_u)
		tail.append(length_u)
		act.append(0)
		awake.append(0)
		items.append(PackedInt32Array())
		gaps.append(PackedInt32Array())
		belts.append(PackedInt32Array())
		belt_len.append(PackedInt32Array())
		belt_lane.append(PackedInt32Array())
		seg_src.append(-1)
		seg_dst.append(-1)
	else:
		s = _free[_free.size() - 1]
		_free.resize(_free.size() - 1)
		seg_id[s] = id
		len_u[s] = length_u
		speed[s] = speed_u
		tail[s] = length_u
		act[s] = 0
		items[s] = PackedInt32Array()
		gaps[s] = PackedInt32Array()
		belts[s] = PackedInt32Array()
		belt_len[s] = PackedInt32Array()
		belt_lane[s] = PackedInt32Array()
		seg_src[s] = -1
		seg_dst[s] = -1
	slot_of[id] = s
	wake(s)
	return s


## Gibt den Slot frei (die Teile gehen verloren; vorher mit [method positions] sichern).
func release(s: int) -> void:
	if s < 0 or s >= seg_id.size() or seg_id[s] < 0:
		return
	slot_of.erase(seg_id[s])
	seg_id[s] = -1
	items[s] = PackedInt32Array()
	gaps[s] = PackedInt32Array()
	_free.append(s)


## Setzt Teile-Folge und Zustand zurück.
func clear() -> void:
	slot_of.clear()
	seg_id = PackedInt32Array()
	len_u = PackedInt32Array()
	speed = PackedInt32Array()
	tail = PackedInt32Array()
	act = PackedInt32Array()
	awake = PackedByteArray()
	items = []
	gaps = []
	belts = []
	belt_len = []
	belt_lane = []
	seg_src = PackedInt32Array()
	seg_dst = PackedInt32Array()
	_free = PackedInt32Array()
	_awake_list = PackedInt32Array()
	_spare = PackedInt32Array()


## Weckt das Segment [param s].
func wake(s: int) -> void:
	if awake[s] == 0:
		awake[s] = 1
		_awake_list.append(s)


## Weckt alle Segmente.
func wake_all() -> void:
	for s: int in seg_id.size():
		if seg_id[s] >= 0:
			wake(s)


## Anzahl Teile auf dem Segment.
func item_count(s: int) -> int:
	return items[s].size()


## Anzahl Teile auf allen Segmenten.
func total_items() -> int:
	var n: int = 0
	for s: int in seg_id.size():
		n += items[s].size()
	return n


## Anzahl wacher Segmente (Messwert).
func awake_count() -> int:
	return _awake_list.size()


## Code des bereiten Kopfteils (kommt in diesem Takt am Ende an) oder −1.
func ready_code(s: int) -> int:
	var gp: PackedInt32Array = gaps[s]
	if gp.is_empty() or gp[0] > speed[s]:
		return -1
	return items[s][0]


## Entfernt das Kopfteil und gibt seinen Code zurück (nur nach [method ready_code] ≥ 0).
func take(s: int) -> int:
	var it: PackedInt32Array = items[s]
	var gp: PackedInt32Array = gaps[s]
	var code: int = it[0]
	var n: int = gp.size()
	if n == 1:
		it.clear()
		gp.clear()
		tail[s] = len_u[s]
		act[s] = 0
	else:
		gp[1] = gp[0] + min_gap + gp[1]
		it.remove_at(0)
		gp.remove_at(0)
		var a: int = act[s]
		if a <= 1:
			a = 1
			while a < n - 1 and gp[a] == 0:
				a += 1
		else:
			a -= 1
		act[s] = a
	wake(s)
	return code


## true, wenn am Segmentanfang ein Teil eingefügt werden kann.
func can_insert(s: int) -> bool:
	return tail[s] >= min_gap


## Fügt [param code] am Anfang ein (false: kein Platz). Ein Teil, das mehr als einen Takt Platz
## hatte, steigt höchstens ein Tempo weit ein (kein Vorsprung).
func insert(s: int, code: int) -> bool:
	var t: int = tail[s]
	if t < min_gap:
		return false
	var it: PackedInt32Array = items[s]
	var gp: PackedInt32Array = gaps[s]
	var n: int = gp.size()
	if n == 0:
		gp.append(len_u[s])
		it.append(code)
		tail[s] = 0
		act[s] = 1
	else:
		var x: int = mini(t - min_gap, speed[s])
		var g: int = t - x - min_gap
		gp.append(g)
		it.append(code)
		tail[s] = x
		if act[s] == n:
			act[s] = n if g > 0 else n + 1
	wake(s)
	return true


## Abstände der Teile vom Segmentanfang, Kopf zuerst.
func positions(s: int) -> PackedInt32Array:
	var out: PackedInt32Array = []
	var gp: PackedInt32Array = gaps[s]
	var d: int = 0
	for i: int in gp.size():
		d = gp[0] if i == 0 else d + min_gap + gp[i]
		out.append(len_u[s] - d)
	return out


## Fügt [param code] an der Stelle [param pos] (E vom Segmentanfang) ein, wenn beidseitig der
## Mindestabstand bleibt (z. B. Stamm von Hand auf ein Band).
func insert_at(s: int, pos: int, code: int) -> bool:
	var length: int = len_u[s]
	if pos < 0 or pos > length:
		return false
	var ps: PackedInt32Array = positions(s)
	var k: int = 0
	while k < ps.size() and ps[k] >= pos:
		k += 1
	if k > 0 and ps[k - 1] - pos < min_gap:
		return false
	if k < ps.size() and pos - ps[k] < min_gap:
		return false
	var it: PackedInt32Array = items[s]
	var gp: PackedInt32Array = gaps[s]
	it.insert(k, code)
	gp.insert(k, length - pos if k == 0 else ps[k - 1] - pos - min_gap)
	if k + 1 < gp.size():
		gp[k + 1] = pos - ps[k] - min_gap
	if k == gp.size() - 1:
		tail[s] = pos
	_recompute_act(s)
	wake(s)
	return true


## Setzt die Teile neu: [param codes] und [param pos] (E vom Anfang) Kopf zuerst, absteigend
## sortiert. Der Mindestabstand wird erzwungen (Teile rutschen Richtung Anfang), was nicht mehr
## passt, geht verloren. Gibt die Zahl der übernommenen Teile zurück.
func load_items(s: int, codes: PackedInt32Array, pos: PackedInt32Array) -> int:
	var it: PackedInt32Array = PackedInt32Array()
	var gp: PackedInt32Array = PackedInt32Array()
	var length: int = len_u[s]
	var last: int = length
	for i: int in codes.size():
		var p: int = mini(pos[i], length)
		if i > 0:
			p = mini(p, last - min_gap)
		if p < 0:
			break
		gp.append(length - p if i == 0 else last - p - min_gap)
		it.append(codes[i])
		last = p
	items[s] = it
	gaps[s] = gp
	tail[s] = last if not it.is_empty() else length
	_recompute_act(s)
	wake(s)
	return it.size()


## Lädt Teile und Lücken aus einem Spielstand; false (Segment bleibt leer) bei ungültigen Werten.
func load_row(s: int, codes: Array, gap_list: Array) -> bool:
	items[s] = PackedInt32Array()
	gaps[s] = PackedInt32Array()
	tail[s] = len_u[s]
	act[s] = 0
	if codes.size() != gap_list.size():
		return false
	var it: PackedInt32Array = PackedInt32Array()
	var gp: PackedInt32Array = PackedInt32Array()
	var used: int = 0
	for i: int in codes.size():
		var c: int = FactoryMap.as_int(codes[i])
		var g: int = FactoryMap.as_int(gap_list[i])
		if c < 0 or g < 0:
			return false
		used += g if i == 0 else g + min_gap
		it.append(c)
		gp.append(g)
	if used > len_u[s]:
		return false
	items[s] = it
	gaps[s] = gp
	tail[s] = len_u[s] - used
	_recompute_act(s)
	wake(s)
	return true


## Spielstand-Zeile `[id, länge, [codes], [lücken]]`.
func row(s: int) -> Array:
	return [seg_id[s], len_u[s], Array(items[s]), Array(gaps[s])]


func _recompute_act(s: int) -> void:
	var gp: PackedInt32Array = gaps[s]
	var a: int = 1
	while a < gp.size() and gp[a] == 0:
		a += 1
	act[s] = a if not gp.is_empty() else 0


## Ein Takt für alle wachen Segmente.
func step() -> void:
	var cur: PackedInt32Array = _awake_list
	var nxt: PackedInt32Array = _spare
	nxt.clear()
	for s: int in cur:
		var gp: PackedInt32Array = gaps[s]
		var n: int = gp.size()
		if n == 0:
			awake[s] = 0
			continue
		var v: int = speed[s]
		var g0: int = gp[0]
		if g0 > v:
			g0 -= v
			gp[0] = g0
			var tl: int = tail[s] + v
			tail[s] = tl
			nxt.append(s)
			if g0 <= v and seg_dst[s] >= 0:
				node_work[seg_dst[s]] = 1
			if tl >= min_gap:
				var src: int = seg_src[s]
				if src >= 0 and node_want[src] == 1:
					node_want[src] = 0
					node_work[src] = 1
			continue
		# Kopf kommt an: Rest-Bewegung wandert über die Lücken nach hinten.
		var c: int = g0
		gp[0] = 0
		var i: int = act[s]
		while true:
			if i >= n:
				tail[s] += c
				act[s] = n
				break
			var g: int = gp[i] + c
			if g >= v:
				g -= v
				gp[i] = g
				tail[s] += v
				if g == 0:
					i += 1
					while i < n and gp[i] == 0:
						i += 1
				act[s] = i
				break
			c = g
			gp[i] = 0
			i += 1
			while i < n and gp[i] == 0:
				i += 1
		if act[s] < n:
			nxt.append(s)
		else:
			awake[s] = 0
		if seg_dst[s] >= 0:
			node_work[seg_dst[s]] = 1
		if tail[s] >= min_gap:
			var src2: int = seg_src[s]
			if src2 >= 0 and node_want[src2] == 1:
				node_want[src2] = 0
				node_work[src2] = 1
	_spare = cur
	_awake_list = nxt
