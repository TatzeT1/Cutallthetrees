class_name LogPiles
extends RefCounted
## Holzlogistik (M5.8 Teil B2, `docs/FORTSCHRITT.md` 6.1-6.4): Rückstand der Crews, Hand-Polter,
## Abholer-Kapazität, Notabholung (Subunternehmer) und Front-Polter. Reine Logik ohne Nodes.
##
## Zustand: Rückstand `B` (Stämme) mit Wert `V` (Statistik-Bäume) aus der Crew-Fällung; dazu
## Hand-Polter mit den Stamm-Codes ([HandLogs.code]). Der Wert eines Hand-Stamms entsteht wie bei
## [HandLogs] erst bei der Abrechnung (Abweichung von 6.4: Codes statt Stämme + Wert).
## Geld kommt hier nie vor: der Aufrufer multipliziert mit dem Preis je Baum.

## Art eines Hand-Polters.
const ART_HAND: String = "hand"
const ART_PLANTATION: String = "plantation"
## Feste Zahl der Bisektionsschritte in [method boundary].
const BISECT_STEPS: int = 40
## Schrittweite der Gipfelsuche in [method boundary], relativ zum Horizont.
const PEAK_EPS: float = 1.0e-6

## Rückstand der Crews (Stämme) und sein Wert (Statistik-Bäume).
var backlog_st: float = 0.0
var backlog_value: float = 0.0
## Zähler: von Abholern gelieferte Stämme, Wert der Notabholungen (Statistik-Bäume, ×rush_factor).
var delivered_st: float = 0.0
var subcontracted_value: float = 0.0
## Angeheuerte Abholer (Art-ID -> Anzahl).
var crews: Dictionary = {}
## Hand-Polter: `[id:int, x_cm:int, z_cm:int, art:String, codes:Array[int], takt:int]`.
var hand_piles: Array = []
var next_id: int = 1
## Bruchteil eines Hand-Stamms, der vom letzten Schritt übrig blieb (Abholer holen ganze Stämme).
var hand_carry: float = 0.0


## Ergebnis eines [method advance]-Schritts (Statistik-Bäume, kein Geld).
class Step:
	extends RefCounted
	## Abgeholte Stämme (Front + Hand).
	var delivered_st: float = 0.0
	## Wert des abgeholten Front-Anteils (Statistik-Bäume).
	var delivered_value: float = 0.0
	## Abgeholte Hand-Stämme (Codes); den Wert berechnet der Aufrufer ([HandLogs.value]).
	var hand_codes_delivered: Array[int] = []
	## Wert der Notabholung, schon mit `rush_factor` multipliziert (Statistik-Bäume).
	var rush_value: float = 0.0


## Kapazität der Abholer in Stämmen/s bei einer einzigen Entfernung [param d_m] (m):
## Σ `load / (2 d / speed + handle)` · Anzahl · [param mult]. Jede Einheit läuft für ihre
## Stämme den vollen Weg (kein Pauschalwert mehr). INF-[param mult] mit Abholern ergibt INF.
static func capacity(
	h: DefsProgress.HaulersDef, crews_in: Dictionary, mult: float, d_m: float = 0.0
) -> float:
	var sum: float = 0.0
	for k: DefsProgress.HaulerKind in h.kinds:
		var n: int = crews_in.get(k.id, 0) as int
		if n > 0:
			sum += k.rate_at(d_m) * float(n)
	if sum <= 0.0 or mult <= 0.0:
		return 0.0
	return sum * mult


## Kapazität bei zwei Zielen: Front-Rückstand ([param d_front] m) und Hand-Polter ([param d_hand]
## m). [param front_share] = Anteil der Front-Stämme am Gesamtbestand (0..1); die Abholer holen
## anteilig zum Bestand, jeder Stamm kostet die Zeit seines Wegs. Die Leistung je Einheit ist
## also `1 / (s · t_front + (1 − s) · t_hand)` (Stämme/s, gemischte Zeit je Stamm). Mit
## `front_share = 1` gleich [method capacity] bei `d_front`.
static func capacity_mixed(
	h: DefsProgress.HaulersDef,
	crews_in: Dictionary,
	mult: float,
	d_front: float,
	d_hand: float,
	front_share: float
) -> float:
	var s: float = clampf(front_share, 0.0, 1.0)
	var sum: float = 0.0
	for k: DefsProgress.HaulerKind in h.kinds:
		var n: int = crews_in.get(k.id, 0) as int
		if n > 0:
			var t: float = s * k.log_time(d_front) + (1.0 - s) * k.log_time(d_hand)
			sum += float(n) / t
	if sum <= 0.0 or mult <= 0.0:
		return 0.0
	return sum * mult


