class_name StandModel
extends RefCounted
## Mobiler Verkaufsstand (M5.10 B3): Klapptisch mit Markise und Ladenschild aus einfachen Teilen
## (kein Asset nötig). Front (Kundenseite) = −z wie die Ladenmodelle, Fuß auf y = 0.

const WOOD: Color = Color(0.8, 0.56, 0.32)
const DARK: Color = Color(0.5, 0.34, 0.2)
const CREAM: Color = Color(0.96, 0.92, 0.8)
const RED: Color = Color(0.95, 0.32, 0.26)
const STRIPES: int = 6


## Baut den Stand (Wurzelknoten „MobileStand“).
static func build() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "MobileStand"
	# Tisch: Platte und vier Beine, davor eine Blende.
	_box(root, Vector3(1.9, 0.08, 0.8), Vector3(0.0, 0.9, 0.0), WOOD)
	_box(root, Vector3(1.9, 0.5, 0.05), Vector3(0.0, 0.62, -0.38), DARK)
	for sx: float in [-0.86, 0.86]:
		for sz: float in [-0.34, 0.34]:
			_box(root, Vector3(0.07, 0.9, 0.07), Vector3(sx, 0.45, sz), DARK)
	# Ware: Kisten und Waage-Platte.
	_box(root, Vector3(0.5, 0.3, 0.4), Vector3(-0.5, 1.09, 0.05), WOOD.lightened(0.15))
	_box(root, Vector3(0.36, 0.2, 0.3), Vector3(0.1, 1.04, 0.1), CREAM.darkened(0.15))
	_box(root, Vector3(0.3, 0.04, 0.3), Vector3(0.6, 0.96, -0.05), Color(0.62, 0.66, 0.7))
	# Pfosten und Markise (gestreift, nach vorn geneigt).
	for sx2: float in [-0.95, 0.95]:
		_box(root, Vector3(0.07, 2.1, 0.07), Vector3(sx2, 1.05, 0.5), DARK)
	var tilt: float = deg_to_rad(18.0)
	var w: float = 1.9 / STRIPES
	for i: int in STRIPES:
		var strip: MeshInstance3D = _box(
			root,
			Vector3(w, 0.05, 1.3),
			Vector3(-0.95 + w * (i + 0.5), 2.0, 0.0),
			RED if i % 2 == 0 else CREAM
		)
		strip.rotation.x = tilt
	# Schild an der Front der Markise.
	_box(root, Vector3(1.2, 0.26, 0.04), Vector3(0.0, 1.68, -0.68), CREAM)
	_box(root, Vector3(1.1, 0.18, 0.045), Vector3(0.0, 1.68, -0.68), RED)
	AssetMeshes.toonify(root)
	return root


static func _box(parent: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var m: BoxMesh = BoxMesh.new()
	m.size = size
	mi.mesh = m
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	m.material = mat
	mi.position = at
	parent.add_child(mi)
	return mi
