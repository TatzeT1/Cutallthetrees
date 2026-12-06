class_name IncidentState
extends RefCounted
## Zustand des Gegenwinds (M6 Teil 2, `docs/FORTSCHRITT.md` 18.5, `docs/HOLZWIRTSCHAFT.md` 17.4,
## `docs/MULTIPLAYER.md` R5): offene Störungen, Würfel-Takt, geseedeter Zufallsgenerator mit seinem
## Zustand und die Verlust-Zähler des Balancing-Asserts G16. Nur Ganzzahlen (Takte, Zentimeter,
## Promille), alles im Spielstand (Block `incidents`, JSON) und im Zustands-Hash. Fortgeschrieben
## wird er von [Incidents] im 10-Hz-Takt, nur live und nur, solange ein Werk läuft.
## Reine Logik ohne Nodes. Fehlt der Block (kein Werk, nie eine Störung), gelten die Startwerte:
## eine Migration ist nicht nötig, Digest und Spielstandversion bleiben unverändert.

const DEFAULT_SEED: int = 20261204
## Grenzen beim Lesen (Spielstandgröße, kaputte Dateien).
const MAX_LIST: int = 32
const MAX_TICKS: int = 100_000_000
const MAX_CM: int = 100_000_000
const MAX_COUNT: int = 1_000_000_000

## Takte bis zum nächsten Würfeln (−1 = noch nicht gestartet).
var timer: int = -1
var next_id: int = 1
## Letzte verarbeitete Blitznummer ([member SkyState.strike_seq]) und ihre Gewitter-Würfe.
var strike_seen: int = -1
## Offene Störungen in ID-Reihenfolge.
var list: Array[Incident] = []
## Verlust-Zähler (Assert G16): Promille-Takte gebundener Werks-Leistung und beobachtete Takte.
var lost_pt: int = 0
var exposed: int = 0
## Je Art: begonnen, verhindert (Personal), behoben (Spieler bzw. Personal), ausgelaufen.
var started: Dictionary[String, int] = {}
var prevented: Dictionary[String, int] = {}
var cleared: Dictionary[String, int] = {}
var expired: Dictionary[String, int] = {}
## Zufall der Störungen (R5): Seed und laufender Zustand.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


## Eine offene Störung.
class Incident:
	extends RefCounted
	var id: int = 0
	var kind: String = ""
	## Teil-ID im Werk (−1 = keiner) und Lage in Zentimetern (Welt-x, Welt-z).
	var part: int = -1
	var x_cm: int = 0
	var z_cm: int = 0
	## Verbleibende Takte bis zum Ende ohne Eingreifen, und Zahl der noch nötigen Behebungen.
	var left: int = 0
	var hits: int = 0
	## Takte bis zur nächsten Behebung (Wartezeit zwischen zwei Handgriffen).
	var gap: int = 0
	## Brand: Leistung (Promille) und Radius (cm); Affen: gestohlene Teile.
	var power: int = 0
	var r_cm: int = 0
	var taken: int = 0
	## Brand: bisher verbrannte Polter; `burned_trees` ist ungenutzt (Spielstand-Format).
	var burned_piles: int = 0
	var burned_trees: int = 0
	## Wurde der Vorgang durch Personal verkürzt bzw. geschützt (Anzeige)?
	var staffed: bool = false
	## Ausrichtung der Darstellung in Vierteldrehungen (0 … 3, nur Optik).
	var q: int = 0

	func at_m() -> Vector2:
		return Vector2(float(x_cm), float(z_cm)) * 0.01

	func to_array() -> Array:
		return [
			id,
			kind,
			part,
			x_cm,
			z_cm,
			left,
			hits,
			gap,
			power,
			r_cm,
			taken,
			burned_piles,
			burned_trees,
			1 if staffed else 0,
			q
		]

	static func from_array(v: Variant) -> Incident:
		if typeof(v) != TYPE_ARRAY or (v as Array).size() < 14:
			return null
		var a: Array = v
		if typeof(a[1]) != TYPE_STRING:
			return null
		var n: Incident = Incident.new()
		n.id = IncidentState._num(a[0], 0, MAX_COUNT)
		n.kind = a[1]
		n.part = IncidentState._num(a[2], -1, MAX_COUNT)
		n.x_cm = IncidentState._num(a[3], -MAX_CM, MAX_CM)
		n.z_cm = IncidentState._num(a[4], -MAX_CM, MAX_CM)
		n.left = IncidentState._num(a[5], 0, MAX_TICKS)
		n.hits = IncidentState._num(a[6], 0, 1000)
		n.gap = IncidentState._num(a[7], 0, 1000)
		n.power = IncidentState._num(a[8], 0, 1000)
		n.r_cm = IncidentState._num(a[9], 0, MAX_CM)
		n.taken = IncidentState._num(a[10], 0, MAX_COUNT)
		n.burned_piles = IncidentState._num(a[11], 0, MAX_COUNT)
		n.burned_trees = IncidentState._num(a[12], 0, MAX_COUNT)
		n.staffed = IncidentState._num(a[13], 0, 1) == 1
		if a.size() > 14:
			n.q = IncidentState._num(a[14], 0, 3)
		return n


