class_name MachineExtrasView
extends Node3D
## Maschinen-Statisten im Diorama (M5 Teil B): Pick-ups, Holz-Lkw, Bulldozer, Harvester,
## Holzpolter und Betriebshof (Kenney Car Kit, Kenney Nature Kit und Farm Buildings, eigene
## Modelle, CC0), dazu Rauchsäulen der „kontrollierten“ Brandrodung (prozedural).
##
## Welche Arten es gibt, steht in `data/asset_map.json` (`machine_extras`); wie viele zu
## sehen sind und wo sie stehen, rechnet [MachineExtras] (reine Logik) aus Produzenten-
## bestand, Aufstiegsstufe und Rodungsradius. Hier werden nur Instanzen gesetzt:
## - verschmolzene Paket-Modelle: ein MultiMesh je Art und Modell (Instanzen = Höchstzahl,
##   sichtbar = Anzahl), Toon-Material der Asset-Schicht;
## - Szenen mit Animation: kleine Pools, die Animation läuft in Schleife;
## - Rauchsäulen: prozedurales Mesh als MultiMesh.
## Neu gesetzt wird nur, wenn sich Anzahl, Stufe oder Rodungsradius (> 3 %) ändern, und
## seit M5.5 (freie Welt), wenn die Kamera weit gelaufen ist: Positionen sind lokal zum
## [WorldOrigin], die Erdkrümmung zählt ab der Kamera.

## Erdradius wie im Boden-Shader (Statisten stehen auf der Kugel).
const EARTH_RADIUS: float = ForestRenderer.EARTH_RADIUS
## Schatten werfen die Statisten nur in Bodennähe (Stufe 1–2, wie die Sonne, Plan 3.4).
const SHADOW_STAGES: int = 2
## Relative Änderung des Rodungsradius, ab der neu platziert wird.
const RHO_EPS: float = 0.03
const FLOATS: int = 20
## Ab so viel Kamerabewegung (m) werden Lage und Krümmung neu gesetzt.
const CAMERA_STEP: float = 60.0
var kinds: Array[MachineExtras.Kind] = []
var pattern: ClearingPattern = null
## Render-Ursprung (gleitend); Standard: Welt-Ursprung.
var origin: WorldOrigin = WorldOrigin.new()
## Gelände (M5.5 Teil 2): Statisten stehen auf der Geländehöhe; null = eben.
var terrain: Terrain = null
## Sichtbare Statisten je Art (zuletzt gesetzt).
var shown: PackedInt32Array = PackedInt32Array()

var _map: AssetMap = null
## Je Art: Array der MultiMeshInstance3D (eine je Rolle) bzw. leer bei Szenen.
var _mmis: Array[Array] = []
## Je Art: Pool der Szenen-Instanzen (Mechs).
var _scenes: Array[Array] = []
var _stage: int = -1
var _rho: float = -1.0
var _time: float = 0.0
var _cam_wx: float = 0.0
var _cam_wz: float = 0.0
var _placed_wx: float = INF
var _placed_wz: float = INF
var _smoke_mesh: ArrayMesh = null


## Baut alle Instanz-Container für die Arten der Asset-Schicht [param map] auf dem Muster
## [param p_pattern] (ohne sichtbare Instanzen).
func build(map: AssetMap, p_pattern: ClearingPattern) -> void:
	_map = map
	pattern = p_pattern
	kinds = map.machine_extras
	for c: Node in get_children():
		c.queue_free()
	_mmis.clear()
	_scenes.clear()
	shown.resize(kinds.size())
	shown.fill(0)
	for ki: int in kinds.size():
		var k: MachineExtras.Kind = kinds[ki]
		var list: Array[MultiMeshInstance3D] = []
		var pool: Array[Node3D] = []
		if k.procedural != "":
			list.append(_make_mmi(_procedural_mesh(k.procedural), k.cap, "%s" % k.id))
		else:
			for ri: int in k.roles.size():
				var role: AssetMap.Role = map.role(k.roles[ri])
				if role != null and role.mode == "scene":
					list.append(null)
				else:
					var mesh: Mesh = AssetMeshes.mesh_for(k.roles[ri], map)
					var cap: int = ceili(float(k.cap) / float(k.roles.size()))
					list.append(_make_mmi(mesh, cap, "%s_%d" % [k.id, ri]))
		_mmis.append(list)
		_scenes.append(pool)