## Stamm-gewichtete mittlere Entfernung (m) der Hand-Polter zum Händler [param trader_m]
## (Weltmeter x, z); 0 ohne Hand-Stämme.
func hand_distance(trader_m: Vector2) -> float:
	var total: int = 0
	var sum: float = 0.0
	for p: Array in hand_piles:
		var n: int = (p[4] as Array).size()
		if n <= 0:
			continue
		var dx: float = float(p[1] as int) / HandLogs.CM - trader_m.x
		var dz: float = float(p[2] as int) / HandLogs.CM - trader_m.y
		sum += float(n) * sqrt(dx * dx + dz * dz)
		total += n
	return sum / float(total) if total > 0 else 0.0


## Anzahl der Stämme in allen Hand-Poltern.
func hand_count() -> int:
	var n: int = 0
	for p: Array in hand_piles:
		n += (p[4] as Array).size()
	return n


## Ein Schritt der Länge [param dt] mit konstanten Raten: Die Produktion `q_st` (Stämme, Wert
## `v_stat`) kommt über den Schritt gleichverteilt dazu, Abholer nehmen
## `min(cap_sts · dt, verfügbar)`, anteilig zum Bestand von Front-Rückstand und Hand-Poltern.
## Danach geht alles über `rush_after_s (yard: rush_after_yard_s) × prod_sts` im Rückstand sofort
## zu `rush_factor` des Werts an den Subunternehmer. Mit `cap_sts = INF` ist der Rückstand danach 0
## und `delivered_value` bitgleich `backlog_value + v_stat`.
func advance(
	h: DefsProgress.HaulersDef,
	q_st: float,
	v_stat: float,
	cap_sts: float,
	dt: float,
	prod_sts: float,
	yard: bool
) -> Step:
	var s: Step = Step.new()
	var b: float = backlog_st + maxf(q_st, 0.0)
	var v: float = backlog_value + maxf(v_stat, 0.0)
	var hand_n: int = hand_count()
	var budget: float = 0.0
	if dt > 0.0 and cap_sts > 0.0:
		budget = INF if is_inf(cap_sts) else cap_sts * dt
	var total: float = b + float(hand_n)
	var front_f: float = 0.0
	var take_n: int = 0
	if budget > 0.0 and total > 0.0:
		if budget >= total:
			front_f = b
			take_n = hand_n
			hand_carry = 0.0
		else:
			var hand_f: float = budget * float(hand_n) / total
			front_f = minf(budget - hand_f, b)
			var acc: float = hand_carry + hand_f
			take_n = mini(floori(acc), hand_n)
			hand_carry = acc - float(take_n) if hand_n > take_n else 0.0
	# Front-Anteil: Wert anteilig, bei vollständiger Abholung exakt V.
	var dv: float = 0.0
	if front_f > 0.0:
		if front_f >= b:
			dv = v
			b = 0.0
			v = 0.0
		else:
			dv = front_f * v / b
			b -= front_f
			v = maxf(v - dv, 0.0)
	# Notabholung.
	var limit: float = (h.rush_after_yard_s if yard else h.rush_after_s) * maxf(prod_sts, 0.0)
	if b > limit and b > 0.0:
		var ex: float = b - limit
		var rv: float = minf(ex * v / b, v)
		s.rush_value = rv * h.rush_factor
		b = limit
		v = maxf(v - rv, 0.0)
	backlog_st = b
	backlog_value = v
	if take_n > 0:
		s.hand_codes_delivered = _take_hand_oldest(take_n)
	s.delivered_st = front_f + float(s.hand_codes_delivered.size())
	s.delivered_value = dv
	delivered_st += s.delivered_st
	subcontracted_value += s.rush_value
	return s


