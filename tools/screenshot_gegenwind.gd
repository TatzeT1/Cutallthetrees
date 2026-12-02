class_name ScreenshotGegenwind
extends RefCounted
## Screenshot-Zustände des Gegenwinds (M6 Teil 2), `--hand=gegenwind:<art>` (Zustände
## `gegenwind_*`): Die Störungen werden von Hand in den Spielstand gelegt (die Zeit steht), die
## Darstellung ([IncidentView]) zeigt sie. Arten:
## - `protest`  Transparente und Absperrung vor der Annahme des Demo-Werks,
## - `baum`     umgestürzter Baum auf dem Zubringerband der Säge,
## - `affen`    Affen mit Kiste am Lager,
## - `strom`    Funken an der Säge nach einem Blitzschlag (mit `--sky=nacht,gewitter`),
## - `brand`    Waldbrand zwischen Hand-Poltern auf der Rodung.
## Das Demo-Werk ist dasselbe wie bei `--werk=f3saw` ([ScreenshotWerk]).

const WERK_ARTS: PackedStringArray = ["protest", "baum", "affen", "strom"]
## Brand: Mitte, Radius (m) und Hand-Polter in der Nähe (Welt-x, Welt-z).
const FIRE_AT: Vector2 = Vector2(-26.0, 46.0)
const FIRE_R_M: float = 8.5
## Kamera: 22 m versetzt (Welt-z +) zur Brandmitte, 5 m hoch (Blick auf die Front, Wald am Horizont;
## nicht mehr auf dem Betriebsgelände, dessen helle Fläche den Vordergrund füllte).
const FIRE_CAM: Vector4 = Vector4(-6.0, 22.0, 5.0, 2.5)
const PILES: Array[Vector3] = [
	Vector3(-14.0, 38.0, 16.0), Vector3(-36.0, 52.0, 12.0), Vector3(-24.0, 30.0, 9.0)
]


static func handles(art: String) -> bool:
	return WERK_ARTS.has(art) or art == "brand"


static func prepare_state(art: String, st: GameState) -> void:
	if WERK_ARTS.has(art):
		ScreenshotFactory.prepare_state("f3saw", st)
		return
	ScreenshotFactory.restore()
	var h: DefsProgress.HaulersDef = GameManager.defs.progress.haulers
	for sp: Vector3 in PILES:
		for k: int in roundi(sp.z):
			var code: int = HandLogs.code(k % 3, false)
			st.progress.piles.add_hand_log(
				code,
				HandLogs.to_cm(sp.x + float(k % 3) * 0.25),
				HandLogs.to_cm(sp.y),
				"hand",
				st.sim_tick,
				h
			)


static func setup(art: String, world: GameWorld) -> bool:
	if art == "brand":
		return _fire(world)
	if not ScreenshotWerk.setup("f3saw", world):
		return false
	var fw: FactoryWorld = _factory_world(world)
	if fw == null:
		push_error("SCREENSHOT: --hand=gegenwind:%s: kein Demo-Werk" % art)
		return false
	var fd: DefsFactory3.Factory3Def = GameManager.defs.factory3
	match art:
		"baum":
			return _belt_tree(world, fw, fd)
		"affen":
			return _monkeys(world, fw, fd)
		"protest":
			return _protest(world, fw, fd)
		"strom":
			return _outage(world, fw, fd)
	return false


static func _factory_world(world: GameWorld) -> FactoryWorld:
	var found: FactoryWorld = null
	for c: Node in world.get_children():
		if c is FactoryWorld and (c as FactoryWorld).map != null:
			found = c as FactoryWorld
	return found


static func _part(fw: FactoryWorld, type: String) -> FactoryMap.Part:
	for p: FactoryMap.Part in fw.map.parts_sorted():
		if p.type == type:
			return p
	return null


## Störung der Art [param kind] an [param at] (Weltmeter) in die Liste legen.
static func _inject(kind: String, part: int, at: Vector2, r_cm: int = 0, q: int = 0) -> void:
	var st: GameState = GameManager.session.state
	var kd: DefsIncidents.KindDef = GameManager.defs.incidents.kind(kind)
	var n: IncidentState.Incident = IncidentState.Incident.new()
	n.id = st.incidents.next_id
	st.incidents.next_id += 1
	n.kind = kind
	n.part = part
	n.x_cm = roundi(at.x * 100.0)
	n.z_cm = roundi(at.y * 100.0)
	n.left = kd.max_ticks()
	n.hits = kd.hits
	n.r_cm = r_cm
	n.q = q
	n.power = 1000 if kind == "fire" else 0
	st.incidents.list.append(n)


static func _front(_fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> Vector2:
	return FactoryWorks.to_world(Vector2(FactoryMap.rotate(Vector2i(0, 1), p.rot)))


static func _center(fd: DefsFactory3.Factory3Def, p: FactoryMap.Part) -> Vector2:
	return IncidentTarget.center(fd.part(p.type), p)


static func _belt_tree(world: GameWorld, fw: FactoryWorld, fd: DefsFactory3.Factory3Def) -> bool:
	var saw: FactoryMap.Part = _part(fw, "sawmill")
	if saw == null:
		return false
	var at: Vector2 = IncidentTarget.feed_point(fd, fd.part(saw.type), saw)
	_inject("tree_fall", saw.id, at, 0, IncidentTarget.yaw_q(fd, saw, true))
	var fr: Vector2 = _front(fd, saw)
	ScreenshotFactory._view(world, at - fr * 4.5 + fr.orthogonal() * 9.0, at, 3.0, 0.7)
	return true


static func _monkeys(world: GameWorld, fw: FactoryWorld, fd: DefsFactory3.Factory3Def) -> bool:
	var store: FactoryMap.Part = _part(fw, "storage_s")
	if store == null:
		return false
	var fr: Vector2 = _front(fd, store)
	var at: Vector2 = _center(fd, store) + fr * 3.4
	_inject("monkeys", store.id, at, 0, IncidentTarget.yaw_q(fd, store, false))
	ScreenshotFactory._view(world, at + fr * 3.6 + fr.orthogonal() * 4.0, at, 1.9, 0.7)
	return true


static func _protest(world: GameWorld, fw: FactoryWorld, fd: DefsFactory3.Factory3Def) -> bool:
	var intake: FactoryMap.Part = _part(fw, "intake")
	if intake == null:
		return false
	var fr: Vector2 = _front(fd, intake)
	var at: Vector2 = _center(fd, intake) - fr * 8.0
	_inject("protest", intake.id, at, 0, IncidentTarget.yaw_q(fd, intake, false))
	ScreenshotFactory._view(world, at - fr * 7.0 + fr.orthogonal() * 3.0, at, 1.9, 1.2)
	return true


static func _outage(world: GameWorld, fw: FactoryWorld, fd: DefsFactory3.Factory3Def) -> bool:
	var saw: FactoryMap.Part = _part(fw, "sawmill")
	if saw == null:
		return false
	var at: Vector2 = _center(fd, saw)
	_inject("storm", saw.id, at)
	var fr: Vector2 = _front(fd, saw)
	ScreenshotFactory._view(world, at + fr * 8.0 + fr.orthogonal() * 8.0, at, 2.4, 1.8)
	return true


static func _fire(world: GameWorld) -> bool:
	_inject("fire", -1, FIRE_AT, roundi(FIRE_R_M * 100.0))
	ScreenshotFactory._view(
		world, FIRE_AT + Vector2(FIRE_CAM.x, FIRE_CAM.y), FIRE_AT, FIRE_CAM.z, FIRE_CAM.w
	)
	return true
