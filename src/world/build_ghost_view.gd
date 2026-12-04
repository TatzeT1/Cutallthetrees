class_name BuildGhostView
extends Node3D
## Ghost des Bau-Modus in der Welt (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.3): die Teile der
## Vorschau ([BuildPreview]) als durchscheinende Modelle (ohne Modell: Quader mit Kanten), grün
## wenn gültig und rot wenn nicht, dazu Port-Pfeile (Kegel: Eingang spitz ins Teil, Ausgang spitz
## hinaus), grüne Marken an den Stellen, an denen das Teil einrasten würde, ein Pfosten an der
## ersten unzulässigen Zelle, rote Opfer beim Abriss, das Rechteck von Abriss und Blaupause und
## (Fabrik-Umbau Paket A) die Port-Pfeile der Teile im Umkreis, solange das Band-Werkzeug gewählt
## ist: freie Ports kräftig, belegte blass. Der Tutorial-Marker ist entfallen (der Parameter
## [param marker] bleibt und wird leer gelassen). Reine Ansicht: liest nur die Vorschau;
## Weltkoordinaten werden über den
## [WorldOrigin] in lokale umgerechnet. Quader und Kanten kommen aus einem Pool (kein Anlegen
## und Freigeben im Bild).

const COLOR_OK: Color = Color(0.25, 0.9, 0.4, 1.0)
const COLOR_BAD: Color = Color(1.0, 0.36, 0.3, 1.0)
const COLOR_DEMOLISH: Color = Color(1.0, 0.3, 0.22, 1.0)
const COLOR_RECT: Color = Color(1.0, 0.82, 0.25, 1.0)
const COLOR_LINK: Color = Color(0.4, 1.0, 0.35, 1.0)
const COLOR_IN: Color = Color(0.45, 0.78, 1.0, 1.0)
const COLOR_OUT: Color = Color(1.0, 0.72, 0.25, 1.0)
const COLOR_MARKER: Color = Color(1.0, 0.9, 0.3, 1.0)
const FILL_ALPHA: float = 0.4
## Deckkraft der Pfeile an belegten Ports (freie: 0,95).
const ARROW_ALPHA_USED: float = 0.28
## Deckkraft der Modelle (halbtransparent, grün/rot nach Gültigkeit).
const MODEL_ALPHA: float = 0.55
## Höchstzahl gezeichneter Teile (Fundament-Flächen bis 16 × 16 = 256).
const MAX_BOXES: int = 300
## Pfosten der ersten unzulässigen Zelle und des Tutorial-Markers (m).
const POST_HEIGHT: float = 3.2
const MARKER_HEIGHT: float = 7.0

var origin: WorldOrigin = WorldOrigin.new()
var terrain: Terrain = null
var fd: DefsFactory3.Factory3Def = null
## Gezeichnete Quader (Tests).
var boxes_shown: int = 0
## Gezeichnete Modelle statt Quader (Tests).
var models_shown: int = 0

var _fills: Array[MeshInstance3D] = []
var _edges: Array[MeshInstance3D] = []
var _cones: Array[MeshInstance3D] = []
var _dots: Array[MeshInstance3D] = []
var _posts: Array[MeshInstance3D] = []
var _models: Array[MeshInstance3D] = []
var _model_meshes: Dictionary[String, Mesh] = {}
var _unit_box: BoxMesh = BoxMesh.new()
var _line_box: ArrayMesh = null
var _cone: CylinderMesh = CylinderMesh.new()
var _sphere: SphereMesh = SphereMesh.new()
var _mats: Dictionary[int, StandardMaterial3D] = {}
var _line_mats: Dictionary[int, StandardMaterial3D] = {}
var _used_boxes: int = 0
var _used_cones: int = 0
var _used_dots: int = 0
var _used_posts: int = 0
var _used_models: int = 0
var _pads: FactoryPads = null


func _init() -> void:
	name = "BuildGhost"
	_unit_box.size = Vector3.ONE
	_line_box = _make_line_box()
	_cone.top_radius = 0.0
	_cone.bottom_radius = 0.28
	_cone.height = 0.6
	_cone.radial_segments = 10
	_cone.rings = 1
	_sphere.radius = 0.22
	_sphere.height = 0.44
	_sphere.radial_segments = 10
	_sphere.rings = 5
	visible = false


