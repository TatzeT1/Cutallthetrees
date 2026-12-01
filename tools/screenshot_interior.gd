class_name ScreenshotInterior
extends RefCounted
## Screenshot-Zustände für begehbare Gebäude (Playtest-Runde 2, Paket W1), gereicht über
## `--hand=<art>:<arg>` an [ScreenshotHand]:
## - `inside:<gebäude>`  im Gebäude (Basislager oder Siedlung, z. B. Admin, SiteOffice) an der
##   Tür innen, Blick in den Raum,
## - `door:<gebäude>`    vor der offenen Tür, Blick hinein,
## - `tower:stairs`      auf dem zweiten Podest des Wachturms, Blick die Treppe hinauf,
## - `tower:top`         oben auf der Plattform, Blick über das Basislager (Blick vom Turm).
## Die Aufnahme läuft vorher echte Bewegungsschritte, damit der Spieler wirklich auf dem Boden
## bzw. der Plattform steht (die Prüfung meldet sonst einen Fehler).


static func setup(kind: String, arg: String, world: GameWorld) -> bool:
	match kind:
		"inside", "door":
			return _setup_inside(world, arg, kind == "door")
		"tower":
			return _setup_tower(world, arg)
	push_error("SCREENSHOT: unbekanntes --hand=%s:%s" % [kind, arg])
	return false


## Gebäudeknoten, Modell im Interior-Kit und Lage [x, y, z, Drehung] (Welt) oder [].
static func building(world: GameWorld, node_name: String) -> Array:
	var fv: FleetView = world.fleet_view
	var n: Node3D = fv.buildings.node_of(node_name)
	var model: String = fv.buildings.interior_model(node_name)
	if n == null:
		n = fv.settlement.node_of(node_name)
		model = fv.settlement.interior_model(node_name)
	if n == null or model == "" or not n.is_visible_in_tree():
		return []
	return [n, model, n.position.x, n.position.y, n.position.z, n.rotation.y]


## Grundriss-Lage (Welt-x/z) und Drehung eines Eintrags aus [method building].
static func at_of(b: Array) -> Vector2:
	var x: float = b[2]
	var z: float = b[4]
	return Vector2(x, z)


static func yaw_of(b: Array) -> float:
	var y: float = b[5]
	return y


static func base_of(b: Array) -> float:
	var y: float = b[3]
	return y


static func _setup_inside(world: GameWorld, node_name: String, at_door: bool) -> bool:
	var b: Array = building(world, node_name)
	if b.is_empty():
		push_error(
			"SCREENSHOT: --hand=inside: Gebäude %s fehlt oder ist nicht begehbar" % node_name
		)
		return false
	var lay: InteriorLayout = InteriorLayout.shared()
	var m: InteriorLayout.Model = lay.model(str(b[1]))
	var at: Vector2 = at_of(b)
	var yaw: float = yaw_of(b)
	# Raummitte: Mitte der Hauptfläche, sonst Modellursprung.
	var main: int = m.walk_names.find("walk_floor")
	var room: Vector2 = Vector2(m.walks[main][0], m.walks[main][1]) if main >= 0 else Vector2.ZERO
	var door: Vector2 = Vector2(m.door.x, m.door.z)
	# Türen zeigen im Modell nach −z (Manifest `door.normal`): hinein geht es nach +z.
	var into: Vector2 = Vector2(0.0, 1.0)
	var start_local: Vector2 = door - into * (4.0 if at_door else 1.6)
	var target_local: Vector2 = door + into * (-2.2 if at_door else 0.9)
	var start: Vector2 = InteriorLayout.to_world(start_local, at, yaw)
	var target: Vector2 = InteriorLayout.to_world(target_local, at, yaw)
	world.teleport(start.x, start.y, 0.0)
	walk_to(world, target, 400)
	# Kleine Räume (Wasserturm: Pumpe in der Mitte): Es genügt, hinter der Türflucht zu stehen.
	var pw: PackedFloat64Array = world.player_world()
	var lz: float = InteriorLayout.to_model(Vector2(pw[0], pw[1]), at, yaw).dot(into)
	var need: float = door.dot(into) + (-3.0 if at_door else 0.3)
	if lz < need:
		push_error("SCREENSHOT: --hand=inside: %s nicht erreicht" % target)
		return false
	var look: Vector2 = InteriorLayout.to_world(room + (room - door).normalized() * 2.0, at, yaw)
	var floor_y: float = base_of(b) + m.floor_y
	if not at_door and absf(world.rig.motion.pos.y - floor_y) > 0.05:
		push_error(
			"SCREENSHOT: --hand=inside: steht nicht auf dem Boden (%.2f)" % world.rig.motion.pos.y
		)
		return false
	_look_at(world, look, world.rig.motion.pos.y + (1.2 if at_door else 1.0))
	print("SCREENSHOT: --hand=inside: %s, Füße %.2f m" % [node_name, world.rig.motion.pos.y])
	return true


