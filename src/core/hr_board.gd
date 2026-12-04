class_name HrBoard
extends RefCounted
## HR-Tafel v1 (Playtest 2026-12-04, W2/W3): Ziele der Abholer-Gruppen. Jede Art (Träger, Rückezug,
## Lkw) hat Köpfe, die einem Ziel zugeteilt sind: Holzhändler, Annahme Nr. n oder Lager
## (Bereitschaft, liefert nichts). Wer keinem Ziel zugeteilt ist, folgt dem Standard
## ([constant AUTO]): Annahme, solange sie Platz hat, der Rest geht an den Holzankauf (so lief es
## vor der Tafel; ohne Annahme fahren alle zum Händler). Fäll-Crews bleiben im Fällgebiet
## ([constant FELL], nicht änderbar).
##
## Die Tafel liegt im Spielstand (Block `hr`, nur wenn etwas zugeteilt ist; Hash und Version
## bleiben sonst unverändert). Gesetzt wird nur über den Befehl `hr_assign` ([HrCommands]). Reine
## Logik, kein Zufall; die Wirkung im Kern ([method intake_share], [method effective_crews]) rechnet
## über Zahlen, die sichtbaren Fahrten ([HaulerView]) lesen dieselbe Zuteilung über
## [method target_for].

## Ziele.
const AUTO: String = "auto"
const TRADER: String = "trader"
const STORE: String = "store"
const FELL: String = "fell"
const INTAKE_PREFIX: String = "intake:"
## Schlüssel der Standard-Köpfe in [method intake_split] (keine gültige Teil-ID).
const SPLIT_AUTO: int = -1
## Zuteilbare Arten (in Anzeigereihenfolge); Lkw fahren nur zum Händler oder ins Lager.
const KINDS: PackedStringArray = ["carrier", "forwarder", "truck"]
## Obergrenzen (Spielstandgröße).
const MAX_HEADS: int = 100_000
const MAX_TARGETS: int = 64
## Gründe einer Ablehnung.
const OFF: String = "hr_off"
const BAD_KIND: String = "hr_kind"
const BAD_TARGET: String = "hr_target"
const NO_HEADS: String = "hr_heads"

## Art → (Ziel → Köpfe). Nur Zuteilungen > 0.
var _rows: Dictionary = {}


static func intake_target(part_id: int) -> String:
	return INTAKE_PREFIX + str(part_id)


## Teil-ID der Annahme eines Ziels, sonst −1.
static func intake_id(target: String) -> int:
	if not target.begins_with(INTAKE_PREFIX):
		return -1
	var tail: String = target.substr(INTAKE_PREFIX.length())
	return int(tail) if tail.is_valid_int() else -1


## Darf die Art [param kind] dieses Ziel haben? [param intakes] = IDs der vorhandenen Annahmen.
static func target_valid(kind: String, target: String, intakes: PackedInt32Array) -> bool:
	if not KINDS.has(kind):
		return false
	if target == TRADER or target == STORE:
		return true
	var id: int = intake_id(target)
	return id >= 0 and kind != "truck" and intakes.has(id)


func is_empty() -> bool:
	return _rows.is_empty()


## Köpfe der Art [param kind] mit ausdrücklichem Ziel [param target].
func count(kind: String, target: String) -> int:
	return ((_rows.get(kind, {}) as Dictionary).get(target, 0)) as int


## Setzt die Köpfe der Art [param kind] am Ziel [param target] ([param n] ≤ 0 löscht).
func set_count(kind: String, target: String, n: int) -> void:
	var row: Dictionary = _rows.get(kind, {})
	if n <= 0:
		row.erase(target)
	else:
		row[target] = mini(n, MAX_HEADS)
	if row.is_empty():
		_rows.erase(kind)
	else:
		_rows[kind] = row


