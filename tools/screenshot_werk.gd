class_name ScreenshotWerk
extends RefCounted
## Screenshot-Zustände der Fabrik F3 in der Welt (M5.9 Teil 2, Paket E): Argument
## `--werk=f3<art>` (von [ScreenshotHand] hierher weitergereicht). Ein Demo-Werk
## ([FactoryDemo]) wird gebaut, einige Hundert Takte vorgerechnet und mit einem
## [FactoryWorld] in die Welt gesetzt; die Zeit steht danach still (Zwischenstand α = 0,5).
## - `f3saw`    Sägestraße, Bretter und Späne auf den Bändern, aus der Nähe,
## - `f3mixed`  gemischtes Band hinter der Zusammenführung,
## - `f3jam`    Stau vor der vollen Säge (Annahme → Säge → Band ins Leere),
## - `f3truck`  Lieferwagen an der Verladestation,
## - `f3150`    sechs Produktionszellen aus 150 m, `f3400` aus 400 m,
## - `f3parts`   Schaureihe der neuen Modelle (Lager klein/groß, Station, Fundament, Hacker,
##   Presse), `f3hall` Lagerhalle, `f3chipper` Hacker, `f3press` Presse (je aus der Nähe),
## - M5.11 Teil 2 (Strom und Holz-Brennstoffe, [FactoryDemoPower], mit Versorgungskreisen
##   [PowerRingsView]): `f3plants` alle Kraftwerke samt Fake-Solar, `f3kiln` Köhlerei mit
##   Brikettpresse und Kohlekraftwerk, `f3pyro` Pyrolyse mit Fackel, Gasometer und Öl-/Gaskraftwerk,
##   `f3throttle` überlastetes Netz (Drosselung sichtbar), `f3mega` Großblock mit 400-m-Kreis.

const SPECS: PackedStringArray = [
	"f3saw",
	"f3mixed",
	"f3jam",
	"f3truck",
	"f3150",
	"f3400",
	"f3parts",
	"f3hall",
	"f3chipper",
	"f3press",
	"f3plants",
	"f3kiln",
	"f3pyro",
	"f3throttle",
	"f3mega"
]
## Spec → Art der Strom-Demo ([FactoryDemoPower]).
const POWER_KINDS: Dictionary = {
	"f3plants": "plants",
	"f3kiln": "kiln",
	"f3pyro": "pyro",
	"f3throttle": "throttle",
	"f3mega": "mega",
}
## Spec → (Demo-Art, Bauteil im Blick).
const SHOWCASE: Dictionary = {
	"f3parts": "",
	"f3hall": "storage_l",
	"f3chipper": "chipper",
	"f3press": "board_press",
}
## Verschiebung der Demo-Karte in Feldern (Betriebsgelände östlich des Basislagers; Welt-z = −y).
## Die Mitte der Säge-Demo liegt bei Welt-z ≈ 110, also im Werksgelände (z 46 … 190), wo
## [SiteKeepout] Stümpfe und Gras ausspart (vorher bei z ≈ 36, halb davor).
const OX: int = 50
const OZ: int = -67
## Strom-Demos: weiter in die Mitte des Werksgeländes (Welt x 88 … 232, z 46 … 190).
const POWER_DX: int = 11
const POWER_DZ: int = 12
const WARM_TICKS: int = 600


static func handles(spec: String) -> bool:
	return SPECS.has(spec) or ScreenshotLogistics.handles(spec)


static func setup(spec: String, world: GameWorld) -> bool:
	if ScreenshotLogistics.handles(spec):
		return ScreenshotLogistics.setup(spec, world)
	var fd: DefsFactory3.Factory3Def = GameManager.defs.factory3
	var kind: String = "jam" if spec == "f3jam" else "saw"
	if spec == "f3150" or spec == "f3400":
		kind = "cells"
	if SHOWCASE.has(spec):
		kind = "parts"
	if POWER_KINDS.has(spec):
		kind = POWER_KINDS[spec]
	var ox: int = OX + POWER_DX if POWER_KINDS.has(spec) else OX
	var oz: int = OZ + POWER_DZ if POWER_KINDS.has(spec) else OZ
	var demo: FactoryDemo = FactoryDemo.make(kind, fd, ox, oz)
	if demo == null:
		push_error("SCREENSHOT: --werk=%s: Demo-Werk fehlt" % spec)
		return false
	demo.run(WARM_TICKS)
	var fw: FactoryWorld = FactoryWorld.new()
	fw.set_origin(world.origin)
	fw.ground = Callable(world.renderer.terrain, "height")
	world.add_child(fw)
	fw.bind(demo.map, demo.core)
	fw.running = false
	var rings: PowerRingsView = null
	if POWER_KINDS.has(spec):
		rings = PowerRingsView.new()
		world.add_child(rings)
		rings.setup(world.origin, fw.ground, fd)
	var ext: Array[float] = demo.extent()
	var a: Array = _camera(spec, Vector2(ext[0], ext[1]))
	if spec == "f3truck":
		a = _truck_camera(demo)
	if SHOWCASE.has(spec) and SHOWCASE[spec] != "":
		a = _showcase_camera(demo, SHOWCASE[spec] as String)
	var from: Vector2 = a[0]
	var target: Vector2 = a[1]
	var eye_h: float = a[2]
	var lift: float = a[3]
	view(world, from, target, eye_h, lift)
	var cam: Vector3 = world.rig.camera().global_position
	var eye: Vector3 = Vector3(world.origin.world_x(cam), cam.y, world.origin.world_z(cam))
	if spec == "f3truck":
		for p: FactoryMap.Part in demo.map.parts_sorted():
			if p.type == "truck_station":
				# Der Wagen steht etwa 10 m vor der Station auf der Straße.
				fw.vehicles.clock = fposmod(7.1 - float(p.id) * 3.7, 26.0)
	if rings != null:
		rings.show_works(demo.map, demo.core.power, from)
	fw.items.prepare_all()
	fw.step(0.0, eye)
	for i: int in 3:
		demo.tick()
	fw.step(0.0, eye)
	demo.tick()
	fw.step(0.05, eye)
	fw.step(0.0, eye)
	print("SCREENSHOT: werk %s: %s" % [spec, str(fw.stats())])
	if rings != null:
		for i: int in demo.core.power.nets().size():
			var info: FactoryPowerReport.NetInfo = FactoryPowerReport.net_info(demo.core.power, i)
			print(
				(
					"SCREENSHOT: netz %d: %s %d %% %d %%"
					% [i, info.state, info.demand_pct, info.phi_pct]
				)
			)
	return true


