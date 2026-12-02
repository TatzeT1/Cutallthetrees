class_name CrewFigures
extends RefCounted
## Modelle der sichtbaren Belegschaft (M5.5 Teil 4, Konzept 5.4b): Quaternius-Figuren (ein
## gemeinsames Rig, CC0) in den Farben der UI-Icons (grüne Kappe bzw. Bauhelm, Overall), mit
## Werkzeug am Hand-Knochen; die Tiere der Stufen P1–P4 (`assets/models/animals/`, eigene Modelle,
## CC0, Actions `idle`/`walk`/`work`) und der Harvester (`assets/models/machines/`); Bulldozer,
## Rückezug und Holz-Lkw (ebenfalls eigene Modelle) steuert [CrewMachines], die Ketten
## [CrewChains].
##
## Figuren laufen mit manuell vorgespulter Animation ([method advance]), damit die
## Darstellung ab 30 m nur jedes zweite bzw. vierte Bild rechnen muss (Konzept 5.5).

const WORKER_MALE: String = "res://assets/vendor/quaternius_characters/Worker_Male.gltf"
const WORKER_FEMALE: String = "res://assets/vendor/quaternius_characters/Worker_Female.gltf"
const SUIT_MALE: String = "res://assets/vendor/quaternius_characters/Suit_Male.gltf"
const SUIT_FEMALE: String = "res://assets/vendor/quaternius_characters/Suit_Female.gltf"
const HARVESTER: String = "res://assets/models/machines/harvester.glb"
## Modelle der Tiere je Art (Nase nach −Z, Ursprung am Boden, eigene Actions).
const ANIMALS: Dictionary[CrewPlan.Kind, String] = {
	CrewPlan.Kind.TERMITE: "res://assets/models/animals/termite.glb",
	CrewPlan.Kind.WOODPECKER: "res://assets/models/animals/woodpecker.glb",
	CrewPlan.Kind.SQUIRREL: "res://assets/models/animals/squirrel.glb",
	CrewPlan.Kind.BEAVER: "res://assets/models/animals/beaver.glb",
}
## Körpergröße (m) der Figuren und Streuung.
const BODY_HEIGHT: float = 1.75
const BODY_VARIANCE: float = 0.06
## Farben (sRGB) passend zu den Skill-Icons: Overall, Helme/Kappen, Hemd, Haut.
const OVERALLS: PackedColorArray = [
	Color(0.27, 0.62, 0.3), Color(0.22, 0.52, 0.27), Color(0.3, 0.55, 0.62)
]
const HELMETS: PackedColorArray = [
	Color(0.98, 0.8, 0.18), Color(0.97, 0.55, 0.2), Color(0.35, 0.75, 0.32), Color(0.95, 0.95, 0.9)
]
const SHIRTS: PackedColorArray = [Color(0.96, 0.93, 0.84), Color(0.85, 0.9, 0.97)]
const SKINS: PackedColorArray = [
	Color(0.96, 0.78, 0.62), Color(0.8, 0.58, 0.42), Color(0.56, 0.38, 0.26), Color(0.98, 0.84, 0.7)
]
## Zivilkleidung (Protestierende, Statisten ohne Werkzeug): Oberteile, Hosen, Haar.
const CIVIL_TOPS: PackedColorArray = [
	Color(0.78, 0.34, 0.28), Color(0.28, 0.46, 0.7), Color(0.88, 0.78, 0.38), Color(0.34, 0.6, 0.42)
]
const CIVIL_PANTS: PackedColorArray = [Color(0.25, 0.3, 0.42), Color(0.4, 0.36, 0.3)]
const CIVIL_HAIR: PackedColorArray = [
	Color(0.2, 0.14, 0.1), Color(0.35, 0.24, 0.15), Color(0.1, 0.09, 0.09), Color(0.62, 0.5, 0.3)
]
const BOARD_COLOR: Color = Color(0.93, 0.9, 0.8)
const CLIP_COLOR: Color = Color(0.6, 0.62, 0.68)
## Lage der Werkzeuge am Knochen „Fist.R“/„Fist.L“ (Modellmaße, vor der Figur-Skalierung):
## Drehung (Grad, Euler) und Versatz (m).
const AXE_ROT: Vector3 = Vector3(90.0, 0.0, 0.0)
const AXE_POS: Vector3 = Vector3(0.0, 0.05, 0.0)
const SAW_ROT: Vector3 = Vector3(0.0, 90.0, -90.0)
const SAW_POS: Vector3 = Vector3(0.0, 0.1, 0.05)
const BOARD_ROT: Vector3 = Vector3(70.0, 0.0, 0.0)
const BOARD_POS: Vector3 = Vector3(0.0, 0.08, 0.1)
const LOG_ROT: Vector3 = Vector3.ZERO
const LOG_POS: Vector3 = Vector3(0.35, 0.0, 0.25)