func setup(p_origin: WorldOrigin, p_terrain: Terrain, p_fd: DefsFactory3.Factory3Def) -> void:
	origin = p_origin
	terrain = p_terrain
	fd = p_fd


## Zeigt die Vorschau [param pv]; [param marker] = {cell, type} eines Markers (leer = keiner),
## [param hover] = Teil im Fadenkreuz (−1 keins), [param works] liefert den Bestand für Abriss,
## [param ports] = Teile, deren Port-Pfeile gezeigt werden (leer = keine).
func show_preview(
	pv: BuildPreview.Result,
	works: FactoryWorks,
	marker: Dictionary,
	hover: int,
	ports: PackedInt32Array = PackedInt32Array()
) -> void:
	_used_boxes = 0
	_used_cones = 0
	_used_dots = 0
	_used_posts = 0
	_used_models = 0
	_pads = works.pads if works != null else null
	if fd == null or terrain == null:
		visible = false
		return
	visible = true
	var ground: Callable = _ground
	match pv.kind:
		BuildPreview.KIND_DEMOLISH:
			_rect(pv.rect, pv.cell.z, COLOR_DEMOLISH, ground)
			for p: FactoryMap.Part in pv.parts:
				_box(BuildPick.part_box(fd, p, ground), COLOR_DEMOLISH)
		BuildPreview.KIND_COPY:
			_rect(pv.rect, pv.cell.z, COLOR_RECT, ground)
		BuildPreviewGround.KIND_CLEAR:
			_rect(pv.rect, 0, COLOR_OK if pv.ok else COLOR_BAD, ground)
		BuildPreviewGround.KIND_LEVEL:
			_level_plate(pv, COLOR_OK if pv.ok else COLOR_BAD)
		BuildPreview.KIND_NONE:
			pass
		_:
			var color: Color = COLOR_OK if pv.ok else COLOR_BAD
			for i: int in pv.parts.size():
				# Band: Teile vor der ersten unzulässigen Stelle grün, ab dort rot.
				var part_color: Color = color
				if not pv.ok and pv.bad_index >= 0 and i < pv.bad_index:
					part_color = COLOR_OK
				_part(pv.parts[i], part_color, ground)
			if pv.kind in [BuildPreview.KIND_BELT, BuildPreview.KIND_BELT_START]:
				for sn: Dictionary in pv.snaps:
					_snap_port(works, sn, ground)
			if pv.kind == BuildPreview.KIND_PASTE:
				_rect(pv.rect, pv.cell.z, color, ground)
			if not pv.ok and pv.reason != "" and pv.kind != BuildPreview.KIND_NONE:
				_post(pv.cell, COLOR_BAD, ground, POST_HEIGHT)
			for l: FactoryBuild.Link in pv.links:
				_link(works, l, ground)
	if hover >= 0 and pv.kind != BuildPreview.KIND_DEMOLISH and works != null:
		var h: FactoryMap.Part = works.map.part(hover)
		if h != null:
			_edge_only(BuildPick.part_box(fd, h, ground), COLOR_MARKER)
	if works != null and not ports.is_empty():
		_port_arrows(works, ports, hover, ground)
	var mt: String = marker.get("type", "")
	if mt != "":
		var c: Vector2i = marker["cell"]
		_post(Vector3i(c.x, c.y, 0), COLOR_MARKER, ground, MARKER_HEIGHT)
	_finish()


func hide_all() -> void:
	visible = false
	boxes_shown = 0
	models_shown = 0


func _ground(wx: float, wz: float) -> float:
	return FactoryFloors.ground_at(_pads, terrain.height, wx, wz)


func _part(p: FactoryMap.Part, color: Color, ground: Callable) -> void:
	var def: DefsFactory3.PartDef = fd.part(p.type)
	if def == null:
		return
	var box: AABB = BuildPick.part_box(fd, p, ground)
	var mesh: Mesh = _model_mesh(def, p)
	if mesh != null and _used_models < MAX_BOXES:
		_model(p, mesh, color, ground)
		# Nur die Grundfläche als flache Platte, damit das Raster lesbar bleibt.
		_box(AABB(box.position, Vector3(box.size.x, 0.1, box.size.z)), color)
	else:
		_box(box, color)
	if def.is_belt():
		# Flussrichtung: ein Kegel obenauf (Front = Drehung der Spitze).
		var dir: Vector2i = FactoryBuild.dir_of(p.rot)
		var c: Vector3 = box.get_center() + Vector3(0.0, box.size.y * 0.5 + 0.15, 0.0)
		_cone_at(c, Vector3(dir.x, 0.0, -dir.y), COLOR_OUT)
		return
	for port: FactoryNet.Port in FactoryNet.ports_of(fd, p):
		_port(port, box, ground)