## Kamera seitlich der Verladestation und des Wagens davor (Wagen steht etwa 10 m vor der Front).
static func _truck_camera(demo: FactoryDemo) -> Array:
	for p: FactoryMap.Part in demo.map.parts_sorted():
		if p.type != "truck_station":
			continue
		var def: DefsFactory3.PartDef = demo.fd.part(p.type)
		var at: Vector2 = FactoryWorks.to_world(Vector2(FactoryMap.center_m(def, p)))
		var fr: Vector2 = FactoryWorks.to_world(Vector2(FactoryMap.rotate(Vector2i(0, 1), p.rot)))
		var mid: Vector2 = at + fr * 9.0
		return [mid + fr.orthogonal() * 16.0 + fr * 2.0, mid, 2.4, 1.0]
	return [Vector2(122.0, -14.0), Vector2(107.0, 4.0), 2.6, 1.0]


## Kamera vor dem ersten Teil der Art [param type] (Front −z), schräg von vorn links.
static func _showcase_camera(demo: FactoryDemo, type: String) -> Array:
	var at: Vector2 = Vector2.ZERO
	for p: FactoryMap.Part in demo.map.parts_sorted():
		if p.type == type:
			at = FactoryWorks.to_world(Vector2(FactoryMap.center_m(demo.fd.part(type), p)))
			break
	return [at + Vector2(-5.0, -9.0), at, 2.4, 1.2]


## Kamera: [von (x, z), Ziel (x, z), Augenhöhe, Anhebung des Ziels].
static func _camera(spec: String, mid: Vector2) -> Array:
	match spec:
		"f3saw":
			return [mid + Vector2(6.0, -12.0), mid + Vector2(-1.0, 0.0), 2.4, 0.5]
		"f3mixed":
			return [mid + Vector2(5.0, -1.0), mid + Vector2(-2.0, 3.0), 2.2, 0.3]
		"f3jam":
			var j: Vector2 = Vector2(float(OX) * 2.0 + 1.0, -(float(OZ) * 2.0 + 12.0))
			return [j + Vector2(10.0, -2.0), j, 2.0, 0.6]
		"f3truck":
			return [Vector2(122.0, -14.0), Vector2(107.0, 4.0), 2.6, 1.0]
		"f3parts":
			return [mid + Vector2(-6.0, -34.0), mid, 6.0, 1.0]
		"f3150":
			return [mid + Vector2(-90.0, 120.0), mid, 10.0, 2.0]
		"f3plants":
			return [mid + Vector2(-6.0, -34.0), mid + Vector2(0.0, 2.0), 6.0, 2.0]
		"f3kiln":
			return [mid + Vector2(17.0, 9.0), mid + Vector2(0.0, 7.0), 5.0, 1.2]
		"f3pyro":
			return [mid + Vector2(14.0, -28.0), mid + Vector2(0.0, 2.0), 9.0, 1.5]
		"f3throttle":
			return [mid + Vector2(4.0, 28.0), mid, 12.0, 1.0]
		"f3mega":
			return [mid + Vector2(-12.0, -30.0), mid + Vector2(6.0, 0.0), 8.0, 4.0]
		_:
			return [mid + Vector2(-270.0, 290.0), mid, 30.0, 2.0]


## Kamera bei [param from] (Welt-x/z) in [param height] m Augenhöhe, Blick auf [param target]
## ([param lift] m über Grund).
static func view(
	world: GameWorld, from: Vector2, target: Vector2, height: float, lift: float
) -> void:
	world.rig.set_flying(height > ViewEnvelope.EYE_HEIGHT + 0.01)
	world.teleport(from.x, from.y, 0.0)
	world.rig.set_height(height)
	world.renderer.flush()
	world.sync(true)
	var cam: Vector3 = world.rig.camera().global_position
	var t: Vector3 = world.origin.to_local(target.x, 0.0, target.y)
	t.y = world.renderer.ground_y(t) + lift
	var d: Vector3 = t - cam
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