## Actions der Tiere je Ablauf-Animation ([enum CrewTask.Anim]); es gibt nur idle/walk/work.
const ANIMAL_ANIMS: Dictionary[int, String] = {
	CrewTask.Anim.IDLE: "idle",
	CrewTask.Anim.WALK: "walk",
	CrewTask.Anim.WORK: "work",
	CrewTask.Anim.POINT: "idle",
	CrewTask.Anim.CARRY: "walk",
}
## Animationen der Quaternius-Figuren je Ablauf-Animation ([enum CrewTask.Anim]).
const HUMAN_ANIMS: Dictionary[int, String] = {
	CrewTask.Anim.IDLE: "Idle",
	CrewTask.Anim.WALK: "Walk",
	CrewTask.Anim.WORK: "SwordSlash",
	CrewTask.Anim.POINT: "Shoot_OneHanded",
	CrewTask.Anim.CARRY: "Walk_Carry",
}

## Toon-Licht mit Vertex-Farbe (sRGB) für die verschmolzenen Figuren; Skinning bleibt.
const VERTEX_COLOR_SHADER: String = """
shader_type spatial;
render_mode specular_disabled;
#include "res://src/world/shaders/toon_light.gdshaderinc"
vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}
void fragment() {
	ALBEDO = to_linear(COLOR.rgb);
	ROUGHNESS = 0.9;
}
"""

static var _packed: Dictionary[String, PackedScene] = {}
static var _merged: Dictionary[String, ArrayMesh] = {}
static var _vc_mat: ShaderMaterial = null


## Eine Figur für [param kind] mit Variante [param variant] (Farben, Größe, Geschlecht).
## Werkzeug: Axt (Tagelöhner), Kettensäge (Säger), Stamm (Träger). [param suit]: Anzugträger
## (der Umweltprüfer) mit Klemmbrett statt Arbeitskleidung.
static func human(
	kind: CrewPlan.Kind, variant: int, suit: bool = false, civil: bool = false
) -> Node3D:
	var female: bool = variant % 3 == 1
	var path: String = (
		(SUIT_FEMALE if female else SUIT_MALE)
		if suit
		else (WORKER_FEMALE if female else WORKER_MALE)
	)
	var root: Node3D = _instance(path)
	if root == null:
		return null
	var top: float = _top(root)
	var h: float = BODY_HEIGHT * (1.0 + BODY_VARIANCE * (float((variant * 7) % 5) / 2.0 - 1.0))
	root.scale = Vector3.ONE * (h / maxf(top, 1e-3))
	_recolor(root, kind, variant, suit, civil)
	var skel: Skeleton3D = root.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel != null:
		match kind:
			CrewPlan.Kind.LABORER:
				_attach(skel, "Fist.R", _axe(), _grip(AXE_ROT, AXE_POS), root.scale.x)
			CrewPlan.Kind.SAWYER:
				_attach(skel, "Fist.R", _saw(), _grip(SAW_ROT, SAW_POS), root.scale.x)
			CrewPlan.Kind.CARRIER:
				var lg: Node3D = _log()
				lg.visible = false
				lg.name = "CarriedLog"
				_attach(skel, "Fist.R", lg, _grip(LOG_ROT, LOG_POS), root.scale.x)
	if suit and skel != null:
		_attach(skel, "Fist.L", _board(), _grip(BOARD_ROT, BOARD_POS), root.scale.x)
	_manual(root)
	return root