## Echtes Modell des Teils (null, wenn es keins gibt: dann zeichnet der Quader).
func _model_mesh(def: DefsFactory3.PartDef, p: FactoryMap.Part) -> Mesh:
	if def.model == "":
		return null
	var mirror: bool = FactoryGeo.mirrored(p.type)
	var key: String = "%s|%s" % [def.model, mirror]
	if _model_meshes.has(key):
		return _model_meshes[key]
	var m: Mesh = null
	if FactoryMeshes.exists(def.model):
		m = FactoryMeshes.mesh(def.model, "mirror" if mirror else "", 0.0)
	_model_meshes[key] = m
	return m


## Modell [param mesh] von [param p] an der Stelle, an der [FactoryPartsView] es zeichnet.
func _model(p: FactoryMap.Part, mesh: Mesh, color: Color, ground: Callable) -> void:
	var xf: Transform3D = FactoryGeo.model_xf(fd, p, FactoryGeo.foot_y(fd, p, ground))
	var mi: MeshInstance3D = _take(_models, _used_models, mesh)
	_used_models += 1
	mi.mesh = mesh
	mi.material_override = _mat_for(color, MODEL_ALPHA)
	var o: Vector3 = xf.origin
	mi.transform = Transform3D(xf.basis, origin.to_local(o.x, o.y, o.z))


## Pfeile der Ports aller Teile in [param ids] (und des Teils im Fadenkreuz): Eingang blau, Ausgang
## orange, frei kräftig und belegt blass; offene Bandenden und -anfänge zeigen ihren Pfeil ebenso.
func _port_arrows(works: FactoryWorks, ids: PackedInt32Array, hover: int, ground: Callable) -> void:
	var list: PackedInt32Array = ids.duplicate()
	if hover >= 0 and not list.has(hover):
		list.append(hover)
	for id: int in list:
		var p: FactoryMap.Part = works.map.part(id)
		var def: DefsFactory3.PartDef = fd.part(p.type) if p != null else null
		if def == null or def.is_structure():
			continue
		var box: AABB = BuildPick.part_box(fd, p, ground)
		if def.is_belt():
			_belt_end_arrows(works.map, p, box)
			continue
		for port: FactoryNet.Port in FactoryNet.ports_of(fd, p):
			var free: bool = BuildPick.port_free(works.map, p, port)
			_port(port, box, ground, 0.95 if free else ARROW_ALPHA_USED)


## Pfeil am offenen Ende (Ausgang, orange) bzw. offenen Anfang (Eingang, blau) eines Bandstücks.
func _belt_end_arrows(map: FactoryMap, p: FactoryMap.Part, box: AABB) -> void:
	if not BuildBeltLink.is_flat_belt(p):
		return
	var top: Vector3 = box.get_center() + Vector3(0.0, box.size.y * 0.5 + 0.35, 0.0)
	if BuildBeltLink.is_open_end(map, p):
		var o: Vector2i = BuildBeltLink.out_dir(p)
		var h: Vector3 = Vector3(o.x, 0.0, -o.y)
		_cone_at(top + h * 1.3, h, COLOR_OUT, 0.95)
	if BuildBeltLink.is_open_start(map, p):
		var i: Vector2i = BuildBeltLink.in_dir(p)
		var hi: Vector3 = Vector3(i.x, 0.0, -i.y)
		_cone_at(top - hi * 1.3, hi, COLOR_IN, 0.95)


func _port(port: FactoryNet.Port, box: AABB, ground: Callable, alpha: float = 0.95) -> void:
	var wp: Vector2 = FactoryWorks.to_world(Vector2(port.pos.x, port.pos.y))
	var wx: float = wp.x
	var wz: float = wp.y
	var wy: float = ground.call(box.get_center().x, box.get_center().z) + float(port.pos.z) / 100.0
	var n: Vector3 = Vector3(port.normal.x, 0.0, -port.normal.y)
	var at: Vector3 = Vector3(wx, wy, wz) + n * 0.3
	# Eingang: Spitze ins Teil; Ausgang: Spitze hinaus.
	_cone_at(at, -n if port.is_input else n, COLOR_IN if port.is_input else COLOR_OUT, alpha)


