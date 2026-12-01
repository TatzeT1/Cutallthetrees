class_name SimRig
extends RefCounted
## Testaufbau für die Item-Simulation: Teile setzen, Netz und Simulation bauen, Takte laufen lassen.
## Geometrie (Weltraster, 1 Feld = 2 m): Bänder fließen bei rot 0 nach +z; ein 2 × 2-Teil bei
## (cx, cz) hat `in` unten und `out_main` oben an der Spalte cx, `out_side` rechts bei Zeile cz + 1.

var fd: DefsFactory3.Factory3Def
var map: FactoryMap
var net: FactoryNet
var sim: FactorySim
var events: Array[Dictionary] = []
## Drehung (Viertelschritte) und Verschiebung, die [method put] auf jedes Teil anwendet.
var turn: int = 0
var shift: Vector2i = Vector2i.ZERO


func _init() -> void:
	fd = Defs.load_file().factory3
	map = FactoryMap.new(fd)


## Setzt ein Teil und gibt die ID zurück.
func put(type: String, cx: int, cz: int, rot: int = 0, recipe: String = "", mk: int = 1) -> int:
	var def: DefsFactory3.PartDef = fd.part(type)
	var s: Vector2i = FactoryMap.rotated_size(def, rot)
	var lo: Vector2i = Vector2i(1 << 30, 1 << 30)
	for corner: Vector2i in [
		Vector2i(cx, cz),
		Vector2i(cx + s.x - 1, cz),
		Vector2i(cx, cz + s.y - 1),
		Vector2i(cx + s.x - 1, cz + s.y - 1)
	]:
		var c: Vector2i = corner
		for k: int in turn:
			c = Vector2i(-c.y - 1, c.x)
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
	lo += shift
	return map.add(FactoryMap.Part.make(type, lo.x, lo.y, 0, posmod(rot + turn, 4), recipe, mk))


## Bänder in einer Spalte (+z) von cz0 bis cz1 (einschließlich); gibt die IDs zurück.
func belts_z(cx: int, cz0: int, cz1: int, mk: int = 1) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for cz: int in range(cz0, cz1 + 1):
		out.append(put("belt", cx, cz, 0, "", mk))
	return out


## Bänder in einer Zeile (+x, rot 3) von cx0 bis cx1.
func belts_x(cz: int, cx0: int, cx1: int, mk: int = 1) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for cx: int in range(cx0, cx1 + 1):
		out.append(put("belt", cx, cz, 3, "", mk))
	return out


func build() -> void:
	net = FactoryNet.build(fd, map)
	sim = FactorySim.new(fd, net, map)


## Netz und Simulation nach Änderungen an der Karte nachführen.
func update(changed: PackedInt32Array) -> void:
	net.update(map, changed)
	sim.rebuild(net)


## [param n] Takte; sammelt die Ereignisse in [member events].
func run(n: int) -> void:
	for i: int in n:
		events.append_array(sim.tick())


func count_events(type: String) -> int:
	var n: int = 0
	for e: Dictionary in events:
		if e["type"] == type:
			n += 1 if type == "sale" or type == "jam" or type == "no_power" else e["qty"]
	return n


## Teile-Zahl eines Guts auf allen Segmenten und in den Lagern.
func produced(good: String) -> float:
	var r: Dictionary = sim.rates(600)
	return (r["produced"] as Dictionary).get(good, 0.0)