## Zivilfigur ohne Werkzeug; [param held] (Schild an Stab, Meter-Maße, Ursprung auf Handhöhe,
## Blick +Z) steht neben der Figur, die Pose bleibt Idle (der Stab hängt nicht am Knochen: so
## bleibt das Schild ruhig und über der Schulter lesbar).
static func civilian(variant: int, held: Node3D = null) -> Node3D:
	var root: Node3D = human(CrewPlan.Kind.SPOTTER, variant, false, true)
	if root == null or held == null:
		return root
	var s: float = maxf(root.scale.x, 1e-3)
	held.position = Vector3(0.3, 0.95, 0.15) / s
	held.scale = Vector3.ONE / s
	root.add_child(held)
	return root


## Ein Tier der Art [param kind] (eigenes Modell, Skinning, Actions idle/walk/work); null, wenn
## das Modell fehlt. Größe: [constant CrewPlan.ANIMAL_SCALE].
static func animal(kind: CrewPlan.Kind) -> Node3D:
	if not ANIMALS.has(kind):
		return null
	var root: Node3D = _instance(ANIMALS[kind])
	if root == null:
		return null
	AssetMeshes.toonify(root)
	root.scale = Vector3.ONE * CrewPlan.ANIMAL_SCALE[kind]
	_manual(root)
	return root


## Harvester (eigenes Modell des Users, Echtmaßstab, Nase nach −Z). Fehlt das Modell, steht
## dafür die Paket-Rolle [param fallback_role] als starres Mesh da (Kenney-Traktor).
static func machine(path: String, scale_factor: float = 1.0, fallback_role: String = "") -> Node3D:
	var root: Node3D = _instance(path, true)
	if root == null:
		if fallback_role == "":
			return null
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = AssetMeshes.mesh_for(fallback_role)
		mi.scale = Vector3.ONE * scale_factor
		return mi
	AssetMeshes.toonify(root)
	root.scale = Vector3.ONE * scale_factor
	_manual(root)
	return root


## Spielt Animation [param anim] (Schleife) auf der Figur, falls nicht schon aktiv; mit
## [param speed] Faktor.
static func play(root: Node3D, anim: String, speed: float = 1.0) -> void:
	var ap: AnimationPlayer = player_of(root)
	if ap == null or not ap.has_animation(anim):
		return
	ap.speed_scale = speed
	if ap.current_animation != anim:
		ap.play(anim, 0.0)


## Spult die Animation um [param dt] s vor (manuelle Aktualisierung, Konzept 5.5).
static func advance(root: Node3D, dt: float) -> void:
	var ap: AnimationPlayer = player_of(root)
	if ap != null:
		ap.advance(dt)


## Springt in der laufenden Animation an den Anteil [param phase] (0..1), z. B. damit ein
## Axthieb genau im Arbeitszyklus der Logik trifft.
static func seek_phase(root: Node3D, phase: float) -> void:
	var ap: AnimationPlayer = player_of(root)
	if ap == null or ap.current_animation == "":
		return
	ap.seek(clampf(phase, 0.0, 1.0) * ap.current_animation_length, true)


static func player_of(root: Node3D) -> AnimationPlayer:
	if root == null:
		return null
	if root.has_meta("anim_player"):
		return root.get_meta("anim_player") as AnimationPlayer
	var list: Array[Node] = root.find_children("*", "AnimationPlayer", true, false)
	var ap: AnimationPlayer = list[0] as AnimationPlayer if not list.is_empty() else null
	root.set_meta("anim_player", ap)
	return ap


## Dreiecke aller Meshes unter [param root] (Leistungsbudget).
static func triangles(root: Node) -> int:
	var total: int = 0
	if root == null:
		return 0
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		total += AssetMeshes.triangle_count((n as MeshInstance3D).mesh)
	return total


static func _instance(path: String, optional: bool = false) -> Node3D:
	if not _packed.has(path):
		if not ResourceLoader.exists(path):
			if not optional:
				push_warning("CrewFigures: Modell fehlt: %s" % path)
			return null
		_packed[path] = load(path) as PackedScene
	var ps: PackedScene = _packed[path]
	return ps.instantiate() as Node3D if ps != null else null


