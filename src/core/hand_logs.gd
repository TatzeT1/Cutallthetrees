class_name HandLogs
extends RefCounted
## Handholz (M5.7 Holzwirtschaft Teil 2, `docs/HOLZWIRTSCHAFT.md` 7.3, 9.3): liegende Stämme in
## der Welt, Trage und Pick-up-Pritsche je Spieler, Abgabe beim Händler, Überlauf an den
## Subunternehmer und der Abholservice. Reine Logik ohne Nodes, deterministisch (Positionen in
## ganzen Zentimetern, Fälligkeit in Simulations-Takten).
##
## Jeder von Hand gefällte Weltbaum (ohne Schneise) hinterlässt einen Stamm am Stumpf. Ein Stamm
## ist ein Code aus Baumklasse und „bezahlt“-Bit ([method code]); sein Wert entsteht erst bei der
## Abrechnung: `Gewicht × Edelholz-Faktor × N × Preis je Baum` (Konzernstatistik und Preis zum
## Zeitpunkt der Abrechnung, [method value]) mal einem Faktor:
## - beim Händler `hand_delivery_mult` (1,25); ein schon bezahlter Stamm (gefällt mit
##   Abholservice, der Schlag hat gezahlt) bringt nur den Aufschlag (0,25),
## - durch den Abholservice ×1 (bezahlte Stämme: nichts, sie werden nur weggeräumt),
## - als Überlauf über `world_cap` ohne Abholservice `overflow_price_factor` (0,5), mit
##   Abholservice ×1. Kein Stamm geht ohne Gutschrift verloren.
##
## Die Welt-Liste gehört dem Konzern (Topf Konzern/Welt), Trage und Pritsche stehen je Spieler im
## [PlayerState] ([member PlayerState.logs], [member PlayerState.truck_logs]).

## Zentimeter je Meter (Positionen im Spielstand und im Digest sind ganze Zentimeter).
const CM: float = 100.0
## Code eines Stamms: Baumklasse in den unteren Bits, [constant PAID_BIT] = schon bezahlt.
const PAID_BIT: int = 256
const CLS_MASK: int = 255
## Großzügigkeit beim Aufnehmen und Abgeben (m): ein Takt Verzug der Körpermeldung.
const SLACK_M: float = 0.5
## Abstand der abgelegten Stämme vom Ablageort (m) und Drehung je Stamm (goldener Winkel).
const DROP_RING_M: float = 0.7
const GOLDEN_ANGLE: float = 2.399963229728653
## Orte für `hand_drop`.
const WHERE_TRADER: String = "trader"
const WHERE_GROUND: String = "ground"
const WHERE_TRUCK: String = "truck"
const WHERES: PackedStringArray = [WHERE_TRADER, WHERE_GROUND, WHERE_TRUCK]
## Gründe für Ablehnungen ([CommandResult.reason]).
const NOTHING: String = "nothing_to_do"
const TOO_FAR: String = "out_of_range"
const NO_TRUCK: String = "no_truck"

## Liegende Stämme (Reihenfolge = Entstehung; bestimmt Aufnahme bei gleichem Abstand).
var world: Array[Log] = []
## Zähler (Statistik, Simulator-Spalte `hand_delivered`): beim Händler abgegeben, vom
## Abholservice geholt, an den Subunternehmer gegangen; Erlöse aus Handholz insgesamt ($).
var delivered: int = 0
var collected: int = 0
var overflow: int = 0
var earned: float = 0.0


## Ein liegender Stamm: Ort (cm), Code ([method code]), Takt, zu dem der Abholservice ihn holt
## (0 = noch nicht eingeplant).
class Log:
	extends RefCounted
	var x_cm: int = 0
	var z_cm: int = 0
	var code: int = 0
	var due: int = 0

	func pos() -> Vector2:
		return Vector2(x_cm / CM, z_cm / CM)

	func to_array() -> Array:
		return [x_cm, z_cm, HandLogs.cls_of(code), 1 if HandLogs.is_paid(code) else 0, due]


## Ergebnis einer Abrechnung: Stämme und Erlös.
class Payout:
	extends RefCounted
	var count: int = 0
	var money: float = 0.0


## Code eines Stamms der Klasse [param cls] ([param paid] = Schlag hat schon gezahlt).
static func code(cls: int, paid: bool) -> int:
	return clampi(cls, 0, CLS_MASK) | (PAID_BIT if paid else 0)


static func cls_of(c: int) -> int:
	return c & CLS_MASK


static func is_paid(c: int) -> bool:
	return (c & PAID_BIT) != 0


## Wert eines Stamms mit Code [param c] bei [param unit] $ je Ä-Stamm (N × Preis je Baum) und
## Faktor [param mult]; ein bezahlter Stamm bringt nur den Teil über 1.
static func value(conc: Concession, c: int, unit: float, mult: float) -> float:
	var m: float = maxf(mult - 1.0, 0.0) if is_paid(c) else mult
	var cls: int = cls_of(c)
	return conc.weight(cls) * conc.price_factor(cls) * unit * m