## Summe der ausdrücklich zugeteilten Köpfe der Art (ohne [constant AUTO]).
func assigned(kind: String) -> int:
	var n: int = 0
	var row: Dictionary = _rows.get(kind, {})
	for t: Variant in row:
		n += row[t] as int
	return n


## Wie [method assigned], aber nur Zuteilungen mit gültigem Ziel (verschwundene Annahmen zählen
## nicht; [param intakes] = IDs der vorhandenen Annahmen).
func assigned_valid(kind: String, intakes: PackedInt32Array) -> int:
	var n: int = 0
	var row: Dictionary = _rows.get(kind, {})
	for t: Variant in row:
		if target_valid(kind, t as String, intakes):
			n += row[t] as int
	return n


## Entfernt Zuteilungen zu Annahmen, die es nicht mehr gibt (Abriss, Laden); true, wenn etwas
## entfallen ist. Ein Rückbau vergibt neue IDs, die Zuteilung kehrt also nicht von selbst zurück.
func prune(intakes: PackedInt32Array) -> bool:
	var changed: bool = false
	for kind: String in _rows.keys():
		var row: Dictionary = _rows[kind]
		for t: String in row.keys():
			if not target_valid(kind, t, intakes):
				row.erase(t)
				changed = true
		if row.is_empty():
			_rows.erase(kind)
	return changed


## Ziele mit Zuteilung der Art in fester Reihenfolge: Händler, Lager, dann Annahmen nach ID.
func order(kind: String) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var row: Dictionary = _rows.get(kind, {})
	for t: String in [TRADER, STORE]:
		if row.has(t):
			out.append(t)
	var ids: Array[int] = []
	for t: Variant in row:
		var id: int = intake_id(t as String)
		if id >= 0:
			ids.append(id)
	ids.sort()
	for id: int in ids:
		out.append(intake_target(id))
	return out


## Ziel der Einheit [param index] (0-basiert) der Art [param kind] bei [param total] Köpfen:
## die Zuteilungen füllen die Einheiten der Reihe nach, der Rest folgt [constant AUTO].
## [param intakes] = vorhandene Annahmen (Zuteilungen zu verschwundenen Annahmen entfallen).
func target_for(kind: String, index: int, total: int, intakes: PackedInt32Array) -> String:
	var at: int = 0
	for t: String in order(kind):
		if not target_valid(kind, t, intakes):
			continue
		at += mini(count(kind, t), maxi(total - at, 0))
		if index < at:
			return t
	return AUTO


## Köpfe der Art [param kind] ohne gültige Zuteilung bei [param total] Köpfen (Standard).
func auto_count(kind: String, total: int, intakes: PackedInt32Array) -> int:
	var used: int = 0
	for t: String in order(kind):
		if target_valid(kind, t, intakes):
			used += count(kind, t)
	return maxi(total - used, 0)


## Köpfe der Art, die im Lager stehen ([constant STORE]), höchstens [param total].
func parked(kind: String, total: int) -> int:
	return mini(count(kind, STORE), total)