static func _top(root: Node3D) -> float:
	var top: float = 0.0
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = n as MeshInstance3D
		if m.mesh != null:
			var parent_y: float = 0.0
			var p: Node3D = m
			while p != null and p != root:
				parent_y += p.position.y
				p = p.get_parent() as Node3D
			top = maxf(top, m.mesh.get_aabb().end.y + parent_y)
	return top


## Manuelle Animation: die Darstellung ruft [method advance] im eigenen Takt.
static func _manual(root: Node3D) -> void:
	var ap: AnimationPlayer = player_of(root)
	if ap == null:
		return
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for anim_name: StringName in ap.get_animation_list():
		ap.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR


## Farben je Fläche (Materialnamen der Quaternius-Figuren). Alle Flächen werden zu **einer**
## verschmolzen (Farbe als Vertex-Farbe, Knochen und Gewichte bleiben), damit eine Figur nur
## einen Draw-Call kostet statt sechs bis sieben (Draw-Call-Budget an der Front); je
## Modell und Farbvariante einmal gebaut und geteilt.
static func _recolor(
	root: Node3D, kind: CrewPlan.Kind, variant: int, suit: bool, civil: bool = false
) -> void:
	for n: Node in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		var cols: PackedColorArray = PackedColorArray()
		for s: int in mi.mesh.get_surface_count():
			var src: StandardMaterial3D = mi.mesh.surface_get_material(s) as StandardMaterial3D
			var col: Color = src.albedo_color if src != null else Color.WHITE
			var mat_name: String = src.resource_name if src != null else ""
			match mat_name:
				"Skin":
					col = SKINS[(variant * 3 + 1) % SKINS.size()]
				"Vest", "Pants":
					if civil:
						col = _civil_color(mat_name, variant)
					elif not suit:
						col = OVERALLS[variant % OVERALLS.size()]
						if mat_name == "Pants":
							col = col.darkened(0.18)
				"Hat":
					col = (
						_civil_color(mat_name, variant)
						if civil
						else HELMETS[(variant + int(kind)) % HELMETS.size()]
					)
				"Shirt":
					if civil:
						col = _civil_color(mat_name, variant)
					elif not suit:
						col = SHIRTS[variant % SHIRTS.size()]
			cols.append(col)
		var key: String = "%d:%s" % [mi.mesh.get_instance_id(), cols]
		if not _merged.has(key):
			_merged[key] = merge_surfaces(mi.mesh, cols)
		mi.mesh = _merged[key]


## Zivilfarbe je Fläche: Weste/Hemd = Oberteil, Hose, Hut = Haar.
static func _civil_color(mat_name: String, variant: int) -> Color:
	match mat_name:
		"Pants":
			return CIVIL_PANTS[variant % CIVIL_PANTS.size()]
		"Hat":
			return CIVIL_HAIR[(variant * 3 + 1) % CIVIL_HAIR.size()]
	return CIVIL_TOPS[variant % CIVIL_TOPS.size()]


