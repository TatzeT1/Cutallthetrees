class_name GrassField
extends MultiMeshInstance3D
## Grasbüschel um die Kamera (M5.5 Teil 2, Konzept 6.4): ein festes Gitter aus
## [constant GRID]² Büscheln à 12 Dreiecken. Der Shader (`grass.gdshader`) legt die Büschel
## ringförmig um die Kamera, setzt sie auf das Gelände und blendet sie zum Rand aus; hier wird
## je Bild nur die Kamera-Zelle gesetzt.

const SHADER_PATH: String = "res://src/world/shaders/grass.gdshader"
const GRID: int = 56
const STEP: float = 1.0
## Über dieser Augenhöhe (m über Grund) ist das Gras aus.
const MAX_EYE_HEIGHT: float = 40.0

var grass_material: ShaderMaterial
## false: Grafik „Niedrig“ (M5.5 Teil 6), das Gras bleibt aus.
var enabled: bool = true


func build(terrain: Terrain) -> void:
	name = "Grass"
	grass_material = ShaderMaterial.new()
	grass_material.shader = load(SHADER_PATH) as Shader
	TerrainLook.apply(grass_material, terrain)
	TerrainLook.apply_masks(grass_material, terrain)
	var colors: Dictionary[String, Color] = Palette.grass_shader_params()
	for key: String in colors.keys():
		grass_material.set_shader_parameter(key, colors[key])
	grass_material.set_shader_parameter("grid_cells", float(GRID))
	grass_material.set_shader_parameter("grid_step", STEP)
	grass_material.set_shader_parameter("toon_lit", Palette.GROUND_TOON_LIT + 0.1)
	# Befestigte Flächen ohne Gras: Parkplatz und Flugfeld (Mitte, halbe Kanten), Straßen und
	# Gehwege der Werkssiedlung (halbe Breite, Beginn der Zufahrt).
	grass_material.set_shader_parameter(
		"free_park", Rect2(Fleet.PARK_PAD_CENTER, Fleet.PARK_PAD_HALF + Vector2.ONE)
	)
	grass_material.set_shader_parameter(
		"free_runway",
		Rect2(
			Fleet.BASE_RUNWAY,
			Vector2(Fleet.RUNWAY_LENGTH * 0.5 + 1.0, Fleet.RUNWAY_HALF_WIDTH + 1.0)
		)
	)
	var half: float = FactoryVisual.SITE_MAX_EDGE_M * 0.5
	grass_material.set_shader_parameter(
		"free_factory",
		Rect2(FactoryVisual.SITE_ORIGIN + Vector2(half, -half), Vector2(half + 1.0, half + 1.0))
	)
	grass_material.set_shader_parameter(
		"free_roads",
		Vector2(Settlement.ROAD * 0.5 + Settlement.SIDEWALK + 0.5, Terrain.ACCESS_FROM - 2.0)
	)
	# Begehbare Gebäude (Paket W): kein Gras auf den Grundstücken der Siedlung und in den
	# Grundrissen des Basislagers (es stäche sonst durch die Böden).
	grass_material.set_shader_parameter("free_lots", Settlement.LOT_DEPTH)
	var boxes: PackedFloat32Array = SiteKeepout.boxes()
	var rects: Array[Vector4] = []
	var rots: PackedVector2Array = []
	for i: int in mini(WallBoxes.count(boxes), 6):
		var o: int = i * WallBoxes.STRIDE
		rects.append(Vector4(boxes[o], boxes[o + 1], boxes[o + 2] + 0.3, boxes[o + 3] + 0.3))
		rots.append(Vector2(boxes[o + 4], boxes[o + 5]))
	grass_material.set_shader_parameter("free_bldg", rects)
	grass_material.set_shader_parameter("free_bldg_rot", rots)
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tuft_mesh()
	mm.instance_count = GRID * GRID
	for iz: int in GRID:
		for ix: int in GRID:
			mm.set_instance_transform(iz * GRID + ix, Transform3D(Basis(), Vector3(ix, 0.0, iz)))
	multimesh = mm
	material_override = grass_material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Die Büschel liegen irgendwo um die Kamera; der Hüllquader deckt alles ab.
	custom_aabb = AABB(Vector3(-1.0e6, -1000.0, -1.0e6), Vector3(2.0e6, 3000.0, 2.0e6))


## Gras-freie Rechtecke des Werks (Weltmeter: Mitte x, z, halbe Kanten; höchstens 12).
func set_clear_rects(rects: Array[Vector4]) -> void:
	var list: Array[Vector4] = []
	for i: int in 12:
		list.append(rects[i] if i < rects.size() else Vector4.ZERO)
	grass_material.set_shader_parameter("free_clear", list)


## Folgt der Kamera [param eye] (lokal); [param height] = Augenhöhe über Grund.
func follow(eye: Vector3, height: float, origin: WorldOrigin) -> void:
	visible = enabled and height < MAX_EYE_HEIGHT
	if not visible:
		return
	var c: Vector2 = Vector2(floorf(eye.x / STEP), floorf(eye.z / STEP))
	grass_material.set_shader_parameter("grid_center", c)
	grass_material.set_shader_parameter("world_origin", Vector2(origin.x, origin.z))


func set_mood(mood: WorldMood) -> void:
	if mood != null:
		grass_material.set_shader_parameter("dryness", mood.ground_state)


## Büschel aus vier Halmen à drei Dreiecken (UV.y = Höhe 0..1 für Farbe und Wind).
static func tuft_mesh() -> ArrayMesh:
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var idx: PackedInt32Array = PackedInt32Array()
	var blades: int = 4
	for b: int in blades:
		var a: float = TAU * float(b) / float(blades) + 0.35 * b
		var side: Vector3 = Vector3(cos(a), 0.0, sin(a))
		var lean: Vector3 = Vector3(-sin(a), 0.0, cos(a)) * (0.08 + 0.04 * b)
		var h: float = 0.34 + 0.07 * float(b % 3)
		var w: float = 0.06
		var o: int = verts.size()
		(
			verts
			. append_array(
				PackedVector3Array(
					[
						-side * w,
						side * w,
						-side * w * 0.6 + Vector3(0.0, h * 0.55, 0.0) + lean * 0.4,
						side * w * 0.6 + Vector3(0.0, h * 0.55, 0.0) + lean * 0.4,
						Vector3(0.0, h, 0.0) + lean,
					]
				)
			)
		)
		(
			uvs
			. append_array(
				PackedVector2Array(
					[
						Vector2(0.0, 0.0),
						Vector2(1.0, 0.0),
						Vector2(0.0, 0.55),
						Vector2(1.0, 0.55),
						Vector2(0.5, 1.0),
					]
				)
			)
		)
		for _i: int in 5:
			normals.append(Vector3.UP)
		idx.append_array(
			PackedInt32Array([o, o + 2, o + 1, o + 1, o + 2, o + 3, o + 2, o + 4, o + 3])
		)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
