class_name IncidentView
extends Node3D
## Darstellung des Gegenwinds (M6 Teil 2, `docs/HOLZWIRTSCHAFT.md` 17.4): liest die offenen
## Störungen
## der Partie ([IncidentState]) und stellt je Störung einen Knoten in die Welt: umgestürzter Baum
## auf dem Band, Protest mit Zaun und Pavillon, Affen mit Kiste im Lager, Tiere auf der Zufahrt,
## Waldbrand (Flammen, Rauch, Licht; Budget: [constant FireLayout.FRONT_MAX] Gruppen und
## [constant IncidentProps.SMOKE_MAX] Säulen je Brand), Funken am ausgefallenen Netz. Behebbare
## Störungen tragen einen schwebenden Pfeil. Reine Optik: die Lage rechnet der Kern, die Knoten
## werden jedes Bild aus den Weltmetern neu in den Render-Ursprung gelegt (kein Zufall, keine
## Wirkung).
## [method pick] liefert der Taste E (Blickstrahl) die Störung unter dem Fadenkreuz.

## Weiter als so viele Meter sieht man die Figuren nicht (Brände: [constant FIRE_FAR_M]).
const NEAR_M: float = 450.0
const FIRE_FAR_M: float = 3000.0
## Kugel um eine Störung für den Blickstrahl: Radius (m) und Höhe der Mitte über dem Boden.
const PICK_R: float = 1.9
const PICK_H: float = 1.0
const PICK_R_FIRE_MAX: float = 6.0
## Radius, ab dem ein Brand neu aufgebaut wird (m), damit nicht jedes Bild Knoten entstehen.
const FIRE_STEP_M: float = 0.7

## Gezeigte Störungen des letzten Bildes (Tests, Screenshots).
var shown: int = 0

var _world: GameWorld = null
var _actors: Dictionary[int, Node3D] = {}
var _fire_r: Dictionary[int, float] = {}
var _time: float = 0.0
var _delta: float = 0.0


func setup(w: GameWorld) -> void:
	_world = w
	name = "IncidentView"


func _process(delta: float) -> void:
	_time += delta
	_delta = delta
	if _world == null or not GameManager.is_running():
		_clear_all()
		return
	var st: IncidentState = GameManager.session.state.incidents
	var cam: Vector3 = _world.rig.camera().global_position
	var seen: Dictionary[int, bool] = {}
	shown = 0
	for n: IncidentState.Incident in st.list:
		var kd: DefsIncidents.KindDef = GameManager.defs.incidents.kind(n.kind)
		if kd == null:
			continue
		seen[n.id] = true
		var a: Node3D = _actors.get(n.id, null)
		if a == null:
			a = _make(n)
			if a == null:
				continue
			_actors[n.id] = a
			add_child(a)
		_place(n, a, cam, kd)
	for id: int in _actors.keys():
		if not seen.has(id):
			_actors[id].queue_free()
			_actors.erase(id)
			_fire_r.erase(id)


func _clear_all() -> void:
	for id: int in _actors:
		_actors[id].queue_free()
	_actors.clear()
	_fire_r.clear()
	shown = 0


func _make(n: IncidentState.Incident) -> Node3D:
	var out: Node3D = null
	match n.kind:
		"tree_fall":
			out = _with_marker(IncidentProps.trunk(n.id), 2.4)
		"protest":
			out = _with_marker(IncidentProps.banners(n.id), IncidentProps.MARKER_H)
		"monkeys":
			out = _with_marker(IncidentProps.monkeys(n.id), 2.2)
		"animals":
			out = _with_marker(IncidentProps.animals(n.id), 2.2)
		"fire":
			_fire_r[n.id] = float(n.r_cm) * 0.01
			out = IncidentProps.fire(n.id, float(n.r_cm) * 0.01, _ground_fn(n))
		"storm":
			out = IncidentProps.sparks()
	return out


## Geländehöhe relativ zum Anker des Brandes für lokales (x, z).
func _ground_fn(n: IncidentState.Incident) -> Callable:
	var at: Vector2 = n.at_m()
	return func(x: float, z: float) -> float:
		var base: Vector3 = _world.origin.to_local(at.x, 0.0, at.y)
		var y0: float = _world.renderer.ground_y(base)
		return _world.renderer.ground_y(base + Vector3(x, 0.0, z)) - y0


func _with_marker(root: Node3D, h: float) -> Node3D:
	var mk: MeshInstance3D = IncidentProps.marker()
	mk.position = Vector3(0.0, h, 0.0)
	mk.set_meta("h", h)
	root.add_child(mk)
	return root


