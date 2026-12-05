class_name FactoryBench
extends RefCounted
## Werks-Szenarien des Benchmarks (M5.9 Teil 2, Paket E): `factory_walk` (Spieler läuft durch ein
## Werk mit 300 Maschinen) und `factory_max` (600 Maschinen, rund 40.000 Teile) mit dem
## Demo-Werk ([FactoryDemo]) in der neuen Werksansicht ([FactoryWorld]); die Simulation läuft in
## Echtzeit mit, ihre Kosten stecken also in den Bildzeiten.

const OX: int = 60
const OZ: int = -60
const WARM_TICKS: int = 1500
const NODE_NAME: String = "FactoryWorld"


## Entfernt ein altes Benchmark-Werk.
static func clear(world: GameWorld) -> void:
	var old: Node = world.get_node_or_null(NODE_NAME)
	if old != null:
		world.remove_child(old)
		old.queue_free()


## Baut das Werk [param kind] ("walk" oder "max") und gibt den Standort zurück: Mitte (max)
## oder Westtor (Laufen).
static func attach(world: GameWorld, kind: String, walking: bool) -> Vector2:
	clear(world)
	# R4-06: Im Benchmark können die Defs noch fehlen (wie in BuildMode.setup).
	var defs: Defs = GameManager.defs if GameManager.defs != null else Defs.load_file()
	var fd: DefsFactory3.Factory3Def = defs.factory3
	var demo: FactoryDemo = FactoryDemo.make(kind, fd, OX, OZ)
	var fw: FactoryWorld = FactoryWorld.new()
	demo.run(WARM_TICKS)
	fw.demo = demo
	fw.set_origin(world.origin)
	fw.ground = Callable(world.renderer.terrain, "height")
	world.add_child(fw)
	fw.bind(demo.map, demo.core)
	var e: Array[float] = demo.extent()
	if walking:
		# Westtor, in Höhe der Säge-Zeile der dritten Zellenreihe.
		var row: int = 2
		return Vector2(e[0] - e[2] * 0.5 - 8.0, -float(OZ + row * FactoryDemo.CELL_H + 19) * 2.0)
	# Mitten in einer Zelle neben dem Sägewerk: viele Bänder und Teile in Sichtweite.
	var col: int = 7
	return Vector2(
		float(OX + col * FactoryDemo.CELL_W + 3) * 2.0,
		-float(OZ + 5 * FactoryDemo.CELL_H + 19) * 2.0
	)


## Rechnet einen Schritt am Standort und druckt die Kennzahlen (Dummy-Renderer zählt keine
## Dreiecke; die Messung mit echtem Fenster steht in der BENCH-Zeile).
static func report(world: GameWorld, id: String) -> void:
	var fw: FactoryWorld = world.get_node_or_null(NODE_NAME) as FactoryWorld
	if fw == null:
		return
	var cam: Vector3 = world.rig.camera().global_position
	var eye: Vector3 = Vector3(world.origin.world_x(cam), cam.y, world.origin.world_z(cam))
	fw.items.prepare_all()
	fw.step(0.1, eye)
	fw.demo.tick()
	fw.step(0.1, eye)
	var s: Dictionary = fw.stats()
	var line: String = (
		"BENCH_FACTORY: %s Teile %d, Dreiecke %s (Schatten %s), Flächen %s, Instanzen %s, "
		% [id, fw.map.count(), s["tris"], s["shadow"], s["draws"], s["instances"]]
	)
	line += "Teile auf Bändern %d/%d, Rauch %s" % [s["items_full"], s["items_box"], s["smoke"]]
	print(line)
