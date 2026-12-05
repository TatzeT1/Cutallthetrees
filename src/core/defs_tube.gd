class_name DefsTube
extends RefCounted
## Abschnitt "tube" von balance.json (Paket B3, `docs/PLAN_BASIS.md` 4.3): die Röhre von den
## Welt-Annahmestellen in die Basis. Puffer (Lose) und Durchsatz (Lose/min) je Stufe, Preisanteil
## des Rohverkaufs. Fehlt der Abschnitt, ist die Röhre aus ([member TubeDef.enabled] = false) und
## die Lieferung geht wie vor B3 an die Annahmen des Werks. Reine Logik ohne Nodes.

const KEYS: PackedStringArray = ["buffer_lots", "rate_lots_per_min", "raw_factor"]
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
	## Anteil des Preises, den der Rohverkauf (Überlauf an der Annahme) zahlt.
	var raw_factor: float = 0.5

	## Zahl der Stufen (Index 0 = Start).
	func levels() -> int:
		return mini(buffer_lots.size(), rate_lots_per_min.size())

	## Stufe [param level] auf den gültigen Bereich begrenzt.
	func clamp_level(level: int) -> int:
		return clampi(level, 0, maxi(levels() - 1, 0))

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
	t.raw_factor = d._opt_num(s, "raw_factor", p, t.raw_factor)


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
	d._in_range(t.raw_factor, 0.0, 1.0, p + ".raw_factor")