## Ebenenhöhe des Teils, an dem die Störung hängt (0 am Boden, bei Brand und Polter).
func _level_m(n: IncidentState.Incident) -> float:
	if n.part < 0 or n.kind == "fire":
		return 0.0
	var w: FactoryWorks = GameManager.session.state.works
	var part: FactoryMap.Part = w.map.part(n.part) if w != null else null
	if part == null:
		return 0.0
	return IncidentTarget.height_m(w.fd, part)


func _place(n: IncidentState.Incident, a: Node3D, cam: Vector3, kd: DefsIncidents.KindDef) -> void:
	var at: Vector2 = n.at_m()
	var p: Vector3 = _world.origin.to_local(at.x, 0.0, at.y)
	p.y = _world.renderer.ground_y(p) + _level_m(n)
	a.position = p
	var far: float = FIRE_FAR_M if n.kind == "fire" else NEAR_M
	a.visible = p.distance_to(cam) < far
	if not a.visible:
		return
	shown += 1
	if n.kind != "fire" and n.kind != "storm":
		a.rotation.y = float(n.q) * PI * 0.5 + float(n.id % 3 - 1) * 0.1
		if n.kind == "protest":
			# Die Gruppe blickt vom Werk weg zum Publikum (Zaun am Werk, Figuren davor).
			a.rotation.y += PI
	_animate(n, a, kd)


func _animate(n: IncidentState.Incident, a: Node3D, kd: DefsIncidents.KindDef) -> void:
	var mk: Node3D = a.get_node_or_null("Marker") as Node3D
	if mk != null:
		mk.visible = kd.is_clearable()
		mk.rotation.y = _time * 1.8
		var h: float = mk.get_meta("h", 2.4)
		mk.position.y = h + sin(_time * 3.0 + float(n.id)) * 0.12
	match n.kind:
		"protest":
			for k: int in ProtestSet.PERSONS:
				var who: Node3D = a.get_node_or_null("Person%d" % k) as Node3D
				if who != null:
					CrewFigures.advance(who, _delta)
		"monkeys":
			for k: int in 3:
				var mo: Node3D = a.get_node_or_null("Monkey%d" % k) as Node3D
				if mo != null:
					mo.position.y = absf(sin(_time * 2.6 + float(k) * 2.0)) * 0.22
		"fire":
			var r: float = float(n.r_cm) * 0.01
			var shown_r: float = _fire_r.get(n.id, r)
			if absf(r - shown_r) >= FIRE_STEP_M:
				_fire_r[n.id] = r
				IncidentProps.resize_fire(a, n.id, r, _ground_fn(n))
			var glow: OmniLight3D = a.get_node_or_null("Glow") as OmniLight3D
			if glow != null:
				var base: float = glow.get_meta("base", 3.0)
				glow.light_energy = base * (0.85 + 0.3 * sin(_time * 9.0 + float(n.id)))
		"storm":
			var beacon: Node3D = a.get_node_or_null("Beacon") as Node3D
			if beacon != null:
				beacon.visible = fmod(_time, 1.0) < 0.55
			var g: OmniLight3D = a.get_node_or_null("Glow") as OmniLight3D
			if g != null:
				var base_g: float = g.get_meta("base", 2.5)
				g.light_energy = base_g * maxf(0.0, sin(_time * 23.0)) * maxf(0.0, sin(_time * 5.0))


## Störung unter dem Blickstrahl ([param from], [param dir] normiert, lokal): [id, Abstand] oder
## leer. Nur sichtbare, behebbare Störungen in [param max_t] Meter Strahllänge.
func pick(from: Vector3, dir: Vector3, max_t: float) -> Array:
	if _world == null or not GameManager.is_running():
		return []
	var best: Array = []
	var best_t: float = max_t
	for n: IncidentState.Incident in GameManager.session.state.incidents.list:
		var a: Node3D = _actors.get(n.id, null)
		if a == null or not a.visible:
			continue
		var kd: DefsIncidents.KindDef = GameManager.defs.incidents.kind(n.kind)
		if kd == null or not kd.is_clearable():
			continue
		var r: float = PICK_R
		if n.kind == "fire":
			r = clampf(float(n.r_cm) * 0.01, 0.0, PICK_R_FIRE_MAX) + PICK_R
		var t: float = Interaction.ray_sphere(from, dir, a.position + Vector3(0.0, PICK_H, 0.0), r)
		if t >= 0.0 and t < best_t:
			best_t = t
			best = [n.id, t]
	return best


## Ein Knoten je Störung (Tests).
func actor_count() -> int:
	return _actors.size()