## Erster Zeitpunkt in [0, horizon], an dem `B(t) = b0 + q_at(t) − cap_sts · t` auf 0 fällt
## (nur wenn `b0 > 0`) oder [param limit_st] erreicht; INF wenn keiner eintritt. `q_at` ist die
## kumulierte Produktion (konkav, Callable `(t: float) -> float`). Je Suche genau 40
## Bisektionsschritte, deterministisch.
static func boundary(
	_h: DefsProgress.HaulersDef,
	b0: float,
	q_at: Callable,
	cap_sts: float,
	limit_st: float,
	horizon: float
) -> float:
	if horizon <= 0.0 or is_nan(horizon):
		return INF
	if b0 >= limit_st:
		return 0.0
	var best: float = INF
	# Nullstelle: f(0) > 0 und f konkav, also ist {f <= 0} ein Endstück (monoton).
	if b0 > 0.0 and _f(b0, q_at, cap_sts, horizon) <= 0.0:
		best = _bisect_first(b0, q_at, cap_sts, 0.0, horizon, 0.0, false)
	var hi: float = minf(horizon, best)
	# Grenze: {f >= limit} ist ein Intervall; Gipfel suchen, dann den Anstieg bisektieren.
	if not is_inf(limit_st):
		var peak: float = _peak(b0, q_at, cap_sts, hi)
		if _f(b0, q_at, cap_sts, peak) >= limit_st:
			best = minf(best, _bisect_first(b0, q_at, cap_sts, 0.0, peak, limit_st, true))
	return best


static func _f(b0: float, q_at: Callable, cap_sts: float, t: float) -> float:
	var q: float = q_at.call(t) as float
	if is_inf(cap_sts):
		return -INF if t > 0.0 else b0 + q
	return b0 + q - cap_sts * t


## Kleinstes t in (lo, hi] mit f(t) >= level (up) bzw. f(t) <= level (sonst); 40 feste Schritte.
static func _bisect_first(
	b0: float, q_at: Callable, cap_sts: float, lo_in: float, hi_in: float, level: float, up: bool
) -> float:
	var lo: float = lo_in
	var hi: float = hi_in
	for _i: int in BISECT_STEPS:
		var mid: float = 0.5 * (lo + hi)
		var fv: float = _f(b0, q_at, cap_sts, mid)
		var hit: bool = fv >= level if up else fv <= level
		if hit:
			hi = mid
		else:
			lo = mid
	return hi


## Stelle des Maximums der konkaven f in [0, hi] (40 Schritte auf dem Vorzeichen der Steigung).
static func _peak(b0: float, q_at: Callable, cap_sts: float, hi_in: float) -> float:
	var lo: float = 0.0
	var hi: float = hi_in
	var eps: float = maxf(hi_in * PEAK_EPS, 1.0e-12)
	for _i: int in BISECT_STEPS:
		var mid: float = 0.5 * (lo + hi)
		var rising: bool = (
			_f(b0, q_at, cap_sts, minf(mid + eps, hi_in)) > _f(b0, q_at, cap_sts, mid)
		)
		if rising:
			lo = mid
		else:
			hi = mid
	return hi


## Front-Polter als Funktion von (C, B): Plätze alle `front_pile_every` Ä, der Rückstand füllt
## die jüngsten Plätze rückwärts mit je `pile_size` Stämmen, höchstens `max_piles` Einträge.
## Index 0 = jüngster Platz.
static func front_piles(h: DefsProgress.HaulersDef, c_front: float, b: float) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	if b <= 0.0 or h.front_pile_every <= 0.0 or h.pile_size <= 0:
		return out
	var newest: int = maxi(floori(c_front / h.front_pile_every), 0)
	var rest: int = ceili(b)
	var place: int = newest
	while rest > 0 and place >= 0 and out.size() < h.max_piles:
		var n: int = mini(rest, h.pile_size)
		out.append(n)
		rest -= n
		place -= 1
	return out


## Legt einen Stamm in den nächsten Polter derselben Art im Umkreis `skid_radius` (m) mit
## weniger als `pile_size` Stämmen, sonst in einen neuen. Gibt es schon `max_piles`, wird in den
## nächstgelegenen Polter zusammengelegt. Rückgabe: Polter-ID.
func add_hand_log(
	code: int, x_cm: int, z_cm: int, art: String, takt: int, h: DefsProgress.HaulersDef
) -> int:
	var radius_cm: float = h.skid_radius * HandLogs.CM
	var best: int = -1
	var best_d: float = radius_cm * radius_cm
	for i: int in hand_piles.size():
		var p: Array = hand_piles[i]
		if p[3] != art or (p[4] as Array).size() >= h.pile_size:
			continue
		var d: float = _dist2(p, x_cm, z_cm)
		if d <= best_d and (best < 0 or d < best_d):
			best = i
			best_d = d
	if best < 0 and hand_piles.size() >= h.max_piles:
		best = _nearest(x_cm, z_cm)
	if best >= 0:
		var p: Array = hand_piles[best]
		(p[4] as Array).append(code)
		return p[0] as int
	var codes: Array[int] = [code]
	var id: int = next_id
	next_id += 1
	hand_piles.append([id, x_cm, z_cm, art, codes, takt])
	return id


