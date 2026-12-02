class_name FactoryPadView
extends Node3D
## Planierte Flächen in der Welt (M5.11 Teil 3): je Rechteck der [FactoryPads] eine ebene Erdplatte
## auf der Zielhöhe mit vier Böschungsstreifen ([FactoryPadMesh], dieselben Zahlen wie die
## Begehbarkeit in [FactoryFloors]). Ein Mesh für alle Flächen, ohne Schatten, neu gebaut nur, wenn
## sich [member FactoryPads.rev] ändert. Das Gelände selbst bleibt unverändert (Shader, Wald).

const DIRT: Color = Color(0.43, 0.33, 0.23)
const DIRT_TOP: Color = Color(0.5, 0.4, 0.29)
## Die Platte liegt knapp über der Zielhöhe, damit kein Gelände-Zacken durchsticht.
const LIFT: float = 0.03
## Senkrechte Schürze am Außenrand der Böschung (m).
const APRON: float = 1.2

var pads: FactoryPads = null
## Geländehöhe (x, z) → m ohne Flächen (für die Außenkante der Böschung).
var terrain: Callable = Callable()

var _rev: int = -1
var _mi: MeshInstance3D = null
var _mat_top: StandardMaterial3D = StandardMaterial3D.new()
var _mat_side: StandardMaterial3D = StandardMaterial3D.new()


func _init() -> void:
	name = "Pads"
	_mat_top.albedo_color = DIRT_TOP
	_mat_side.albedo_color = DIRT


func bind(p_pads: FactoryPads, p_terrain: Callable) -> void:
	pads = p_pads
	terrain = p_terrain
	_rev = -1


## Pro Bild: baut neu, wenn sich die Flächen geändert haben.
func update() -> void:
	if pads == null or pads.rev == _rev:
		return
	_rev = pads.rev
	if _mi != null:
		_mi.queue_free()
		_mi = null
	if pads.count() == 0:
		return
	var top: SurfaceTool = SurfaceTool.new()
	top.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side: SurfaceTool = SurfaceTool.new()
	side.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r: PackedInt32Array in pads.rows:
		_add_pad(top, side, r)
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, top.commit_to_arrays())
	mesh.surface_set_material(0, AssetMeshes.toon_scene_material(_mat_top))
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, side.commit_to_arrays())
	mesh.surface_set_material(1, AssetMeshes.toon_scene_material(_mat_side))
	_mi = MeshInstance3D.new()
	_mi.name = "PadMesh"
	_mi.mesh = mesh
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)


func _add_pad(top: SurfaceTool, side: SurfaceTool, r: PackedInt32Array) -> void:
	var rect: Rect2 = FactoryPadMesh.rect_of(r)
	var y: float = float(r[4]) * 0.01 + LIFT
	var x0: float = rect.position.x
	var x1: float = rect.end.x
	var z0: float = rect.position.y
	var z1: float = rect.end.y
	_quad(
		top,
		Vector3(x0, y, z0),
		Vector3(x1, y, z0),
		Vector3(x1, y, z1),
		Vector3(x0, y, z1),
		Vector3.UP
	)
	for s: Dictionary in FactoryPadMesh.skirts(rect, float(r[4]) * 0.01, terrain):
		var c: Vector2 = s["center"]
		var h: Vector2 = s["half"]
		var gx: float = s["gx"]
		var gz: float = s["gz"]
		var hout: float = s["hout"] + LIFT
		var pts: Array[Vector3] = [
			Vector3(c.x - h.x, 0.0, c.y - h.y),
			Vector3(c.x + h.x, 0.0, c.y - h.y),
			Vector3(c.x + h.x, 0.0, c.y + h.y),
			Vector3(c.x - h.x, 0.0, c.y + h.y),
		]
		# Höhe: an der Innenkante y, an der Außenkante hout (die Steigung zeigt nach innen).
		for i: int in pts.size():
			var v: Vector3 = pts[i]
			var inner: bool = (
				(gx > 0.0 and v.x > c.x)
				or (gx < 0.0 and v.x < c.x)
				or (gz > 0.0 and v.z > c.y)
				or (gz < 0.0 and v.z < c.y)
			)
			pts[i].y = y if inner else hout
		_quad(side, pts[0], pts[1], pts[2], pts[3], Vector3.UP)
		# Senkrechte Schürze an der Außenkante.
		var out_dir: Vector3 = Vector3(-signf(gx), 0.0, -signf(gz))
		var p0: Vector3 = Vector3.ZERO
		var p1: Vector3 = Vector3.ZERO
		if gz != 0.0:
			var zz: float = c.y - h.y if gz > 0.0 else c.y + h.y
			p0 = Vector3(c.x - h.x, hout, zz)
			p1 = Vector3(c.x + h.x, hout, zz)
		else:
			var xx: float = c.x - h.x if gx > 0.0 else c.x + h.x
			p0 = Vector3(xx, hout, c.y - h.y)
			p1 = Vector3(xx, hout, c.y + h.y)
		var drop: Vector3 = Vector3(0.0, -APRON, 0.0)
		_quad(side, p0, p1, p1 + drop, p0 + drop, out_dir)


## Viereck a-b-c-d, so gewickelt, dass die Normale zu [param hint] zeigt.
func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3) -> void:
	var n: Vector3 = (b - a).cross(c - a).normalized()
	var order: Array[Vector3] = [a, b, c, a, c, d]
	# Godot: Vorderseiten laufen im Uhrzeigersinn, von außen gesehen.
	if n.dot(hint) < 0.0:
		n = -n
	else:
		order = [a, c, b, a, d, c]
	for v: Vector3 in order:
		st.set_normal(n)
		st.add_vertex(v)