## Verschmilzt alle Flächen von [param mesh] zu einer mit den Vertex-Farben [param cols] (je
## Fläche eine) und dem Toon-Material mit Vertex-Farbe; Skinning-Daten bleiben erhalten.
static func merge_surfaces(mesh: Mesh, cols: PackedColorArray) -> ArrayMesh:
	var out: Array = []
	out.resize(Mesh.ARRAY_MAX)
	var verts: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var colors: PackedColorArray = PackedColorArray()
	var bones: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat32Array = PackedFloat32Array()
	var idx: PackedInt32Array = PackedInt32Array()
	var flags: int = 0
	for s: int in mesh.get_surface_count():
		var a: Array = mesh.surface_get_arrays(s)
		var base: int = verts.size()
		var pv: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		verts.append_array(pv)
		var pn: Variant = a[Mesh.ARRAY_NORMAL]
		if pn is PackedVector3Array and (pn as PackedVector3Array).size() == pv.size():
			normals.append_array(pn as PackedVector3Array)
		else:
			for _i: int in pv.size():
				normals.append(Vector3.UP)
		for _i: int in pv.size():
			colors.append(cols[s] if s < cols.size() else Color.WHITE)
		var pb: Variant = a[Mesh.ARRAY_BONES]
		var pw: Variant = a[Mesh.ARRAY_WEIGHTS]
		if pb is PackedInt32Array and pw is PackedFloat32Array:
			bones.append_array(pb as PackedInt32Array)
			weights.append_array(pw as PackedFloat32Array)
			var am: ArrayMesh = mesh as ArrayMesh
			if am != null:
				flags = am.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		var pi: Variant = a[Mesh.ARRAY_INDEX]
		if pi is PackedInt32Array and not (pi as PackedInt32Array).is_empty():
			for i: int in pi as PackedInt32Array:
				idx.append(base + i)
		else:
			for i: int in pv.size():
				idx.append(base + i)
	out[Mesh.ARRAY_VERTEX] = verts
	out[Mesh.ARRAY_NORMAL] = normals
	out[Mesh.ARRAY_COLOR] = colors
	out[Mesh.ARRAY_INDEX] = idx
	var per: int = 8 if flags != 0 else 4
	if not bones.is_empty() and bones.size() == verts.size() * per:
		out[Mesh.ARRAY_BONES] = bones
		out[Mesh.ARRAY_WEIGHTS] = weights
	var merged: ArrayMesh = ArrayMesh.new()
	merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out, [], {}, flags)
	merged.surface_set_material(0, _vertex_color_material())
	return merged


static func _vertex_color_material() -> ShaderMaterial:
	if _vc_mat == null:
		var sh: Shader = Shader.new()
		sh.code = VERTEX_COLOR_SHADER
		_vc_mat = ShaderMaterial.new()
		_vc_mat.shader = sh
		_vc_mat.set_shader_parameter("toon_lit", 0.62)
	return _vc_mat


static func _grip(rot_deg: Vector3, pos: Vector3) -> Transform3D:
	var r: Vector3 = Vector3(deg_to_rad(rot_deg.x), deg_to_rad(rot_deg.y), deg_to_rad(rot_deg.z))
	return Transform3D(Basis.from_euler(r), pos)


static func _attach(
	skel: Skeleton3D, bone: String, item: Node3D, grip: Transform3D, body_scale: float
) -> void:
	if skel.find_bone(bone) < 0:
		item.free()
		return
	var att: BoneAttachment3D = BoneAttachment3D.new()
	att.bone_name = bone
	att.name = "Hold_" + bone.replace(".", "_")
	skel.add_child(att)
	# Werkzeuge sind in Metern gebaut; die Figur ist skaliert.
	var s: float = 1.0 / maxf(body_scale, 1e-3)
	item.transform = Transform3D(grip.basis.scaled(Vector3.ONE * s), grip.origin * s)
	att.add_child(item)


static func _axe() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "Axe"
	var handle: MeshInstance3D = MeshInstance3D.new()
	handle.mesh = ToolModels.axe_handle(1)
	handle.material_override = ToolModels.material()
	root.add_child(handle)
	var head: MeshInstance3D = MeshInstance3D.new()
	head.mesh = ToolModels.axe_head(1)
	head.material_override = ToolModels.material()
	head.position = Vector3(0.0, ToolModels.HEAD_Y, 0.0)
	root.add_child(head)
	return root


static func _saw() -> Node3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Chainsaw"
	mi.mesh = ToolModels.chainsaw()
	mi.material_override = ToolModels.material()
	return mi


static func _board() -> Node3D:
	var m: ToonMesh = ToonMesh.new()
	m.box(Vector3.ZERO, Vector3(0.24, 0.32, 0.02), BOARD_COLOR)
	m.box(Vector3(0.0, 0.15, 0.015), Vector3(0.1, 0.04, 0.02), CLIP_COLOR)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Clipboard"
	mi.mesh = m.commit()
	mi.material_override = ToonMesh.material()
	return mi


static func _log() -> Node3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	var mesh: Mesh = AssetMeshes.mesh_for("log")
	mi.mesh = mesh
	mi.scale = Vector3(0.23, 0.35, 0.35)
	return mi
