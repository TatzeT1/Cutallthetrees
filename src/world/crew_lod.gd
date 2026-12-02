class_name CrewLod
extends RefCounted
## Fernstufe der Belegschaft (Playtest-Runde 2, Paket A, A2: „aus der Luft sieht man sie nicht
## bzw. sie verschwinden plötzlich“). Figuren jenseits der Skelett-Reichweite bzw. über dem
## Skelett-Budget verschwinden nicht mehr, sondern stehen als einfache Klötzchen-Figur in einem
## MultiMesh (Overall, Hemd, Haut, Helm in den Farben der Crew; Tiere als farbige Klötzchen)
## mit Mindestgröße in Pixeln ([method CrewPose.min_scale]). Ausgelagert aus [CrewView]
## (Dateigrenze).

## Farben der Fernfiguren (sRGB, wie [CrewFigures]).
const OVERALL: Color = Color(0.27, 0.62, 0.3)
const SHIRT: Color = Color(0.96, 0.93, 0.84)
const SKIN: Color = Color(0.8, 0.58, 0.42)
const HELMET: Color = Color(0.98, 0.8, 0.18)
## Höchstzahl je MultiMesh.
const CAP: int = 64

var humans: MultiMeshInstance3D
var animals: MultiMeshInstance3D
var _h: Array[Transform3D] = []
var _a: Array[Transform3D] = []
var _ac: Array[Color] = []


func _init(parent: Node3D) -> void:
	humans = CrewProps.make_mm(parent, "FiguresFar", human_mesh(), CAP)
	animals = CrewProps.make_mm(parent, "AnimalsFar", animal_mesh(), CAP)
	for mmi: MultiMeshInstance3D in [humans, animals]:
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Neues Bild: Listen leeren.
func begin() -> void:
	_h.clear()
	_a.clear()
	_ac.clear()


## Fernfigur der Art [param kind] mit Lage [param xf] (Fußpunkt, Kurs, Skalierung) eintragen.
func add(kind: CrewPlan.Kind, xf: Transform3D) -> void:
	if CrewPlan.is_animal(kind):
		_a.append(xf)
		_ac.append(CrewAnimals.FAR_COLORS.get(kind, Color.WHITE) as Color)
	else:
		_h.append(xf)


## Zahl der Fernfiguren im letzten Bild (Tests, Screenshots).
func count() -> int:
	return _h.size() + _a.size()


## Übernimmt die Listen in die MultiMeshes.
func commit() -> void:
	_fill(humans, _h)
	_fill(animals, _a)
	for i: int in mini(_ac.size(), animals.multimesh.instance_count):
		animals.multimesh.set_instance_color(i, _ac[i])


## Dreiecke der sichtbaren Fernfiguren.
func triangles() -> int:
	var total: int = 0
	for mmi: MultiMeshInstance3D in [humans, animals]:
		if mmi.visible:
			total += (
				AssetMeshes.triangle_count(mmi.multimesh.mesh)
				* mmi.multimesh.visible_instance_count
			)
	return total


## Klötzchen-Mensch, 1,75 m, Fußpunkt im Ursprung, Blick nach −Z.
static func human_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0.0, 0.42, 0.0), Vector3(0.36, 0.84, 0.24), OVERALL)
	_box(st, Vector3(0.0, 1.12, 0.0), Vector3(0.48, 0.58, 0.28), OVERALL)
	_box(st, Vector3(0.0, 1.22, -0.02), Vector3(0.5, 0.26, 0.26), SHIRT)
	_box(st, Vector3(0.0, 1.53, 0.0), Vector3(0.24, 0.24, 0.24), SKIN)
	_box(st, Vector3(0.0, 1.69, 0.0), Vector3(0.32, 0.1, 0.34), HELMET)
	return _finish(st)


## Klötzchen-Tier (weiß, die Instanzfarbe färbt es ein), 0,5 m hoch, Blick nach −Z.
static func animal_mesh() -> ArrayMesh:
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_box(st, Vector3(0.0, 0.2, 0.0), Vector3(0.4, 0.4, 0.9), Color.WHITE)
	_box(st, Vector3(0.0, 0.34, -0.5), Vector3(0.26, 0.26, 0.26), Color.WHITE)
	return _finish(st)


static func _finish(st: SurfaceTool) -> ArrayMesh:
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.9
	mesh.surface_set_material(0, mat)
	return mesh


static func _box(st: SurfaceTool, c: Vector3, size: Vector3, col: Color) -> void:
	var h: Vector3 = size * 0.5
	var corners: Array[Vector3] = []
	for i: int in 8:
		corners.append(
			(
				c
				+ Vector3(
					h.x if (i & 1) != 0 else -h.x,
					h.y if (i & 2) != 0 else -h.y,
					h.z if (i & 4) != 0 else -h.z
				)
			)
		)
	# Je Seite vier Ecken (von außen gegen den Uhrzeigersinn; Godot braucht im Uhrzeigersinn).
	var faces: Array[PackedInt32Array] = [
		PackedInt32Array([1, 3, 7, 5]),
		PackedInt32Array([0, 4, 6, 2]),
		PackedInt32Array([2, 6, 7, 3]),
		PackedInt32Array([0, 1, 5, 4]),
		PackedInt32Array([4, 5, 7, 6]),
		PackedInt32Array([0, 2, 3, 1]),
	]
	st.set_color(col)
	for f: PackedInt32Array in faces:
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(corners[f[k]])


static func _fill(mmi: MultiMeshInstance3D, xfs: Array[Transform3D]) -> void:
	var mm: MultiMesh = mmi.multimesh
	var n: int = mini(xfs.size(), mm.instance_count)
	for i: int in n:
		mm.set_instance_transform(i, xfs[i])
	mm.visible_instance_count = n
	mmi.visible = n > 0