## Eingerasteter Port eines Bandanfangs oder -endes: Pfeil in Portfarbe und eine pulsierende Kugel.
func _snap_port(works: FactoryWorks, sn: Dictionary, ground: Callable) -> void:
	if works == null:
		return
	var other: FactoryMap.Part = works.map.part(sn["id"] as int)
	if other == null:
		return
	var cell: Vector2i = sn["cell"] as Vector2i
	var is_in: bool = sn["input"] as bool
	for port: FactoryNet.Port in FactoryNet.ports_of(fd, other):
		if port.is_input != is_in or FactoryBuild.outside_cell(port) != cell:
			continue
		var box: AABB = BuildPick.part_box(fd, other, ground)
		_port(port, box, ground)
		var lp: Vector2 = FactoryWorks.to_world(Vector2(port.pos.x, port.pos.y))
		var wy: float = (
			ground.call(box.get_center().x, box.get_center().z) + float(port.pos.z) / 100.0
		)
		var pulse: float = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.008)
		_dot(Vector3(lp.x, wy + 0.1, lp.y), COLOR_IN if is_in else COLOR_OUT, 0.6 + 0.8 * pulse)
		return


func _link(works: FactoryWorks, l: FactoryBuild.Link, ground: Callable) -> void:
	if works == null:
		return
	var other: FactoryMap.Part = works.map.part(l.part_id)
	if other == null:
		return
	for port: FactoryNet.Port in FactoryNet.ports_of(fd, other):
		if port.name == l.peer_port:
			var box: AABB = BuildPick.part_box(fd, other, ground)
			var wy: float = (
				ground.call(box.get_center().x, box.get_center().z) + float(port.pos.z) / 100.0
			)
			var lp: Vector2 = FactoryWorks.to_world(Vector2(port.pos.x, port.pos.y))
			_dot(Vector3(lp.x, wy, lp.y), COLOR_LINK)


func _rect(r: Rect2i, lvl: int, color: Color, ground: Callable) -> void:
	var wr: Rect2 = FactoryWorks.rect_world(r.position.x, r.position.y, r.size)
	var x0: float = wr.position.x
	var z0: float = wr.position.y
	var w: float = wr.size.x
	var d: float = wr.size.y
	var y: float = ground.call(x0 + w * 0.5, z0 + d * 0.5) + float(fd.level_height_cm(lvl)) / 100.0
	_box(AABB(Vector3(x0, y, z0), Vector3(w, 0.25, d)), color)


## Planieren: Platte auf der Zielhöhe über dem Rechteck.
func _level_plate(pv: BuildPreview.Result, color: Color) -> void:
	var wr: Rect2 = FactoryWorks.rect_world(pv.rect.position.x, pv.rect.position.y, pv.rect.size)
	var y: float = float(pv.height_cm) * 0.01
	_box(AABB(Vector3(wr.position.x, y, wr.position.y), Vector3(wr.size.x, 0.15, wr.size.y)), color)
	if not pv.ok and pv.reason != "":
		_post(pv.cell, COLOR_BAD, _ground, POST_HEIGHT)


func _post(cell: Vector3i, color: Color, ground: Callable, height: float) -> void:
	var wc: Vector2 = FactoryWorks.cell_world(cell.x, cell.y)
	var x: float = wc.x
	var z: float = wc.y
	var y: float = ground.call(x, z) + float(fd.level_height_cm(cell.z)) / 100.0
	var mi: MeshInstance3D = _take(_posts, _used_posts, _unit_box)
	_used_posts += 1
	mi.material_override = _mat_for(color, 0.55)
	mi.transform = Transform3D(
		Basis.from_scale(Vector3(0.5, height, 0.5)), origin.to_local(x, y + height * 0.5, z)
	)


func _box(box: AABB, color: Color) -> void:
	if _used_boxes >= MAX_BOXES:
		return
	var i: int = _used_boxes
	_used_boxes += 1
	var xf: Transform3D = Transform3D(
		Basis.from_scale(box.size),
		origin.to_local(box.get_center().x, box.get_center().y, box.get_center().z)
	)
	var f: MeshInstance3D = _take(_fills, i, _unit_box)
	f.material_override = _mat_for(color, FILL_ALPHA)
	f.transform = xf
	var e: MeshInstance3D = _take(_edges, i, _line_box)
	e.material_override = _line_mat_for(color)
	e.transform = xf


