class_name ScreenshotWerk
extends RefCounted
## Screenshot-Zustände der Fabrik F3 in der Welt (M5.9 Teil 2, Paket E): Argument
## `--werk=f3<art>` (von [ScreenshotFactory] hierher weitergereicht). Ein Demo-Werk
## ([FactoryDemo]) wird gebaut, einige Hundert Takte vorgerechnet und mit einem
## [FactoryWorld] in die Welt gesetzt; die Zeit steht danach still (Zwischenstand α = 0,5).
## - `f3saw`    Sägestraße, Bretter und Späne auf den Bändern, aus der Nähe,
## - `f3mixed`  gemischtes Band hinter der Zusammenführung,
## - `f3jam`    Stau vor der vollen Säge (Annahme → Säge → Band ins Leere),
## - `f3truck`  Lieferwagen an der Verladestation,
## - `f3150`    sechs Produktionszellen aus 150 m, `f3400` aus 400 m.

const SPECS: PackedStringArray = ["f3saw", "f3mixed", "f3jam", "f3truck", "f3150", "f3400"]
## Verschiebung der Demo-Karte in Feldern (Betriebsgelände östlich des Basislagers).
const OX: int = 50
const OZ: int = -30
const WARM_TICKS: int = 600


static func handles(spec: String) -> bool:
	return SPECS.has(spec)


static func setup(spec: String, world: GameWorld) -> bool:
	var fd: DefsFactory3.Factory3Def = GameManager.defs.factory3
	var kind: String = "jam" if spec == "f3jam" else "saw"
	if spec == "f3150" or spec == "f3400":
		kind = "cells"
	var demo: FactoryDemo = FactoryDemo.make(kind, fd, OX, OZ)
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
	var ext: Array[float] = demo.extent()
	var a: Array = _camera(spec, Vector2(ext[0], ext[1]))
	var from: Vector2 = a[0]
	var target: Vector2 = a[1]
	var eye_h: float = a[2]
	var lift: float = a[3]
	ScreenshotFactory._view(world, from, target, eye_h, lift)
	var cam: Vector3 = world.rig.camera().global_position
	var eye: Vector3 = Vector3(world.origin.world_x(cam), cam.y, world.origin.world_z(cam))
	if spec == "f3truck":
		for p: FactoryMap.Part in demo.map.parts_sorted():
			if p.type == "truck_station":
				# Der Wagen steht etwa 10 m vor der Station auf der Straße.
				fw.vehicles.clock = fposmod(7.1 - float(p.id) * 3.7, 26.0)
	fw.items.prepare_all()
	fw.step(0.0, eye)
	for i: int in 3:
		demo.tick()
	fw.step(0.0, eye)
	demo.tick()
	fw.step(0.05, eye)
	fw.step(0.0, eye)
	print("SCREENSHOT: werk %s: %s" % [spec, str(fw.stats())])
	return true


## Kamera: [von (x, z), Ziel (x, z), Augenhöhe, Anhebung des Ziels].
static func _camera(spec: String, mid: Vector2) -> Array:
	match spec:
		"f3saw":
			return [mid + Vector2(6.0, 12.0), mid + Vector2(-1.0, 0.0), 2.4, 0.5]
		"f3mixed":
			return [mid + Vector2(5.0, 1.0), mid + Vector2(-2.0, -3.0), 2.2, 0.3]
		"f3jam":
			var j: Vector2 = Vector2(float(OX) * 2.0 + 1.0, float(OZ) * 2.0 + 12.0)
			return [j + Vector2(10.0, 2.0), j, 2.0, 0.6]
		"f3truck":
			return [Vector2(122.0, 14.0), Vector2(107.0, -4.0), 2.6, 1.0]
		"f3150":
			return [mid + Vector2(-90.0, 120.0), mid, 10.0, 2.0]
		_:
			return [mid + Vector2(-270.0, 290.0), mid, 30.0, 2.0]
