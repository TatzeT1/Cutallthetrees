class_name FactoryDemoPower
extends RefCounted
## Demo-Werke für Strom und Holz-Brennstoffe (M5.11 Teil 2), nur für Screenshots und
## Entwicklung ([FactoryDemo]). Zellen in Feldern; Drehung 0 = Front nach +y (Welt −z), 3 = nach +x.
## - `plants`   alle Kraftwerke samt Verteilerkasten und Fake-Solar in einer Reihe (Vorrat gefüllt),
## - `kiln`     Annahme → Köhlerofen (Asche-Haufen) → Brikettpresse (Späne vom Lager) →
##   Kohlekraftwerk,
## - `pyro`     Pyrolyse mit Fackel (Seitenausgang offen) und Pyrolyse → Öl-Kraftwerk, dazu
##   Pyrolyse → Gasometer → Gasturbine,
## - `throttle` Heizwerk mit fünf Sägewerken: 25 MW Bedarf gegen 20 MW Angebot (φ = 0,8),
## - `mega`     Großblock mit Brikettvorrat und einigen Maschinen im 400-m-Kreis.


static func build(d: FactoryDemo, kind: String, ox: int, oz: int) -> void:
	match kind:
		"plants":
			_plants(d, ox, oz)
		"kiln":
			_kiln(d, ox, oz)
		"pyro":
			_pyro(d, ox, oz)
		"throttle":
			_throttle(d, ox, oz)
		"mega":
			_mega(d, ox, oz)


static func _belts(d: FactoryDemo, x: int, z: int, n: int, rot: int) -> void:
	var dir: Vector2i = FactoryBuild.dir_of(rot)
	for i: int in n:
		d.put("belt", x + dir.x * i, z + dir.y * i, rot)


static func _plants(d: FactoryDemo, ox: int, oz: int) -> void:
	# Hinten (Karten-y klein) die großen Kraftwerke, vorn Heizwerk, Diesel mit Tanklager, Kasten und
	# Fake-Solar (die Kamera blickt aus Richtung +y der Karte).
	var x: int = ox
	for row: Array in [
		["power_coal", 5], ["power_oil", 5], ["power_gas", 4], ["power_megablock", 7]
	]:
		var type: String = row[0]
		d.refuel.append(d.put(type, x, oz))
		x += row[1] as int
	x = ox + 1
	d.refuel.append(d.put("power_wood", x, oz + 8))
	d.put("power_diesel", x + 4, oz + 8)
	d.put("fuel_bunker", x + 7, oz + 8)
	d.put("power_node", x + 11, oz + 8)
	d.put("solar_panel_fake", x + 14, oz + 8)
	d.put("solar_panel_fake", x + 16, oz + 8)
	d.put("solar_panel_fake", x + 18, oz + 8)


static func _kiln(d: FactoryDemo, ox: int, oz: int) -> void:
	d.put("intake", ox, oz)
	_belts(d, ox, oz + 2, 2, 0)
	d.put("charcoal_kiln", ox, oz + 4, 0, 1, "kiln_log")
	_belts(d, ox, oz + 6, 2, 0)
	d.put("briquette_press", ox, oz + 8, 0, 1, "briquette")
	# Späne kommen aus einem Lager westlich der Presse in den zweiten Eingang.
	var chips: int = d.put("storage_s", ox - 5, oz + 7, 3)
	d.stock.append([chips, "chips", 1000])
	_belts(d, ox - 3, oz + 8, 3, 3)
	_belts(d, ox, oz + 10, 2, 0)
	d.kick.append(d.put("power_coal", ox - 1, oz + 12))


static func _pyro(d: FactoryDemo, ox: int, oz: int) -> void:
	# Pyrolyse mit Gasometer: Holzkohle → Pyrolyse → Öl-Kraftwerk, Rohgas seitlich → Gasometer →
	# Gasturbine.
	var coal: int = d.put("storage_s", ox, oz)
	d.stock.append([coal, "charcoal", 1000])
	_belts(d, ox, oz + 2, 2, 0)
	d.put("pyrolysis_plant", ox - 1, oz + 4, 0, 1, "pyro")
	_belts(d, ox, oz + 7, 2, 0)
	d.kick.append(d.put("power_oil", ox - 1, oz + 9))
	_belts(d, ox + 2, oz + 5, 2, 3)
	d.put("gas_holder", ox + 4, oz + 4, 3, 1, "gas_clean")
	_belts(d, ox + 6, oz + 5, 2, 3)
	d.kick.append(d.put("power_gas", ox + 9, oz + 4, 3))
	# Zweite Pyrolyse ohne Abnehmer des Rohgases: die Fackel brennt.
	var coal2: int = d.put("storage_s", ox - 8, oz)
	d.stock.append([coal2, "charcoal", 1000])
	_belts(d, ox - 8, oz + 2, 2, 0)
	d.put("pyrolysis_plant", ox - 9, oz + 4, 0, 1, "pyro")
	_belts(d, ox - 8, oz + 7, 2, 0)
	d.put("storage_s", ox - 8, oz + 9)


## Sägewerk (Front nach +z, zur Kamera) mit Lager hinter dem Hauptausgang (die Bretter stauen
## nicht), mit Stämmen gespeist.
static func _saw(d: FactoryDemo, cx: int, cz: int) -> void:
	d.feed_logs.append(d.put("sawmill", cx, cz, 2, 1, "saw"))
	d.put("storage_s", cx, cz - 2, 2)


static func _throttle(d: FactoryDemo, ox: int, oz: int) -> void:
	d.refuel.append(d.put("power_wood", ox, oz))
	for i: int in 5:
		_saw(d, ox + 5 + i * 3, oz)
	d.put("power_node", ox - 2, oz + 3)


static func _mega(d: FactoryDemo, ox: int, oz: int) -> void:
	d.refuel.append(d.put("power_megablock", ox, oz))
	for i: int in 6:
		var row: int = FactoryNodes.idiv(i, 3)
		_saw(d, ox + 10 + (i % 3) * 4, oz + 2 + row * 6)