## Summe der Werte aller Codes in [param codes] (z. B. Inhalt der Trage für die Anzeige).
static func value_of(conc: Concession, codes: PackedInt32Array, unit: float, mult: float) -> float:
	var v: float = 0.0
	for c: int in codes:
		v += value(conc, c, unit, mult)
	return v


## Takte, die ein Stamm mit Abholservice liegen bleibt.
static func linger_ticks(defs: Defs) -> int:
	return maxi(ceili(defs.hand_logs.service_linger_s / Simulation.TICK_DT - 1e-9), 1)


## Legt einen Stamm am Weltort (x, z) ab. Ist die Welt voll ([member DefsFactory.HandLogsDef.
## world_cap]), geht er an den Subunternehmer: Gutschrift (Rückgabe) mit dem Überlauf-Faktor,
## mit Abholservice voll; ein schon bezahlter Stamm bringt dann nichts mehr. Mit Abholservice
## und bekanntem Takt [param tick] ist der Stamm gleich eingeplant ([method linger_ticks]).
func place(
	defs: Defs,
	conc: Concession,
	x: float,
	z: float,
	c: int,
	unit: float,
	service: bool,
	tick: int = -1
) -> float:
	var h: DefsFactory.HandLogsDef = defs.hand_logs
	if world.size() < h.world_cap:
		var l: Log = Log.new()
		l.x_cm = _cm(x)
		l.z_cm = _cm(z)
		l.code = c
		if service and tick >= 0:
			l.due = tick + linger_ticks(defs)
		world.append(l)
		return 0.0
	overflow += 1
	var money: float = value(conc, c, unit, 1.0 if service else h.overflow_price_factor)
	if is_paid(c):
		money = 0.0
	earned += money
	return money


## Hebt die nächstgelegenen Stämme im Umkreis [param radius] um (x, z) auf, bis [param room]
## Plätze belegt sind. Gibt die Codes in Aufnahme-Reihenfolge zurück (nächster zuerst, bei
## gleichem Abstand der ältere). Mit [param reach_from] zählen nur Stämme, die höchstens
## [param reach] + Spielraum von diesem Punkt (dem Spieler) entfernt liegen.
func take_near(
	x: float,
	z: float,
	radius: float,
	room: int,
	reach_from: Vector2 = Vector2.INF,
	reach: float = 0.0
) -> PackedInt32Array:
	var out: PackedInt32Array = []
	if room <= 0 or world.is_empty():
		return out
	var at: Vector2 = Vector2(x, z)
	var r2: float = (radius + SLACK_M) * (radius + SLACK_M)
	var limit: bool = reach_from.is_finite()
	var reach2: float = (reach + SLACK_M) * (reach + SLACK_M)
	var near: Array[Vector2] = []  # (Abstand², Index)
	for i: int in world.size():
		var d2: float = world[i].pos().distance_squared_to(at)
		if limit and world[i].pos().distance_squared_to(reach_from) > reach2:
			continue
		if d2 <= r2:
			near.append(Vector2(d2, i))
	near.sort_custom(
		func(a: Vector2, b: Vector2) -> bool: return a.x < b.x if a.x != b.x else a.y < b.y
	)
	var taken: Dictionary[int, bool] = {}
	for e: Vector2 in near:
		if out.size() >= room:
			break
		var i: int = int(e.y)
		out.append(world[i].code)
		taken[i] = true
	if taken.is_empty():
		return out
	var kept: Array[Log] = []
	for i: int in world.size():
		if not taken.has(i):
			kept.append(world[i])
	world = kept
	return out


## Ort (Weltmeter) des Stamms, den [method take_near] mit (x, z) und [param radius] als nächsten
## nähme (für die Darstellung, z. B. Flug zur Trage); INF, wenn keiner in Reichweite liegt.
func nearest_pos(x: float, z: float, radius: float) -> Vector2:
	var at: Vector2 = Vector2(x, z)
	var r2: float = (radius + SLACK_M) * (radius + SLACK_M)
	var best: Vector2 = Vector2.INF
	var best_d: float = INF
	for l: Log in world:
		var d2: float = l.pos().distance_squared_to(at)
		if d2 <= r2 and d2 < best_d:
			best_d = d2
			best = l.pos()
	return best


## true, wenn im Umkreis [param radius] um (x, z) ein Stamm liegt (ohne Spielraum).
func has_near(x: float, z: float, radius: float) -> bool:
	var at: Vector2 = Vector2(x, z)
	for l: Log in world:
		if l.pos().distance_squared_to(at) <= radius * radius:
			return true
	return false


## Legt die Codes [param codes] rund um (x, z) ab (Überlauf wie [method place]). Gibt die
## Gutschrift des Überlaufs zurück.
func put_down(
	defs: Defs,
	conc: Concession,
	x: float,
	z: float,
	codes: PackedInt32Array,
	unit: float,
	service: bool,
	tick: int = -1
) -> float:
	var money: float = 0.0
	for i: int in codes.size():
		var a: float = i * GOLDEN_ANGLE
		var r: float = DROP_RING_M if codes.size() > 1 else 0.0
		var px: float = x + cos(a) * r
		money += place(defs, conc, px, z + sin(a) * r, codes[i], unit, service, tick)
	return money