## Setzt die Statisten: [param counts] je Art ([method MachineExtras.counts]), Stufe
## [param stage] (0-basiert), Rodungsradius [param rho] (m).
func update(counts: PackedInt32Array, stage: int, rho: float) -> void:
	if pattern == null or counts.size() != kinds.size():
		return
	var same_rho: bool = _rho > 0.0 and absf(rho - _rho) <= _rho * RHO_EPS
	var moved: bool = (
		Vector2(_cam_wx - _placed_wx, _cam_wz - _placed_wz).length() > CAMERA_STEP
		if is_finite(_placed_wx)
		else true
	)
	if counts == shown and stage == _stage and same_rho and not moved:
		return
	_placed_wx = _cam_wx
	_placed_wz = _cam_wz
	if is_inf(rho) or not rho > 0.0:
		counts = PackedInt32Array()
		counts.resize(kinds.size())
		counts.fill(0)
	_stage = stage
	_rho = rho
	for ki: int in kinds.size():
		_apply_kind(ki, counts[ki], stage, rho)
	shown = counts.duplicate()


## Kamera (lokal) für Lage und Erdkrümmung; das nächste [method update] setzt neu, wenn sie
## weit genug gelaufen ist.
func follow(eye: Vector3) -> void:
	_cam_wx = origin.world_x(eye)
	_cam_wz = origin.world_z(eye)


## Der Render-Ursprung wurde verlagert: beim nächsten [method update] neu setzen.
func shift_origin(_delta: Vector3) -> void:
	_placed_wx = INF
	_placed_wz = INF


## Sichtbare Statisten insgesamt (Tests, Benchmark).
func visible_count() -> int:
	var total: int = 0
	for n: int in shown:
		total += n
	return total


## Dreiecke aller sichtbaren Statisten (Leistungsbudget).
func visible_triangles() -> int:
	var total: int = 0
	for ki: int in _mmis.size():
		for mmi: MultiMeshInstance3D in _mmis[ki]:
			if mmi != null and mmi.visible:
				var tris: int = AssetMeshes.triangle_count(mmi.multimesh.mesh)
				total += tris * mmi.multimesh.visible_instance_count
		for n: Node3D in _scenes[ki]:
			if n.visible:
				for mi: Node in n.find_children("*", "MeshInstance3D", true, false):
					total += AssetMeshes.triangle_count((mi as MeshInstance3D).mesh)
	return total


func _process(delta: float) -> void:
	_time += delta


func _apply_kind(ki: int, n: int, stage: int, rho: float) -> void:
	var k: MachineExtras.Kind = kinds[ki]
	var spots: Array[MachineExtras.Spot] = MachineExtras.place(k, ki, n, stage, pattern, rho)
	var per_role: Array[Array] = []
	for _ri: int in maxi(_mmis[ki].size(), 1):
		per_role.append([])
	for s: MachineExtras.Spot in spots:
		(per_role[mini(s.role_index, per_role.size() - 1)] as Array).append(s)
	var shadows: bool = stage < SHADOW_STAGES
	for ri: int in _mmis[ki].size():
		var mmi: MultiMeshInstance3D = _mmis[ki][ri]
		var list: Array = per_role[ri]
		if mmi == null:
			_apply_scenes(ki, ri, list)
			continue
		var mm: MultiMesh = mmi.multimesh
		var cnt: int = mini(list.size(), mm.instance_count)
		for i: int in cnt:
			mm.set_instance_transform(i, _transform(k, list[i] as MachineExtras.Spot))
		mm.visible_instance_count = cnt
		mmi.visible = cnt > 0
		mmi.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if shadows
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)


