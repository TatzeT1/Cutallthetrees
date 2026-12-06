class_name CasinoWalls
extends RefCounted
## Innenverkleidung des Kasinos über den Hallenwänden: dunkle Holzvertäfelung bis Brusthöhe,
## darüber petrolfarbene Tapete, Messingleisten an Sockel, Brüstung und Decke. Türöffnungen
## (Lücken in der Wand) bleiben frei. Kleine Kästen aus Primitiven, gebaut von [CasinoStation].

const WOOD: Color = Color(0.17, 0.085, 0.05)
const PAPER: Color = Color(0.03, 0.22, 0.26)
const BRASS: Color = Color(0.82, 0.62, 0.22)
## Abstand der Verkleidung von der Wand (m) und ihre Dicke.
const INSET: float = 0.18
const THICK: float = 0.08
const WAINSCOT_H: float = 1.25
const GAP_PAD_M: float = 0.15


## Verkleidung für den Raum [param room] (Weltrechteck) mit Deckenhöhe [param h] unter
## [param parent]; [param gaps] sind Türöffnungen (Weltrechtecke der Türfelder).
static func build(parent: Node3D, room: Rect2, h: float, gaps: Array[Rect2]) -> void:
	var x0: float = room.position.x + INSET
	var x1: float = room.end.x - INSET
	var z0: float = room.position.y + INSET
	var z1: float = room.end.y - INSET
	# Süd- und Nordwand laufen in x, West- und Ostwand in z.
	_wall(parent, h, z0, x0, x1, true, gaps, room.position.y)
	_wall(parent, h, z1, x0, x1, true, gaps, room.end.y)
	_wall(parent, h, x0, z0, z1, false, gaps, room.position.x)
	_wall(parent, h, x1, z0, z1, false, gaps, room.end.x)


static func _wall(
	parent: Node3D,
	h: float,
	at: float,
	from: float,
	to: float,
	along_x: bool,
	gaps: Array[Rect2],
	wall_line: float
) -> void:
	for seg: Vector2 in _segments(from, to, along_x, gaps, wall_line):
		var span: float = seg.y - seg.x
		var mid: float = (seg.x + seg.y) * 0.5
		_box(parent, along_x, at, mid, span, 0.0, WAINSCOT_H, WOOD)
		_box(parent, along_x, at, mid, span, WAINSCOT_H, h - 0.15 - WAINSCOT_H, PAPER)
		for y: float in [0.1, WAINSCOT_H, h - 0.15]:
			_strip(parent, along_x, at, mid, span, y)


## Teilstücke [von, bis] der Wandlinie [param wall_line] ohne die Türlücken.
static func _segments(
	from: float, to: float, along_x: bool, gaps: Array[Rect2], wall_line: float
) -> Array[Vector2]:
	var out: Array[Vector2] = [Vector2(from, to)]
	for g: Rect2 in gaps:
		var near_line: bool = (
			absf((g.position.y if along_x else g.position.x) - wall_line) < 2.5
			or absf((g.end.y if along_x else g.end.x) - wall_line) < 2.5
		)
		if not near_line:
			continue
		var lo: float = (g.position.x if along_x else g.position.y) - GAP_PAD_M
		var hi: float = (g.end.x if along_x else g.end.y) + GAP_PAD_M
		var next: Array[Vector2] = []
		for s: Vector2 in out:
			if hi <= s.x or lo >= s.y:
				next.append(s)
				continue
			if lo > s.x:
				next.append(Vector2(s.x, lo))
			if hi < s.y:
				next.append(Vector2(hi, s.y))
		out = next
	return out


static func _box(
	parent: Node3D,
	along_x: bool,
	at: float,
	mid: float,
	span: float,
	y: float,
	height: float,
	color: Color
) -> void:
	var m: BoxMesh = BoxMesh.new()
	m.size = Vector3(span, height, THICK) if along_x else Vector3(THICK, height, span)
	var pos: Vector3 = (
		Vector3(mid, y + height * 0.5, at) if along_x else Vector3(at, y + height * 0.5, mid)
	)
	_mesh(parent, m, pos, color, 0.7, 0.0)


static func _strip(
	parent: Node3D, along_x: bool, at: float, mid: float, span: float, y: float
) -> void:
	var m: BoxMesh = BoxMesh.new()
	var t: float = THICK + 0.05
	m.size = Vector3(span, 0.07, t) if along_x else Vector3(t, 0.07, span)
	var pos: Vector3 = Vector3(mid, y, at) if along_x else Vector3(at, y, mid)
	_mesh(parent, m, pos, BRASS, 0.3, 0.8)


static func _mesh(
	parent: Node3D, mesh: Mesh, pos: Vector3, color: Color, rough: float, metal: float
) -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	mi.material_override = mat
	parent.add_child(mi)
