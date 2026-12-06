class_name RoomBatch
extends RefCounted
## Sammelt Quader und Vierecke je Material und baut daraus ein einziges Mesh (ein Draw-Call je
## Material und Raum). Für die Verkleidung und Requisiten der Basis-Räume ([RoomLook]): viele
## kleine Kästen, ohne je einen Knoten. Quader tragen UVs 0..1 je Seite; die Materialien der Räume
## ([RoomMats]) mappen in Weltkoordinaten und brauchen sie nicht.

const _UV: Array[Vector2] = [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]

var tris: int = 0

var _tools: Dictionary[Material, SurfaceTool] = {}
var _order: Array[Material] = []


func _tool(mat: Material) -> SurfaceTool:
	if not _tools.has(mat):
		var st: SurfaceTool = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[mat] = st
		_order.append(mat)
	return _tools[mat]


## Quader mit Mitte [param c] und Kantenlängen [param size], um die Hochachse um [param yaw]
## gedreht (rad) um seine Mitte.
func box(mat: Material, c: Vector3, size: Vector3, yaw: float = 0.0) -> void:
	var h: Vector3 = size * 0.5
	var b: Basis = Basis(Vector3.UP, yaw)
	var sx: Vector3 = b * Vector3(h.x, 0.0, 0.0)
	var sy: Vector3 = Vector3(0.0, h.y, 0.0)
	var sz: Vector3 = b * Vector3(0.0, 0.0, h.z)
	quad_centered(mat, c + sz, sx, sy)
	quad_centered(mat, c - sz, -sx, sy)
	quad_centered(mat, c + sx, -sz, sy)
	quad_centered(mat, c - sx, sz, sy)
	quad_centered(mat, c + sy, sx, -sz)
	quad_centered(mat, c - sy, sx, sz)


## Viereck um [param c] mit halben Kantenvektoren [param right] und [param up]; die Normale ist
## right × up (zeigt zum Betrachter, wenn right nach rechts und up nach oben zeigt).
func quad_centered(mat: Material, c: Vector3, right: Vector3, up: Vector3) -> void:
	var n: Vector3 = right.cross(up).normalized()
	var st: SurfaceTool = _tool(mat)
	var p: Array[Vector3] = [c - right - up, c + right - up, c + right + up, c - right + up]
	# Godot: Vorderseiten laufen im Uhrzeigersinn.
	for idx: int in [0, 2, 1, 0, 3, 2]:
		st.set_normal(n)
		st.set_uv(_UV[idx])
		st.add_vertex(p[idx])
	tris += 2


## Eine Wandfläche von [param a] nach [param b] (Grundriss, x/z) zwischen den Höhen [param y0] und
## [param y1], Vorderseite zur Seite [param inward] (Vektor in x/z).
func wall_quad(
	mat: Material, a: Vector2, b: Vector2, y0: float, y1: float, inward: Vector2
) -> void:
	var mid: Vector2 = (a + b) * 0.5
	var along: Vector2 = (b - a) * 0.5
	var c: Vector3 = Vector3(mid.x, (y0 + y1) * 0.5, mid.y)
	var right: Vector3 = Vector3(along.x, 0.0, along.y)
	var up: Vector3 = Vector3(0.0, (y1 - y0) * 0.5, 0.0)
	if right.cross(up).dot(Vector3(inward.x, 0.0, inward.y)) < 0.0:
		right = -right
	quad_centered(mat, c, right, up)


## Senkrechte Tafel (Bild, Schild) der Breite [param w] und Höhe [param h] bei [param c], Vorderseite
## in Richtung [param normal] (Vektor in x/z); UVs zeigen das Bild aufrecht.
func panel(mat: Material, c: Vector3, normal: Vector2, w: float, h: float) -> void:
	var n: Vector3 = Vector3(normal.x, 0.0, normal.y).normalized()
	var up: Vector3 = Vector3(0.0, h * 0.5, 0.0)
	var right: Vector3 = up.cross(n).normalized() * (w * 0.5)
	quad_centered(mat, c, right, up)


## Waagerechte Fläche (Boden bei [param up] true, sonst Decke) über dem Rechteck [param r].
func slab(mat: Material, r: Rect2, y: float, facing_up: bool) -> void:
	var c: Vector3 = Vector3(r.get_center().x, y, r.get_center().y)
	var hx: Vector3 = Vector3(r.size.x * 0.5, 0.0, 0.0)
	var hz: Vector3 = Vector3(0.0, 0.0, r.size.y * 0.5)
	if facing_up:
		quad_centered(mat, c, hx, -hz)
	else:
		quad_centered(mat, c, hx, hz)


## Die gesammelten Flächen als ein [MeshInstance3D] unter [param parent]; leert den Sammler.
func flush(parent: Node3D, node_name: String) -> MeshInstance3D:
	if _order.is_empty():
		return null
	var mesh: ArrayMesh = ArrayMesh.new()
	for mat: Material in _order:
		var st: SurfaceTool = _tools[mat]
		st.set_material(mat)
		st.commit(mesh)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.extra_cull_margin = 4.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	_tools.clear()
	_order.clear()
	return mi
