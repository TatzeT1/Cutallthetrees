class_name ScreenshotLogistics
extends RefCounted
## Screenshot-Zustände der Logistik in der Welt (M5.11 Teil 1): Argument `--werk=f3logi_<art>`
## (von [ScreenshotWerk] hierher weitergereicht). Die Sägestraße des Demo-Werks ([FactoryDemo])
## läuft mit einem echten [FactoryWorks] (Lkw-Route, Lieferwagen, Schiff) so lange, bis der
## gewünschte Zustand erreicht ist; danach steht die Zeit still.
## - `f3logi_station`  Lieferwagen wird an der Verladestation beladen,
## - `f3logi_route`    Lieferwagen auf der Piste zur Händler-Bucht,
## - `f3logi_bucht`    Händler-Bucht mit entladendem Wagen,
## - `f3logi_hafen`    Überseekai: Schiff liegt, Kran lädt, Kisten warten.

const SPECS: PackedStringArray = ["f3logi_station", "f3logi_route", "f3logi_bucht", "f3logi_hafen"]
const WARM_TICKS: int = 600
const MAX_TICKS: int = 9000


static func handles(spec: String) -> bool:
	return SPECS.has(spec)


static func setup(spec: String, world: GameWorld) -> bool:
	var defs: Defs = GameManager.defs
	var fd: DefsFactory3.Factory3Def = defs.factory3
	var seed_value: int = GameManager.session.state.world_seed
	var demo: FactoryDemo = FactoryDemo.make("saw", fd, ScreenshotWerk.OX, ScreenshotWerk.OZ)
	if demo == null:
		push_error("SCREENSHOT: --werk=%s: Demo-Werk fehlt" % spec)
		return false
	demo.run(WARM_TICKS)
	var w: FactoryWorks = FactoryWorks.new(fd, demo.map)
	w.net = demo.net
	w.sim = demo.core
	var station: FactoryMap.Part = null
	for p: FactoryMap.Part in demo.map.parts_sorted():
		if p.type == "truck_station":
			station = p
	var market: String = "harbor" if spec == "f3logi_hafen" else "trader"
	w.set_route(station.id, market, 2)
	w.set_path(station.id, FactoryLand.route(defs, station, market, seed_value))
	_run_until(spec, demo, w)
	var fw: FactoryWorld = FactoryWorld.new()
	fw.set_origin(world.origin)
	fw.ground = Callable(world.renderer.terrain, "height")
	world.add_child(fw)
	fw.bind(demo.map, demo.core)
	fw.running = false
	fw.logistics.setup(world.renderer.terrain, fd.logistics, seed_value, fd.tick_hz)
	FactoryLink.sync_routes(fw, defs, w, seed_value)
	fw.logistics.set_harbor(spec == "f3logi_hafen")
	if spec == "f3logi_hafen":
		# Eine volle Ladung wartet am Kai, das Schiff hat schon mehrere Container an Bord.
		w.ship.loaded = 200
		w.ship.pending = 100
	fw.logistics.set_ship(w.ship)
	fw.logistics.clock = 0.0
	var cam: Array = _camera(spec, fw, w, station, fd, seed_value)
	ScreenshotFactory._view(
		world, cam[0] as Vector2, cam[1] as Vector2, cam[2] as float, cam[3] as float
	)
	var c: Vector3 = world.rig.camera().global_position
	var eye: Vector3 = Vector3(world.origin.world_x(c), c.y, world.origin.world_z(c))
	fw.items.prepare_all()
	for i: int in 3:
		fw.step(0.0, eye)
	fw.step(0.05, eye)
	fw.step(0.0, eye)
	print("SCREENSHOT: logistik %s: %s ship=%s" % [spec, str(fw.stats()), str(w.ship.to_array())])
	return true


## Rechnet Demo und Fahrzeuge, bis der Zustand der Art [param spec] erreicht ist.
static func _run_until(spec: String, demo: FactoryDemo, w: FactoryWorks) -> void:
	for _i: int in MAX_TICKS:
		demo.tick()
		w.step_vans()
		if _reached(spec, w):
			return


static func _reached(spec: String, w: FactoryWorks) -> bool:
	match spec:
		"f3logi_station":
			for v: FactoryLogistics.Vehicle in w.vans:
				if v.phase == FactoryLogistics.Vehicle.LOADING and v.load_count() >= 20:
					return true
		"f3logi_route":
			for v: FactoryLogistics.Vehicle in w.vans:
				var all: int = v.route.one_way_ticks(w.fd.tick_hz)
				if v.phase == FactoryLogistics.Vehicle.DRIVE_OUT and v.rest * 100 < all * 55:
					return true
		"f3logi_bucht":
			for v: FactoryLogistics.Vehicle in w.vans:
				if v.phase == FactoryLogistics.Vehicle.DRIVE_OUT and v.rest <= 3:
					return true
		"f3logi_hafen":
			return w.ship.phase == FactoryHarbor.LOADING and w.ship.loaded > 0
	return false


## Kamera: [von (x, z), Ziel (x, z), Augenhöhe, Anhebung].
static func _camera(
	spec: String,
	fw: FactoryWorld,
	w: FactoryWorks,
	station: FactoryMap.Part,
	fd: DefsFactory3.Factory3Def,
	seed_value: int
) -> Array:
	var park: Vector2 = FactoryLand.park_point(fd, station)
	var front: Vector2 = FactoryWorks.to_world(
		Vector2(FactoryMap.rotate(Vector2i(0, 1), station.rot))
	)
	match spec:
		"f3logi_station":
			var at: Vector2 = park
			return [at + front.orthogonal() * 13.0 - front * 6.0, at - front * 3.5, 3.0, 1.2]
		"f3logi_route":
			var pose: Array = _first_van_pose(fw, w)
			var pos: Vector3 = pose[0]
			var dir: Vector2 = pose[1]
			var p2: Vector2 = Vector2(pos.x, pos.z)
			return [p2 - dir * 10.0 + dir.orthogonal() * 3.5, p2 + dir * 4.0, 2.6, 0.9]
		"f3logi_bucht":
			var lg: DefsLogistics.LogisticsDef = fd.logistics
			var d: Vector2 = Vector2.from_angle(deg_to_rad(lg.bay_yaw_deg))
			var bay_mid: Vector2 = lg.bay - Vector2(-d.y, d.x) * 3.4
			return [
				bay_mid + Vector2(-d.y, d.x) * 14.0 + d * 8.0, bay_mid + Vector2(0.0, 0.0), 3.4, 1.4
			]
	var q: FactoryHarbor.Quay = FactoryHarbor.quay(seed_value, fd.logistics)
	return [
		q.shore + q.dir * 9.0 - q.along() * 24.0, q.shore + q.dir * 3.0 + q.along() * 2.0, 12.5, 2.0
	]


static func _first_van_pose(fw: FactoryWorld, w: FactoryWorks) -> Array:
	for v: FactoryLogistics.Vehicle in w.vans:
		if v.phase == FactoryLogistics.Vehicle.DRIVE_OUT:
			return fw.vehicles.vehicle_pose(v, 0.0)
	return [Vector3.ZERO, Vector2.RIGHT]
