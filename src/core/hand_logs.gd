class_name HandLogs
extends RefCounted
## Handholz (M5.7 Holzwirtschaft Teil 2, M5.8 B2 `docs/FORTSCHRITT.md` 6): Stamm-Codes, Trage und
## Pick-up-Pritsche je Spieler und der Verkauf beim Händler. Reine Logik ohne Nodes,
## deterministisch (Positionen in ganzen Zentimetern).
##
## Jeder von Hand oder vom Fahrzeug gefällte Weltbaum (ohne Schneise) wird ein Stamm im
## Hand-Polter ([LogPiles.add_hand_log]); die Abholer holen ihn dort ab (Simulationskern). Die
## frühere Welt-Liste [member world] gibt es nur noch beim Laden alter Spielstände (v6), die
## Migration ([MigrationB2]) macht daraus Polter. Ein Stamm ist ein Code aus Baumklasse und
## „bezahlt“-Bit ([method code]; das Bit setzt nichts mehr, es bleibt für alte Stände). Sein Wert
## entsteht erst bei der Abrechnung: `Gewicht × Edelholz-Faktor × N × Preis je Baum` mal einem
## Faktor; beim Händler `hand_delivery_mult` (1,25) mal [member HaulMods.trader_mult].
##
## Trage und Pritsche stehen je Spieler im [PlayerState] ([member PlayerState.logs],
## [member PlayerState.truck_logs]).

## Zentimeter je Meter (Positionen im Spielstand und im Digest sind ganze Zentimeter).
const CM: float = 100.0
## Code eines Stamms: Baumklasse in den unteren Bits, [constant PAID_BIT] = schon bezahlt.
const PAID_BIT: int = 256
const CLS_MASK: int = 255
## Plantagenstamm (M5.8 B2): Bits 9–20 = Wertfaktor in Tausendsteln (0 = Faktor 1, sonst
## 1..[constant SCALE_MAX]); er skaliert den Stammwert ([method value]).
const SCALE_SHIFT: int = 9
const SCALE_MAX: int = 4095
const SCALE_MASK: int = SCALE_MAX << SCALE_SHIFT
const CODE_LIMIT: int = (SCALE_MAX + 1) << SCALE_SHIFT
## Großzügigkeit beim Aufnehmen und Abgeben (m): ein Takt Verzug der Körpermeldung.
const SLACK_M: float = 0.5
## Orte für `hand_drop` (Ablegen auf den Boden ist der Befehl `pile_put`).
const WHERE_TRADER: String = "trader"
const WHERE_TRUCK: String = "truck"
const WHERES: PackedStringArray = [WHERE_TRADER, WHERE_TRUCK]
## Gründe für Ablehnungen ([CommandResult.reason]).
const NOTHING: String = "nothing_to_do"
const TOO_FAR: String = "out_of_range"
const NO_TRUCK: String = "no_truck"

## Nur noch zum Laden alter Stände (v6) und für die Migration; leer im laufenden Spiel.
var world: Array[Log] = []
## Zähler (Statistik, Simulator-Spalte `hand_delivered`): beim Händler abgegeben; `collected` und
## `overflow` stammen aus alten Ständen; Erlöse aus Handholz insgesamt ($).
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
	## Waren der Trage (nur bei der Vorschau; [member count] und [member money] gelten für Stämme).
	var goods: int = 0
	var goods_money: float = 0.0


## Code eines Stamms der Klasse [param cls] ([param paid] = Schlag hat schon gezahlt).
static func code(cls: int, paid: bool) -> int:
	return clampi(cls, 0, CLS_MASK) | (PAID_BIT if paid else 0)


## Code eines Plantagenstamms: Klasse [param cls], Wertfaktor [param factor] (auf Tausendstel
## gerundet, 0,001..4,095; 1,0 = ohne Skalierung).
static func code_scaled(cls: int, factor: float) -> int:
	var milli: int = clampi(roundi(factor * 1000.0), 1, SCALE_MAX)
	return code(cls, false) | ((0 if milli == 1000 else milli) << SCALE_SHIFT)


static func cls_of(c: int) -> int:
	return c & CLS_MASK


## Wertfaktor des Codes (1,0 bei normalen Stämmen).
static func scale_of(c: int) -> float:
	var milli: int = (c & SCALE_MASK) >> SCALE_SHIFT
	return 1.0 if milli == 0 else milli / 1000.0


static func is_paid(c: int) -> bool:
	return (c & PAID_BIT) != 0


## Wert eines Stamms mit Code [param c] bei [param unit] $ je Ä-Stamm (N × Preis je Baum) und
## Faktor [param mult]; ein bezahlter Stamm bringt nur den Teil über 1.
static func value(conc: Concession, c: int, unit: float, mult: float) -> float:
	var m: float = maxf(mult - 1.0, 0.0) if is_paid(c) else mult
	var cls: int = cls_of(c)
	return conc.weight(cls) * conc.price_factor(cls) * unit * m * scale_of(c)


## Summe der Werte aller Codes in [param codes] (z. B. Inhalt der Trage für die Anzeige).
static func value_of(conc: Concession, codes: PackedInt32Array, unit: float, mult: float) -> float:
	var v: float = 0.0
	for c: int in codes:
		v += value(conc, c, unit, mult)
	return v


## Verkauf beim Händler: Erlös für [param codes] mit dem Händler-Faktor; zählt mit.
func sell(
	defs: Defs, conc: Concession, codes: PackedInt32Array, unit: float, trader_mult: float = 1.0
) -> Payout:
	var p: Payout = Payout.new()
	p.count = codes.size()
	p.money = value_of(conc, codes, unit, defs.hand_logs.hand_delivery_mult * trader_mult)
	delivered += p.count
	earned += p.money
	return p


## Klassen außerhalb der Spieldaten werden auf die letzte Klasse begrenzt (tolerantes Laden).
func sanitize(classes: int) -> void:
	var top: int = maxi(classes - 1, 0)
	for l: Log in world:
		if cls_of(l.code) > top:
			l.code = (l.code & ~CLS_MASK) | top


## Codes [param codes] mit Klassen höchstens [param classes] − 1 (wie [method sanitize]).
static func sanitize_codes(codes: PackedInt32Array, classes: int) -> PackedInt32Array:
	var top: int = maxi(classes - 1, 0)
	var out: PackedInt32Array = []
	for c: int in codes:
		out.append((c & ~CLS_MASK) | mini(cls_of(c), top))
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
		if not is_finite(f) or f < 0.0 or f >= CODE_LIMIT:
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


## Weltmeter in ganze Zentimeter (begrenzt auf die Weltgrenze).
static func to_cm(m: float) -> int:
	return _cm_int(m * CM)


static func _cm_int(c: float) -> int:
	var lim: float = GameState.MAX_COORD * CM
	return int(roundf(clampf(c, -lim, lim))) if is_finite(c) else 0
