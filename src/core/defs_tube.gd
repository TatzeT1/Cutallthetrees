class_name DefsTube
extends RefCounted
## Abschnitt "tube" von balance.json (Paket B3, `docs/PLAN_BASIS.md` 4.3): die Röhre von den
## Welt-Annahmestellen in die Basis. Puffer (Lose) und Durchsatz (Lose/min) je Stufe, Preisanteil
## des Rohverkaufs. Fehlt der Abschnitt, ist die Röhre aus ([member TubeDef.enabled] = false) und
## die Lieferung geht wie vor B3 an die Annahmen des Werks. Reine Logik ohne Nodes.

const KEYS: PackedStringArray = [
	"buffer_lots",
	"rate_lots_per_min",
	"rate_cost",
	"raw_factor",
	"landing",
	"intake_slots",
	"intake_cost",
	"intake_growth",
	"intake_refund",
	"intake_gap_m",
	"intake_clear_share",
]
## Obergrenze der Stufen beim Laden und Prüfen.
const MAX_LEVELS: int = 32


## Daten der Röhre. Index = Durchsatz-Stufe ([member BaseState.tube] `rate_level`).
class TubeDef:
	extends RefCounted
	var enabled: bool = false
	## Puffergröße in Losen je Stufe.
	var buffer_lots: PackedInt32Array = [24]
	## Durchsatz in Losen je Minute je Stufe.
	var rate_lots_per_min: PackedFloat64Array = [6.0]
	## Preis ($) der Stufe i + 1 (Eintrag i); leer = kein Ausbau (Knoten „Röhren-Durchsatz I–V“).
	var rate_cost: PackedFloat64Array = []
	## Anteil des Preises, den der Rohverkauf (Überlauf an der Annahme) zahlt.
	var raw_factor: float = 0.5
	## Landepad (Paket B11): Mitte (Welt-x/z), Drehung (rad) und Ankunftsplatz der Figur; Haupt-
	## Annahme (Mitte, Drehung). Alles in der Start-Lichtung (Radius 8 m).
	var pad_at: Vector2 = Vector2(1.5, 4.2)
	var pad_yaw: float = 0.0
	var arrival_at: Vector2 = Vector2(1.5, 4.2)
	var arrival_yaw: float = 0.0
	var main_at: Vector2 = Vector2(6.0, -3.5)
	var main_yaw: float = 0.0
	## Weitere Annahmen (ohne die Haupt-Annahme) je Röhren-Stufe (Knoten „Röhren-Durchsatz“).
	var intake_slots: PackedInt32Array = [1]
	## Preis ($) der ersten weiteren Annahme und Faktor je weiterer.
	var intake_cost: float = 500.0
	var intake_growth: float = 1.6
	## Anteil des Kaufpreises, der beim Reset (Rückbau) erstattet wird (Entscheidung 7.2: 100 %).
	var intake_refund: float = 1.0
	## Mindestabstand (m) zwischen Annahmen und zum Landepad.
	var intake_gap_m: float = 7.0
	## Anteil des Rodungsradius, innerhalb dessen eine Annahme stehen darf (gerodeter Boden).
	var intake_clear_share: float = 0.85

	## Weitere Annahmen, die auf Stufe [param level] erlaubt sind.
	func slots_at(level: int) -> int:
		return intake_slots[clampi(level, 0, intake_slots.size() - 1)]

	## Zahl der Stufen (Index 0 = Start).
	func levels() -> int:
		return mini(buffer_lots.size(), rate_lots_per_min.size())

	## Stufe [param level] auf den gültigen Bereich begrenzt.
	func clamp_level(level: int) -> int:
		return clampi(level, 0, maxi(levels() - 1, 0))

	## Preis der Stufe [param level] (ab 1); -1 = es gibt sie nicht.
	func cost_of(level: int) -> float:
		if level < 1 or level > rate_cost.size() or level >= levels():
			return -1.0
		return rate_cost[level - 1]

	func buffer_at(level: int) -> int:
		return buffer_lots[clamp_level(level)]

	func rate_at(level: int) -> float:
		return rate_lots_per_min[clamp_level(level)]


static func parse(d: Defs, data: Dictionary) -> void:
	var t: TubeDef = TubeDef.new()
	d.tube = t
	if not data.has("tube"):
		return
	t.enabled = true
	var p: String = "tube"
	var s: Dictionary = d._req_dict(data, p, "")
	d._check_keys(s, KEYS, p)
	t.buffer_lots = PackedInt32Array()
	for v: float in _num_list(d, s, "buffer_lots", p):
		t.buffer_lots.append(int(v))
	t.rate_lots_per_min = _num_list(d, s, "rate_lots_per_min", p)
	if s.has("rate_cost"):
		t.rate_cost = _num_list(d, s, "rate_cost", p)
	t.raw_factor = d._opt_num(s, "raw_factor", p, t.raw_factor)
	t.intake_cost = d._opt_num(s, "intake_cost", p, t.intake_cost)
	t.intake_growth = d._opt_num(s, "intake_growth", p, t.intake_growth)
	t.intake_refund = d._opt_num(s, "intake_refund", p, t.intake_refund)
	t.intake_gap_m = d._opt_num(s, "intake_gap_m", p, t.intake_gap_m)
	t.intake_clear_share = d._opt_num(s, "intake_clear_share", p, t.intake_clear_share)
	if s.has("intake_slots"):
		t.intake_slots = PackedInt32Array()
		for v: float in _num_list(d, s, "intake_slots", p):
			t.intake_slots.append(int(v))
	if s.has("landing"):
		_parse_landing(d, t, d._req_dict(s, "landing", p), p + ".landing")


