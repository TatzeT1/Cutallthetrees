class_name FactoryDemo
extends RefCounted
## Demo-Werke für Screenshots und Benchmarks der Werksansicht (M5.9 Teil 2, Paket E), nur zum
## Entwickeln: eine Karte ([FactoryMap]) samt laufender Simulation ([FactorySim]), die den
## Zulauf der Annahmen selbst speist. Die Session baut ihr Werk später aus dem Spielstand.
## - `saw`: Sägestraße aus `tools/data/sim_modules.json` (Annahme, zwei Sägen, Zusammenführung
##   auf gemischtes Band, Lager, Station) mit Dieselaggregat,
## - `jam`: Annahme → Säge → Band ins Leere (Stau, Maschine meldet „Ausgang voll“),
## - `cells`: sechs Produktionszellen (24 Maschinen) für Ansichten aus 150 m und 400 m,
## - `parts`: Schaureihe der Teile mit neuen Modellen (Kleines und großes Lager, Verladestation,
##   Fundament, Hacker, Presse), Betrieb ohne Zulauf,
## - `plants` / `kiln` / `pyro` / `throttle` / `mega`: Strom und Holz-Brennstoffe (M5.11 Teil 2,
##   [FactoryDemoPower]): alle Kraftwerke samt Fake-Solar, Köhlerei mit Brikettpresse und
##   Kohlekraftwerk, Pyrolyse mit Fackel, Gasometer und Öl-/Gaskraftwerk, ein überlastetes Netz,
##   der Großblock,
## - `walk` / `max`: Raster aus Produktionszellen (75 / 150 Zellen = 300 / 600 Maschinen).
## Alle Karten sind um (ox, oz) Felder verschoben. Mit [member FactoryWorld.demo] läuft die
## Simulation in Echtzeit mit.

const SAW_JSON: String = "res://tools/data/sim_modules.json"
const COLS: int = 15
const CELL_W: int = 34
const CELL_H: int = 38
## Weltstämme je Sekunde, die eine Annahme erhält (ein Los je Sekunde).
const STEMS_S: float = 12.0

var fd: DefsFactory3.Factory3Def = null
var map: FactoryMap = null
var net: FactoryNet = null
## Die eigene Simulation des Demo-Werks (nicht die der Partie).
var core: FactorySim = null
var intakes: PackedInt32Array = []
## Lager mit Vorrat (Zeilen [Teil-ID, Gut, Menge]), Maschinen mit nachgelegten Stämmen und
## Kraftwerke mit immer gefülltem Vorrat (Strom-Demos).
var stock: Array = []
var feed_logs: PackedInt32Array = []
var refuel: PackedInt32Array = []
## Kraftwerke, die einmal zum Anheizen einen halben Vorrat bekommen (Henne-Ei-Ketten).
var kick: PackedInt32Array = []
var _logs: PackedInt32Array = []
var _oil: PackedInt32Array = []
var _acc: float = 0.0


## Baut das Demo-Werk [param kind] am Feld (ox, oz); null bei unbekannter Art.
static func make(kind: String, p_fd: DefsFactory3.Factory3Def, ox: int, oz: int) -> FactoryDemo:
	var d: FactoryDemo = FactoryDemo.new()
	d.fd = p_fd
	match kind:
		"saw":
			d.map = _saw_street(p_fd, ox, oz)
		"jam":
			d.map = FactoryMap.new(p_fd)
			d._jam(ox, oz)
		"cells":
			d.map = FactoryMap.new(p_fd)
			d._grid(6, ox, oz)
		"parts":
			d.map = FactoryMap.new(p_fd)
			d._showcase(ox, oz)
		"walk":
			d.map = FactoryMap.new(p_fd)
			d._grid(75, ox, oz)
		"max":
			d.map = FactoryMap.new(p_fd)
			d._grid(150, ox, oz)
		"plants", "kiln", "pyro", "throttle", "mega":
			d.map = FactoryMap.new(p_fd)
			FactoryDemoPower.build(d, kind, ox, oz)
		_:
			return null
	if d.map == null:
		return null
	for p: FactoryMap.Part in d.map.parts_sorted():
		if p.type == "intake":
			d.intakes.append(p.id)
	if kind == "saw" or kind == "jam":
		d._power(ox + 12, oz + 6)
	d.net = FactoryNet.build(p_fd, d.map)
	d.core = FactorySim.new(p_fd, d.net, d.map)
	d.core.set_diesel_level(3)
	for id: int in d._logs:
		d.core.store_add(id, "log", 1000, 40)
	for id: int in d._oil:
		d.core.store_add(id, "wood_oil", 1000, 40)
	for row: Array in d.stock:
		d.core.store_add(row[0] as int, row[1] as String, row[2] as int, 40)
	for id: int in d.kick:
		var pi: int = d.core.power.plant_index(id)
		if pi >= 0:
			d.core.power.pl_pool[pi] = FactoryNodes.idiv(d.core.power.pl_cap[pi], 2)
	d._top_up()
	return d


## Mittelpunkt und Ausdehnung des Werks in Weltmetern (z = −y): [x, z, Breite, Tiefe].
func extent() -> Array[float]:
	var lo: Vector2 = Vector2(1.0e9, 1.0e9)
	var hi: Vector2 = Vector2(-1.0e9, -1.0e9)
	for p: FactoryMap.Part in map.parts_sorted():
		var c: Vector2i = FactoryMap.center_m(fd.part(p.type), p)
		lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.y))
		hi = Vector2(maxf(hi.x, c.x), maxf(hi.y, c.y))
	return [(lo.x + hi.x) * 0.5, -(lo.y + hi.y) * 0.5, hi.x - lo.x, hi.y - lo.y]