func _init() -> void:
	rng.seed = DEFAULT_SEED


## Nichts geschehen und nichts zu merken (der Block steht dann nicht im Spielstand).
func is_untouched() -> bool:
	return (
		timer < 0
		and list.is_empty()
		and next_id <= 1
		and lost_pt == 0
		and exposed == 0
		and strike_seen < 0
	)


func get_incident(id: int) -> Incident:
	for n: Incident in list:
		if n.id == id:
			return n
	return null


## Offene Störungen der Art [param kind].
func count_kind(kind: String) -> int:
	var c: int = 0
	for n: Incident in list:
		if n.kind == kind:
			c += 1
	return c


func has_kind(kind: String) -> bool:
	for n: Incident in list:
		if n.kind == kind:
			return true
	return false


## Anteil des gebundenen Werks-Durchsatzes seit Beginn in Promille (Assert G16); 0 ohne Daten.
func loss_pm() -> int:
	return 0 if exposed <= 0 else FactoryNodes.idiv(lost_pt, exposed)


func count(book: Dictionary[String, int], kind: String) -> int:
	return book.get(kind, 0)


func bump(book: Dictionary[String, int], kind: String) -> void:
	var cur: int = book.get(kind, 0)
	book[kind] = mini(cur + 1, MAX_COUNT)


func to_dict() -> Dictionary:
	if is_untouched():
		return {}
	var rows: Array = []
	for n: Incident in list:
		rows.append(n.to_array())
	return {
		"timer": timer,
		"next_id": next_id,
		"strike_seen": strike_seen,
		"lost_pt": lost_pt,
		"exposed": exposed,
		"started": started.duplicate(),
		"prevented": prevented.duplicate(),
		"cleared": cleared.duplicate(),
		"expired": expired.duplicate(),
		"list": rows,
		"rng_seed": _hex64(rng.seed),
		"rng_state": _hex64(rng.state),
	}


## Tolerant gegenüber fehlenden Feldern und falschen Typen (Startwerte).
static func from_dict(v: Variant) -> IncidentState:
	var s: IncidentState = IncidentState.new()
	if typeof(v) != TYPE_DICTIONARY:
		return s
	var d: Dictionary = v
	s.timer = _num(d.get("timer", -1), -1, MAX_TICKS)
	s.next_id = maxi(_num(d.get("next_id", 1), 1, MAX_COUNT), 1)
	s.strike_seen = _num(d.get("strike_seen", -1), -1, MAX_COUNT)
	s.lost_pt = _num(d.get("lost_pt", 0), 0, 4_000_000_000_000)
	s.exposed = _num(d.get("exposed", 0), 0, 4_000_000_000)
	s.started = _book(d.get("started", null))
	s.prevented = _book(d.get("prevented", null))
	s.cleared = _book(d.get("cleared", null))
	s.expired = _book(d.get("expired", null))
	var rows: Variant = d.get("list", [])
	if typeof(rows) == TYPE_ARRAY:
		for r: Variant in rows as Array:
			var n: Incident = Incident.from_array(r)
			if n != null and s.list.size() < MAX_LIST and n.id > 0:
				s.list.append(n)
				s.next_id = maxi(s.next_id, n.id + 1)
	s.rng.seed = _from_hex64(d.get("rng_seed", ""), DEFAULT_SEED)
	if typeof(d.get("rng_state")) == TYPE_STRING:
		s.rng.state = _from_hex64(d["rng_state"], s.rng.state)
	return s


func copy() -> IncidentState:
	return IncidentState.from_dict(to_dict())


static func _book(v: Variant) -> Dictionary[String, int]:
	var out: Dictionary[String, int] = {}
	if typeof(v) == TYPE_DICTIONARY:
		for k: Variant in v as Dictionary:
			if typeof(k) == TYPE_STRING:
				out[k as String] = _num((v as Dictionary)[k], 0, MAX_COUNT)
	return out


static func _num(v: Variant, lo: int, hi: int) -> int:
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return lo if lo > 0 else clampi(0, lo, hi)
	var f: float = v
	if not is_finite(f):
		return clampi(0, lo, hi)
	return clampi(int(f), lo, hi)


static func _hex64(v: int) -> String:
	var b: PackedByteArray = PackedByteArray()
	b.resize(8)
	b.encode_s64(0, v)
	return b.hex_encode()


static func _from_hex64(v: Variant, fallback: int) -> int:
	if typeof(v) != TYPE_STRING:
		return fallback
	var t: String = v
	if t.length() != 16 or not t.is_valid_hex_number(false):
		return fallback
	return t.hex_decode().decode_s64(0)