static func _setup_tower(world: GameWorld, stage: String) -> bool:
	var b: Array = building(world, "Watchtower")
	if b.is_empty():
		push_error("SCREENSHOT: --hand=tower: Wachturm fehlt (mehr roden, --felled)")
		return false
	var at: Vector2 = at_of(b)
	var yaw: float = yaw_of(b)
	var base_y: float = base_of(b)
	# Treppenweg in Modell-Achsen (wie test_interiors.gd).
	var path: Array[Vector2] = [
		Vector2(-3.0, -2.7),
		Vector2(-0.525, -2.7),
		Vector2(-0.525, -6.3),
		Vector2(0.525, -6.3),
		Vector2(0.525, -2.7),
	]
	if stage == "top":
		(
			path
			. append_array(
				[
					Vector2(-0.525, -2.7),
					Vector2(-0.525, -6.3),
					Vector2(0.525, -6.3),
					Vector2(0.525, -2.7),
					Vector2(0.0, -2.7),
					Vector2(0.0, 0.6),
				]
			)
		)
	var p0: Vector2 = InteriorLayout.to_world(path[0], at, yaw)
	world.teleport(p0.x, p0.y, 0.0)
	for k: int in range(1, path.size()):
		if not walk_to(world, InteriorLayout.to_world(path[k], at, yaw), 600):
			push_error("SCREENSHOT: --hand=tower: Wegpunkt %d nicht erreicht" % k)
			return false
	var feet: float = world.rig.motion.pos.y
	if stage == "top":
		if absf(feet - (base_y + 9.26)) > 0.05:
			push_error("SCREENSHOT: --hand=tower: nicht auf der Plattform (%.2f)" % feet)
			return false
		# Blick vom Turm über das Basislager (Richtung Ursprung), leicht nach unten.
		var d: Vector2 = -at.normalized()
		world.rig.set_look(atan2(-d.x, -d.y) + 0.35, deg_to_rad(-14.0))
	else:
		# Auf Podest 2, Blick den dritten Lauf hinauf.
		var up: Vector2 = InteriorLayout.to_world(Vector2(-0.525, -6.3), at, yaw)
		_look_at(world, up, base_y + 7.4)
	print("SCREENSHOT: --hand=tower:%s, Füße %.2f m über dem Turmfuß" % [stage, feet - base_y])
	return true


## Läuft auf den Weltpunkt (x, z) zu (echte Bewegungsschritte); true, wenn angekommen.
static func walk_to(world: GameWorld, target: Vector2, max_frames: int) -> bool:
	for _i: int in max_frames:
		var pw: PackedFloat64Array = world.player_world()
		var d: Vector2 = target - Vector2(pw[0], pw[1])
		if d.length() < 0.12:
			return true
		world.rig.set_look(atan2(-d.x, -d.y), world.rig.pitch)
		var it: PlayerMotion.Intent = PlayerMotion.Intent.new()
		it.move = Vector2(0.0, 1.0)
		world.rig.move(it, 1.0 / 60.0)
	return false


static func _look_at(world: GameWorld, target: Vector2, y: float) -> void:
	var cam: Vector3 = world.rig.camera().global_position
	var t: Vector3 = world.origin.to_local(target.x, y, target.y)
	var d: Vector3 = t - cam
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