func _transform(k: MachineExtras.Kind, s: MachineExtras.Spot) -> Transform3D:
	var r: float = Vector2(s.pos.x - _cam_wx, s.pos.y - _cam_wz).length()
	var y: float = s.lift - MachineExtras.ground_drop(r, EARTH_RADIUS)
	if terrain != null:
		y += terrain.height(s.pos.x, s.pos.y)
	var b: Basis = Basis(Vector3.UP, s.heading + k.yaw_offset)
	b = b.scaled(Vector3.ONE * s.scale)
	return Transform3D(b, Vector3(s.pos.x - origin.x, y, s.pos.y - origin.z))


## Szenen-Rolle: Pool füllen und Instanzen an die Plätze stellen.
func _apply_scenes(ki: int, ri: int, list: Array) -> void:
	var k: MachineExtras.Kind = kinds[ki]
	var role: AssetMap.Role = _map.role(k.roles[ri])
	var pool: Array = _scenes[ki]
	var mine: Array[Node3D] = []
	for n: Node3D in pool:
		if n.get_meta("role_index", -1) == ri:
			mine.append(n)
	while mine.size() < list.size():
		var inst: Node3D = _instantiate(role)
		if inst == null:
			return
		inst.set_meta("role_index", ri)
		add_child(inst)
		pool.append(inst)
		mine.append(inst)
	for i: int in mine.size():
		var node: Node3D = mine[i]
		node.visible = i < list.size()
		if node.visible:
			var s: MachineExtras.Spot = list[i]
			var base: float = node.get_meta("unit_scale", 1.0)
			var t: Transform3D = _transform(k, s)
			var turn: Basis = Basis(Vector3.UP, deg_to_rad(role.yaw_deg))
			node.transform = Transform3D((t.basis * turn).scaled(Vector3.ONE * base), t.origin)


## Szene einer Rolle mit laufender Animation; auf die Rollenhöhe normiert.
func _instantiate(role: AssetMap.Role) -> Node3D:
	if role == null or not ResourceLoader.exists(role.model):
		return null
	var packed: PackedScene = load(role.model) as PackedScene
	if packed == null:
		return null
	var n: Node3D = packed.instantiate() as Node3D
	AssetMeshes.toonify(n)
	var top: float = 0.0
	for mi: Node in n.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi as MeshInstance3D
		if m.mesh != null:
			top = maxf(top, m.mesh.get_aabb().end.y)
	n.set_meta("unit_scale", role.height_m / maxf(top, 1e-3))
	var players: Array[Node] = n.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty() and role.animation != "":
		var ap: AnimationPlayer = players[0] as AnimationPlayer
		if ap.has_animation(role.animation):
			ap.get_animation(role.animation).loop_mode = Animation.LOOP_LINEAR
			ap.play(role.animation)
			ap.seek(randf() * ap.current_animation_length, true)
	return n


func _make_mmi(mesh: Mesh, cap: int, node_name: String) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = maxi(cap, 1)
	for i: int in mm.instance_count:
		mm.set_instance_color(i, Color.WHITE)
		mm.set_instance_custom_data(i, Color.WHITE)
	mm.visible_instance_count = 0
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.visible = false
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	return mmi


func _procedural_mesh(kind_name: String) -> ArrayMesh:
	if kind_name != "smoke":
		push_warning("MachineExtrasView: unbekannte prozedurale Art '%s'" % kind_name)
	if _smoke_mesh == null:
		_smoke_mesh = smoke_mesh()
	return _smoke_mesh


## Rauchsäule (Einheitsgröße: 60 m hoch): Feuer am Fuß, darüber aufsteigende, weiche
## Rauchschwaden, die abdriften und sich auflösen ([FireFx]; Paket Q, M4 – vorher gestapelte
## Kugeltürme, alle gleich).
static func smoke_mesh() -> ArrayMesh:
	return FireFx.smoke_mesh()