## Block `landing`: `pad` und `arrival` ([x, z, Grad]), `main_intake` ([x, z, Grad]).
static func _parse_landing(d: Defs, t: TubeDef, e: Dictionary, p: String) -> void:
	d._check_keys(e, ["pad", "arrival", "main_intake"], p)
	var pad: PackedFloat64Array = _num_list(d, e, "pad", p)
	var arr: PackedFloat64Array = _num_list(d, e, "arrival", p)
	var main: PackedFloat64Array = _num_list(d, e, "main_intake", p)
	if pad.size() != 3 or arr.size() != 3 or main.size() != 3:
		d._err(p, "pad, arrival und main_intake brauchen je [x, z, Grad]")
		return
	t.pad_at = Vector2(pad[0], pad[1])
	t.pad_yaw = deg_to_rad(pad[2])
	t.arrival_at = Vector2(arr[0], arr[1])
	t.arrival_yaw = deg_to_rad(arr[2])
	t.main_at = Vector2(main[0], main[1])
	t.main_yaw = deg_to_rad(main[2])


static func _num_list(d: Defs, e: Dictionary, key: String, p: String) -> PackedFloat64Array:
	var out: PackedFloat64Array = []
	if not e.has(key):
		d._err(d._path(p, key), "Pflichtfeld fehlt")
		return out
	if typeof(e[key]) != TYPE_ARRAY:
		d._err(d._path(p, key), "muss eine Liste von Zahlen sein")
		return out
	var arr: Array = e[key]
	for i: int in arr.size():
		out.append(d._as_num(arr[i], "%s[%d]" % [d._path(p, key), i]))
	return out


## Wertebereiche: gleich viele Stufen, aufsteigend, Puffer fasst mindestens ein Los.
static func validate(d: Defs) -> void:
	var t: TubeDef = d.tube
	if not t.enabled:
		return
	var p: String = "tube"
	if t.buffer_lots.size() != t.rate_lots_per_min.size():
		d._err(p, "buffer_lots und rate_lots_per_min brauchen gleich viele Stufen")
	var n: int = t.levels()
	if n < 1 or n > MAX_LEVELS:
		d._err(p, "1 bis %d Stufen nötig" % MAX_LEVELS)
	for i: int in n:
		d._in_range(float(t.buffer_lots[i]), 1.0, 1.0e6, "%s.buffer_lots[%d]" % [p, i])
		d._in_range(t.rate_lots_per_min[i], 0.1, 1.0e5, "%s.rate_lots_per_min[%d]" % [p, i])
		if i > 0 and t.buffer_lots[i] < t.buffer_lots[i - 1]:
			d._err("%s.buffer_lots[%d]" % [p, i], "Puffer müssen aufsteigen")
		if i > 0 and t.rate_lots_per_min[i] < t.rate_lots_per_min[i - 1]:
			d._err("%s.rate_lots_per_min[%d]" % [p, i], "Durchsatz muss aufsteigen")
	if t.rate_cost.size() > maxi(n - 1, 0):
		d._err(p + ".rate_cost", "höchstens eine Zahl je Ausbaustufe (Stufen minus 1)")
	for i: int in t.rate_cost.size():
		d._in_range(t.rate_cost[i], 0.0, 1.0e15, "%s.rate_cost[%d]" % [p, i])
		if i > 0 and t.rate_cost[i] < t.rate_cost[i - 1]:
			d._err("%s.rate_cost[%d]" % [p, i], "Preise müssen aufsteigen")
	d._in_range(t.raw_factor, 0.0, 1.0, p + ".raw_factor")
	if t.intake_slots.is_empty() or t.intake_slots.size() > MAX_LEVELS:
		d._err(p + ".intake_slots", "1 bis %d Werte nötig" % MAX_LEVELS)
	for i: int in t.intake_slots.size():
		d._in_range(float(t.intake_slots[i]), 0.0, 60.0, "%s.intake_slots[%d]" % [p, i])
	d._in_range(t.intake_cost, 0.0, 1.0e15, p + ".intake_cost")
	d._in_range(t.intake_growth, 1.0, 100.0, p + ".intake_growth")
	d._in_range(t.intake_refund, 0.0, 1.0, p + ".intake_refund")
	d._in_range(t.intake_gap_m, 1.0, 100.0, p + ".intake_gap_m")
	d._in_range(t.intake_clear_share, 0.1, 1.0, p + ".intake_clear_share")
