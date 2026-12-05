class_name CrewPlace
extends RefCounted
## Lage und Animation der Maschinen der Belegschaft (Harvester, Bulldozer, Bulldozer-Paare mit
## Kette) und die Motor-Schleifen für die [CrewView] (ausgelagert in Playtest-Runde 2, A2,
## Dateigrenze). Fahrzeuge stehen mit allen vier Aufstandspunkten auf dem Gelände
## ([CrewPose.vehicle]) und behalten aus großer Höhe eine Mindestgröße ([CrewPose.min_scale]).


## Maschinen-Szenen (Harvester, Bulldozer) und Kettenpaare.
static func machines(v: CrewView, dt: float) -> void:
	var near_chain: Array[Transform3D] = []
	var far_chain: Array[Transform3D] = []
	for id: int in v._order:
		var m: CrewView.Member = v._members[id]
		match m.unit.kind:
			CrewPlan.Kind.HARVESTER, CrewPlan.Kind.BULLDOZER:
				_vehicle(v, m, dt)
			CrewPlan.Kind.CHAIN:
				var segs: Array[Transform3D] = CrewChains.place_member(v, m, dt)
				if m.dist < CrewChains.NEAR_CHAIN_M:
					near_chain.append_array(segs)
				else:
					far_chain.append_array(segs)
	v._fill_mm(v._chain_mm, near_chain)
	v._fill_mm(v._chain_far_mm, far_chain)


static func _vehicle(v: CrewView, m: CrewView.Member, dt: float) -> void:
	if m.node == null:
		return
	var visible_now: bool = m.dist < CrewPlan.MACHINE_RANGE
	m.node.visible = visible_now
	if not visible_now:
		return
	var p: Vector2 = m.task.pos
	var push: float = 0.0
	if m.unit.kind == CrewPlan.Kind.BULLDOZER and m.task.state == CrewTask.State.WORK:
		# Das Schild drückt: kleines Vor und Zurück im Takt.
		push = sin(m.task.cycle_phase() * TAU) * 0.35
	var fwd: Vector2 = Vector2(-sin(m.task.heading), -cos(m.task.heading))
	var q: Vector2 = p + fwd * push
	# Räder bzw. Ketten auf dem Gelände: Höhe und Neigung aus den vier Aufstandspunkten.
	var dims: Vector3 = machine_dims(m.unit.kind)
	var pose: Vector3 = CrewPose.vehicle(v._ground_fn(), q, m.task.heading, dims.x, dims.y)
	var b: Basis = VehiclePose.basis(m.task.heading, Vector2(pose.y, pose.z))
	var base_scale: Vector3 = m.node.get_meta("base_scale", m.node.scale)
	m.node.set_meta("base_scale", base_scale)
	var sc: float = CrewPose.min_scale(m.dist, dims.z, v._fov, v._view_px)
	m.node.transform = Transform3D(
		b * Basis.from_scale(base_scale * sc), v._local(q.x, pose.x, q.y)
	)
	# Eigene Modelle (M5.5b): Harvester mit Rückezug, Bulldozer mit Schild (0c.5).
	var near: bool = m.dist < CrewMachines.ANIM_RANGE
	if m.unit.kind == CrewPlan.Kind.HARVESTER:
		CrewMachines.animate_harvester(m.node, m.task.state, m.task.cycles, dt, near)
	elif m.unit.kind == CrewPlan.Kind.BULLDOZER:
		CrewFigures.play(m.node, CrewMachines.bulldozer_anim(m.task.state))
		if near:
			CrewFigures.advance(m.node, dt)


## Abstand der Aufstandspunkte (Länge, Breite) und größte Ausdehnung (m) der Maschinen.
static func machine_dims(kind: CrewPlan.Kind) -> Vector3:
	if kind == CrewPlan.Kind.BULLDOZER:
		return Vector3(4.2, 3.0, 5.8)
	# Kettenbagger (2026-12-05): Kettenlänge 3,9 m, Spur 2,24 m, größte Ausdehnung 6,8 m.
	return Vector3(3.9, 2.2, 6.8)


## 3D-Schleifen an den nächsten arbeitenden Kettensägen und Maschinen.
static func audio(v: CrewView) -> void:
	var cands: Array[Array] = []
	for m: CrewView.Member in v._members.values():
		if m.dist > CrewView.LOOP_RANGE or v.blocked:
			continue
		var kind: String = ""
		match m.unit.kind:
			CrewPlan.Kind.SAWYER:
				kind = "saw" if m.task.state == CrewTask.State.WORK else ""
			CrewPlan.Kind.HARVESTER:
				kind = "buzz" if m.task.state == CrewTask.State.WORK else "motor"
			CrewPlan.Kind.BULLDOZER:
				kind = "motor"
			CrewPlan.Kind.CHAIN:
				kind = "motor"
		if kind != "":
			cands.append(
				[m.dist, kind, v._local(m.task.pos.x, v._ground(m.task.pos) + 1.0, m.task.pos.y)]
			)
	cands.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as float) < (b[0] as float))
	var pos: Array[Vector3] = []
	var kinds: PackedStringArray = PackedStringArray()
	for c: Array in cands.slice(0, AudioManager.CREW_LOOPS):
		kinds.append(c[1] as String)
		pos.append(c[2] as Vector3)
	AudioManager.set_crew_loops(pos, kinds)