## Verkauf beim Händler: Erlös für [param codes] mit dem Händler-Faktor; zählt mit.
func sell(defs: Defs, conc: Concession, codes: PackedInt32Array, unit: float) -> Payout:
	var p: Payout = Payout.new()
	p.count = codes.size()
	p.money = value_of(conc, codes, unit, defs.hand_logs.hand_delivery_mult)
	delivered += p.count
	earned += p.money
	return p


## Abholservice zum Takt [param tick]: plant neue Stämme ein (fällig nach [method linger_ticks])
## und holt die fälligen ab ([param everything]: alle, z. B. nach einer Offline-Pause). Unbezahlte
## Stämme bringen ×1, bezahlte nichts.
func collect_due(
	defs: Defs, conc: Concession, tick: int, unit: float, everything: bool = false
) -> Payout:
	var p: Payout = Payout.new()
	if world.is_empty():
		return p
	var linger: int = linger_ticks(defs)
	var kept: Array[Log] = []
	for l: Log in world:
		if l.due <= 0:
			l.due = tick + linger
		if everything or l.due <= tick:
			p.count += 1
			p.money += value(conc, l.code, unit, 1.0)
		else:
			kept.append(l)
	world = kept
	collected += p.count
	earned += p.money
	return p


## Takt, zu dem der nächste Stamm fällig ist (−1 = keiner eingeplant).
func next_due() -> int:
	var t: int = -1
	for l: Log in world:
		if l.due > 0 and (t < 0 or l.due < t):
			t = l.due
	return t


## Klassen außerhalb der Spieldaten werden auf die letzte Klasse begrenzt (tolerantes Laden).
func sanitize(classes: int) -> void:
	var top: int = maxi(classes - 1, 0)
	for l: Log in world:
		if cls_of(l.code) > top:
			l.code = code(top, is_paid(l.code))


## Codes [param codes] mit Klassen höchstens [param classes] − 1 (wie [method sanitize]).
static func sanitize_codes(codes: PackedInt32Array, classes: int) -> PackedInt32Array:
	var top: int = maxi(classes - 1, 0)
	var out: PackedInt32Array = []
	for c: int in codes:
		out.append(code(mini(cls_of(c), top), is_paid(c)))
	return out


func to_dict() -> Dictionary:
	var w: Array = []
	for l: Log in world:
		w.append(l.to_array())
	return {
		"delivered": delivered,
		"collected": collected,
		"overflow": overflow,
		"earned": earned,
		"world": w,
	}


## Liest [method to_dict] tolerant (auch die Teil-1-Form `[x, z, cls]` ohne Bit und Takt;
## kaputte Einträge fallen weg, höchstens [constant DefsFactory.MAX_LOG_CAP] Stämme).
static func from_dict(v: Variant) -> HandLogs:
	var h: HandLogs = HandLogs.new()
	if typeof(v) != TYPE_DICTIONARY:
		return h
	var d: Dictionary = v
	h.delivered = GameState._int(d, "delivered", 0)
	h.collected = GameState._int(d, "collected", 0)
	h.overflow = GameState._int(d, "overflow", 0)
	h.earned = GameState._num(d, "earned")
	var w: Variant = d.get("world", [])
	if typeof(w) != TYPE_ARRAY:
		return h
	for e: Variant in w as Array:
		if h.world.size() >= DefsFactory.MAX_LOG_CAP:
			break
		var n: PackedFloat64Array = HandFelled.numbers(e, 3)
		if n.is_empty():
			continue
		var a: Array = e
		var l: Log = Log.new()
		l.x_cm = _cm_int(n[0])
		l.z_cm = _cm_int(n[1])
		var paid: bool = a.size() > 3 and _flag(a[3])
		l.code = code(clampi(int(n[2]), 0, CLS_MASK), paid)
		if a.size() > 4 and (typeof(a[4]) == TYPE_INT or typeof(a[4]) == TYPE_FLOAT):
			var due: float = a[4]
			l.due = int(clampf(due, 0.0, 9.0e15)) if is_finite(due) else 0
		h.world.append(l)
	return h


## Codes einer Trage aus dem Spielstand (tolerant, höchstens [param limit]).
static func codes_from(v: Variant, limit: int) -> PackedInt32Array:
	var out: PackedInt32Array = []
	if typeof(v) != TYPE_ARRAY:
		return out
	for e: Variant in v as Array:
		if out.size() >= limit:
			break
		if typeof(e) != TYPE_INT and typeof(e) != TYPE_FLOAT:
			continue
		var f: float = e
		if not is_finite(f) or f < 0.0 or f >= 2.0 * PAID_BIT:
			continue
		out.append(int(f))
	return out


static func _flag(v: Variant) -> bool:
	if typeof(v) == TYPE_BOOL:
		return v
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		var f: float = v
		return is_finite(f) and f != 0.0
	return false


static func _cm(m: float) -> int:
	return _cm_int(m * CM)


static func _cm_int(c: float) -> int:
	var lim: float = GameState.MAX_COORD * CM
	return int(roundf(clampf(c, -lim, lim))) if is_finite(c) else 0