## Ein Takt: Zulauf der Annahmen, dann die Simulation.
func tick() -> void:
	var per: int = roundi(STEMS_S * 1000.0 / float(fd.tick_hz))
	for id: int in intakes:
		core.intake_offer(id, per, per * 10)
	_top_up()
	core.tick()


## Legt Stämme in die Maschinen und füllt die Brennstoffvorräte der Strom-Demos auf.
func _top_up() -> void:
	var log_code: int = core.code_of("log", 30)
	for id: int in feed_logs:
		core.insert_log(id, log_code)
	for id: int in refuel:
		var pi: int = core.power.plant_index(id)
		if pi >= 0:
			core.power.pl_pool[pi] = maxi(
				core.power.pl_pool[pi], FactoryNodes.idiv(core.power.pl_cap[pi], 2)
			)


## Setzt ein Teil (Zelle, Drehung, Bandstufe, Rezept); gibt die ID zurück.
func put(type: String, cx: int, cz: int, rot: int = 0, mk: int = 1, recipe: String = "") -> int:
	return _put(type, cx, cz, rot, mk, recipe)


## [param n] Takte hintereinander.
func run(n: int) -> void:
	for i: int in n:
		tick()


## Läuft in Echtzeit mit 10 Hz weiter (für `_process`).
func advance(dt: float) -> void:
	_acc += dt
	var steps: int = 0
	while _acc >= 1.0 / float(fd.tick_hz) and steps < 3:
		_acc -= 1.0 / float(fd.tick_hz)
		tick()
		steps += 1
	if steps == 3:
		_acc = 0.0


# --- Karten ----------------------------------------------------------------------------------


static func _saw_street(p_fd: DefsFactory3.Factory3Def, ox: int, oz: int) -> FactoryMap:
	var f: FileAccess = FileAccess.open(SAW_JSON, FileAccess.READ)
	if f == null:
		push_error("FactoryDemo: %s fehlt" % SAW_JSON)
		return null
	var data: Variant = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return null
	var street: Variant = (data as Dictionary).get("saw_street", {})
	var rows: Array = (street as Dictionary).get("parts", [])
	var out: Array = []
	for r: Variant in rows:
		var a: Array = (r as Array).duplicate()
		var cx: int = a[2]
		var cz: int = a[3]
		a[2] = cx + ox
		a[3] = cz + oz
		out.append(a)
	return FactoryMap.from_dict({"parts": out, "next_id": 1000}, p_fd)


func _jam(ox: int, oz: int) -> void:
	_put("intake", ox, oz)
	for z: int in range(2, 5):
		_put("belt", ox, oz + z)
	_put("sawmill", ox, oz + 5, 0, 1, "saw")
	for z: int in range(7, 10):
		_put("belt", ox, oz + z)
	_put("belt", ox + 2, oz + 6, 3)
	_put("belt", ox + 3, oz + 6, 3)


## Schaureihe in einer Zeile: Spalten jeweils ein Teil, davor ein Stück Band.
func _showcase(ox: int, oz: int) -> void:
	var x: int = ox
	for type: String in [
		"storage_s", "storage_l", "truck_station", "foundation", "chipper", "board_press"
	]:
		var recipe: String = ""
		if type == "chipper":
			recipe = "chip"
		elif type == "board_press":
			recipe = "board"
		_put(type, x, oz, 0, 1, recipe)
		x += 6 if type != "storage_l" else 7


## Zellen wie im Benchmark der Item-Simulation (`tools/factory_sim_bench.gd`).
func _grid(cells: int, ox: int, oz: int) -> void:
	for k: int in cells:
		_cell(ox + (k % COLS) * CELL_W, oz + FactoryNodes.idiv(k, COLS) * CELL_H)


func _cell(ox: int, oz: int) -> void:
	_logs.append(_put("storage_s", ox, oz))
	for z: int in range(2, 18):
		_put("belt", ox, oz + z, 0, 3)
	_put("sawmill", ox, oz + 18, 0, 1, "saw")
	for z: int in range(20, 34):
		_put("belt", ox, oz + z, 0, 1 if z < 27 else 2)
	_put("storage_s", ox, oz + 34)
	_chain_x(ox + 2, ox + 9, oz + 19)
	_put("pulp", ox + 10, oz + 18, 3, 1, "paper")
	_chain_x(ox + 12, ox + 19, oz + 19)
	_put("print", ox + 20, oz + 18, 3, 1, "lease")
	_chain_x(ox + 22, ox + 29, oz + 19)
	_put("storage_s", ox + 30, oz + 18, 3)
	_oil.append(_put("storage_s", ox + 13, oz + 20))
	_put("power_oil", ox + 12, oz + 22)


func _chain_x(x0: int, x1: int, z: int) -> void:
	for x: int in range(x0, x1 + 1):
		_put("belt", x, z, 3, 1 if x < FactoryNodes.idiv(x0 + x1, 2) else 2)


func _put(type: String, cx: int, cz: int, rot: int = 0, mk: int = 1, recipe: String = "") -> int:
	return map.add(FactoryMap.Part.make(type, cx, cz, 0, rot, recipe, mk))


## Dieselaggregat samt Tanklager an der ersten freien Stelle bei (cx, cz).
func _power(cx: int, cz: int) -> void:
	for type: String in ["power_diesel", "fuel_bunker"]:
		var placed: bool = false
		for r: int in 12:
			for dz: int in range(-r, r + 1):
				for dx: int in range(-r, r + 1):
					if placed or maxi(absi(dx), absi(dz)) != r:
						continue
					var p: FactoryMap.Part = FactoryMap.Part.make(type, cx + dx, cz + dz)
					if map.can_place(fd, p, null) == FactoryMap.OK:
						map.add(p)
						placed = true