## Bestand der Abholer ohne die Köpfe im Lager (unverändert, wenn nichts im Lager steht).
func effective_crews(crews: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in crews:
		var n: int = crews[k] as int
		out[k] = maxi(n - parked(k as String, n), 0)
	return out


## Anteil (0 … 1) der liefernden Abholer-Leistung, der an die Annahmen geht: Köpfe mit
## Standard-Ziel oder Annahme-Ziel, gewichtet mit der Leistung ihrer Art bei der Entfernung
## [param d_front] (m). Köpfe am Händler und im Lager zählen nicht mit. 1,0 ohne Zuteilung
## (die Lieferung läuft dann bitgleich wie vor der Tafel). Zuteilungen zu verschwundenen
## Annahmen zählen wie der Standard.
func intake_share(
	h: DefsProgress.HaulersDef, crews: Dictionary, d_front: float, carrier_mult: float
) -> float:
	if _rows.is_empty():
		return 1.0
	var num: float = 0.0
	var den: float = 0.0
	for k: DefsProgress.HaulerKind in h.kinds:
		var n: int = crews.get(k.id, 0) as int
		if n <= 0:
			continue
		var live: int = n - parked(k.id, n)
		var to_trader: int = mini(count(k.id, TRADER), live)
		var w: float = 1.0 / k.log_time(d_front, carrier_mult if k.id == "carrier" else 1.0)
		num += float(live - to_trader) * w
		den += float(live) * w
	return clampf(num / den, 0.0, 1.0) if den > 0.0 else 1.0


## Wie [method intake_share], aber aufgeteilt: Schlüssel [constant SPLIT_AUTO] = Anteil der
## Standard-Köpfe (verteilen sich nach freiem Platz), jede Annahme-ID = Anteil der Köpfe, die ihr
## ausdrücklich zugeteilt sind. Die Summe ist [method intake_share]; ohne Zuteilung nur
## Standard mit 1,0. [param intakes] = IDs der vorhandenen Annahmen.
func intake_split(
	h: DefsProgress.HaulersDef,
	crews: Dictionary,
	d_front: float,
	carrier_mult: float,
	intakes: PackedInt32Array
) -> Dictionary[int, float]:
	var out: Dictionary[int, float] = {}
	if _rows.is_empty():
		out[SPLIT_AUTO] = 1.0
		return out
	var auto: float = 0.0
	var den: float = 0.0
	var direct: Dictionary[int, float] = {}
	for k: DefsProgress.HaulerKind in h.kinds:
		var n: int = crews.get(k.id, 0) as int
		if n <= 0:
			continue
		var live: int = n - parked(k.id, n)
		var to_trader: int = mini(count(k.id, TRADER), live)
		var w: float = 1.0 / k.log_time(d_front, carrier_mult if k.id == "carrier" else 1.0)
		var left: int = live - to_trader
		var mine_all: int = 0
		for id: int in intakes:
			if k.id == "truck":
				continue
			var mine: int = mini(count(k.id, intake_target(id)), left - mine_all)
			if mine > 0:
				direct[id] = direct.get(id, 0.0) + float(mine) * w
				mine_all += mine
		auto += float(left - mine_all) * w
		den += float(live) * w
	if den <= 0.0:
		out[SPLIT_AUTO] = 1.0
		return out
	out[SPLIT_AUTO] = clampf(auto / den, 0.0, 1.0)
	for id: int in direct:
		out[id] = clampf(direct[id] / den, 0.0, 1.0)
	return out


# --- Spielstand ---------------------------------------------------------------------------------


## Spielstand-Block: Art → (Ziel → Köpfe); leer, solange nichts zugeteilt ist.
func to_dict() -> Dictionary:
	var out: Dictionary = {}
	for k: Variant in _rows:
		var row: Dictionary = {}
		for t: Variant in _rows[k] as Dictionary:
			row[t as String] = (_rows[k] as Dictionary)[t] as int
		out[k as String] = row
	return out


## Liest den Block tolerant (Unbekanntes und kaputte Einträge entfallen).
static func from_dict(v: Variant) -> HrBoard:
	var out: HrBoard = HrBoard.new()
	if typeof(v) != TYPE_DICTIONARY:
		return out
	var d: Dictionary = v
	var targets: int = 0
	for k: Variant in d:
		if typeof(k) != TYPE_STRING or not KINDS.has(k as String):
			continue
		var raw: Variant = d[k]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		for t: Variant in raw as Dictionary:
			var n: Variant = ProgressState._number((raw as Dictionary)[t])
			if typeof(t) != TYPE_STRING or n == null or targets >= MAX_TARGETS:
				continue
			var ts: String = (t as String).left(24)
			if ts != TRADER and ts != STORE and intake_id(ts) < 0:
				continue
			if (n as float) >= 1.0:
				out.set_count(k as String, ts, int(minf(n as float, float(MAX_HEADS))))
				targets += 1
	return out