## Nimmt bis zu [param n] Stämme von oben (zuletzt abgelegt) aus Polter [param pile_id]; ein
## leerer Polter verschwindet. Unbekannte ID: leere Liste.
func take(pile_id: int, n: int) -> Array[int]:
	var out: Array[int] = []
	for i: int in hand_piles.size():
		var p: Array = hand_piles[i]
		if (p[0] as int) != pile_id:
			continue
		var codes: Array = p[4]
		while out.size() < n and not codes.is_empty():
			out.append(codes.pop_back() as int)
		if codes.is_empty():
			hand_piles.remove_at(i)
		break
	return out


## Legt einen Stamm (z. B. von der Trage) als Hand-Polter-Stamm ab (Art `hand`).
func put(code: int, x_cm: int, z_cm: int, takt: int, h: DefsProgress.HaulersDef) -> void:
	add_hand_log(code, x_cm, z_cm, ART_HAND, takt, h)


func to_dict() -> Dictionary:
	var piles: Array = []
	for p: Array in hand_piles:
		piles.append(
			[
				p[0] as int,
				p[1] as int,
				p[2] as int,
				p[3] as String,
				(p[4] as Array).duplicate(),
				p[5] as int
			]
		)
	var cr: Dictionary = {}
	for k: Variant in crews:
		cr[k as String] = (crews[k] as int)
	return {
		"backlog_st": float(backlog_st),
		"backlog_value": float(backlog_value),
		"delivered_st": float(delivered_st),
		"subcontracted_value": float(subcontracted_value),
		"hand_carry": float(hand_carry),
		"crews": cr,
		"hand_piles": piles,
		"next_id": next_id,
	}


static func from_dict(d: Dictionary) -> LogPiles:
	var s: LogPiles = LogPiles.new()
	s.backlog_st = (d.get("backlog_st", 0.0) as float)
	s.backlog_value = (d.get("backlog_value", 0.0) as float)
	s.delivered_st = (d.get("delivered_st", 0.0) as float)
	s.subcontracted_value = (d.get("subcontracted_value", 0.0) as float)
	s.hand_carry = (d.get("hand_carry", 0.0) as float)
	s.next_id = (d.get("next_id", 1) as int)
	var cr: Variant = d.get("crews", {})
	if cr is Dictionary:
		for k: Variant in cr as Dictionary:
			s.crews[k as String] = ((cr as Dictionary)[k] as int)
	var piles: Variant = d.get("hand_piles", [])
	if piles is Array:
		for e: Variant in piles as Array:
			if not (e is Array) or (e as Array).size() < 6:
				continue
			var ea: Array = e
			var codes: Array[int] = []
			if ea[4] is Array:
				for c: Variant in ea[4] as Array:
					codes.append(c as int)
			s.hand_piles.append(
				[ea[0] as int, ea[1] as int, ea[2] as int, ea[3] as String, codes, ea[5] as int]
			)
	return s


static func _dist2(p: Array, x_cm: int, z_cm: int) -> float:
	var dx: float = float((p[1] as int) - x_cm)
	var dz: float = float((p[2] as int) - z_cm)
	return dx * dx + dz * dz


func _nearest(x_cm: int, z_cm: int) -> int:
	var best: int = 0
	var best_d: float = INF
	for i: int in hand_piles.size():
		var d: float = _dist2(hand_piles[i] as Array, x_cm, z_cm)
		if d < best_d:
			best_d = d
			best = i
	return best


## Holt [param n] Hand-Stämme anteilig zum Bestand je Polter (nach ID), jeweils die ältesten.
func _take_hand_oldest(n: int) -> Array[int]:
	var out: Array[int] = []
	var total: int = hand_count()
	if n <= 0 or total <= 0:
		return out
	var want: int = mini(n, total)
	var order: Array = hand_piles.duplicate()
	order.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as int) < (b[0] as int))
	var quota: Array[int] = []
	var given: int = 0
	for p: Array in order:
		var q: int = floori(float(want * (p[4] as Array).size()) / float(total))
		quota.append(q)
		given += q
	var i: int = 0
	while given < want:
		var cnt: int = ((order[i] as Array)[4] as Array).size()
		if quota[i] < cnt:
			quota[i] += 1
			given += 1
		i = (i + 1) % order.size()
	for j: int in order.size():
		var codes: Array = (order[j] as Array)[4]
		for _k: int in quota[j]:
			out.append(codes[0] as int)
			codes.remove_at(0)
	var keep: Array = []
	for p: Array in hand_piles:
		if not (p[4] as Array).is_empty():
			keep.append(p)
	hand_piles = keep
	return out