## Nur die Kanten (Teil im Fadenkreuz: Hervorhebung ohne Füllung).
func _edge_only(box: AABB, color: Color) -> void:
	if _used_boxes >= MAX_BOXES:
		return
	var i: int = _used_boxes
	_used_boxes += 1
	var xf: Transform3D = Transform3D(
		Basis.from_scale(box.size * 1.04),
		origin.to_local(box.get_center().x, box.get_center().y, box.get_center().z)
	)
	var f: MeshInstance3D = _take(_fills, i, _unit_box)
	f.material_override = _mat_for(color, 0.0)
	f.transform = xf
	var e: MeshInstance3D = _take(_edges, i, _line_box)
	e.material_override = _line_mat_for(color)
	e.transform = xf


func _cone_at(at: Vector3, heading: Vector3, color: Color, alpha: float = 0.95) -> void:
	var mi: MeshInstance3D = _take(_cones, _used_cones, _cone)
	_used_cones += 1
	mi.material_override = _mat_for(color, alpha)
	var dir: Vector3 = heading.normalized()
	var q: Quaternion = (
		Quaternion(Vector3.UP, dir)
		if dir.dot(Vector3.UP) > -0.999
		else Quaternion(Vector3.RIGHT, PI)
	)
	mi.transform = Transform3D(Basis(q), origin.to_local(at.x, at.y, at.z))


func _dot(at: Vector3, color: Color, size: float = 1.0) -> void:
	var mi: MeshInstance3D = _take(_dots, _used_dots, _sphere)
	_used_dots += 1
	mi.material_override = _mat_for(color, 0.95)
	mi.transform = Transform3D(
		Basis.IDENTITY.scaled(Vector3.ONE * size), origin.to_local(at.x, at.y, at.z)
	)


func _finish() -> void:
	boxes_shown = _used_boxes
	models_shown = _used_models
	for i: int in _models.size():
		_models[i].visible = i < _used_models
	for i: int in _fills.size():
		_fills[i].visible = i < _used_boxes
	for i: int in _edges.size():
		_edges[i].visible = i < _used_boxes
	for i: int in _cones.size():
		_cones[i].visible = i < _used_cones
	for i: int in _dots.size():
		_dots[i].visible = i < _used_dots
	for i: int in _posts.size():
		_posts[i].visible = i < _used_posts


## Instanz [param i] aus dem Pool (wird bei Bedarf angelegt).
func _take(pool: Array[MeshInstance3D], i: int, mesh: Mesh) -> MeshInstance3D:
	while pool.size() <= i:
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.mesh = mesh
		add_child(mi)
		pool.append(mi)
	return pool[i]


func _mat_for(color: Color, alpha: float) -> StandardMaterial3D:
	var key: int = int(color.to_rgba32()) ^ (roundi(alpha * 100.0) << 40)
	if _mats.has(key):
		return _mats[key]
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = (
		BaseMaterial3D.TRANSPARENCY_ALPHA if alpha < 0.99 else BaseMaterial3D.TRANSPARENCY_DISABLED
	)
	m.albedo_color = Color(color, alpha)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	m.render_priority = 8
	_mats[key] = m
	return m


func _line_mat_for(color: Color) -> StandardMaterial3D:
	var key: int = int(color.to_rgba32())
	if _line_mats.has(key):
		return _line_mats[key]
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.disable_fog = true
	m.no_depth_test = true
	m.render_priority = 9
	_line_mats[key] = m
	return m


## 12 Kanten des Einheitsquaders (Mitte im Ursprung).
static func _make_line_box() -> ArrayMesh:
	var h: float = 0.5
	var c: Array[Vector3] = []
	for i: int in 8:
		c.append(Vector3(h if i & 1 else -h, h if i & 2 else -h, h if i & 4 else -h))
	var pairs: Array[Vector2i] = [
		Vector2i(0, 1),
		Vector2i(2, 3),
		Vector2i(4, 5),
		Vector2i(6, 7),
		Vector2i(0, 2),
		Vector2i(1, 3),
		Vector2i(4, 6),
		Vector2i(5, 7),
		Vector2i(0, 4),
		Vector2i(1, 5),
		Vector2i(2, 6),
		Vector2i(3, 7),
	]
	var verts: PackedVector3Array = []
	for pr: Vector2i in pairs:
		verts.append(c[pr.x])
		verts.append(c[pr.y])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	return m
