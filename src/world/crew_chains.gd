class_name CrewChains
extends RefCounted
## Kettenrodung (P10) und Kettenzug-Finale: zwei Bulldozer fahren nebeneinander und ziehen eine
## Schiffs-Ankerkette zwischen sich durch den Wald (Modelle `assets/models/chain/`, CC0). Hier
## liegt nur die Darstellung: Paar-Szene ([method build_pair]), Lage der Bulldozer mit Zugweg
## ([method pose_pair]), die durchhängende Kette ([method curve]) und ihre Glieder als
## MultiMesh-Instanzen ([method segments]).
##
## Lage: Das Paar steht vor dem Baum und blickt **vom Wald weg**, die Kette hängt an den
## Schäkeln am Heck (Richtung Wald) und umfasst im Bogen den Stamm. Beim Zug fahren beide ein
## Stück vom Wald weg, der Baum kippt ihnen entgegen. Das Gelände trägt jeden Bulldozer einzeln
## und die Kette liegt auf dem Boden ([param ground] = `func(x, z) -> float`).

const BULLDOZER: String = CrewMachines.BULLDOZER
const SEGMENT: String = "res://assets/models/chain/anchor_chain_segment.glb"
const SEGMENT_FAR: String = "res://assets/models/chain/anchor_chain_segment_far.glb"
const SHACKLE: String = "res://assets/models/chain/chain_shackle.glb"
## Abstand (m) der beiden Bulldozer quer zur Blickrichtung.
const SPAN: float = 12.0
## Lage des Schäkels am Heck (Modellraum der Bulldozer, Nase −Z) und Länge bis zum ersten Glied.
const MOUNT: Vector3 = Vector3(0.0, 1.25, 2.5)
const SHACKLE_REACH: float = 0.67
## Länge (m) eines Kettensegments (4 Glieder) und Höhe der Kettenachse über dem Boden.
const SEGMENT_M: float = 2.0
const LIE_Y: float = 0.55
## Die Kette wird dicker gezeichnet (Faktor auf Breite und Höhe der Glieder), damit sie aus der
## Spielerperspektive lesbar bleibt (die Modelle sind schon leicht überzeichnet).
const THICK: float = 2.4
## Zugweg (m) vom Wald weg je Arbeitszyklus.
const PULL_M: float = 2.2
## Bulldozer-Aufstandspunkte (Länge, Breite) wie [method CrewPlace.machine_dims].
const DOZER_DIMS: Vector2 = Vector2(4.2, 3.0)
## Stützpunkte der Kurve je Kette und Höchstzahl der Segmente je Paar.
const CURVE_POINTS: int = 28
const MAX_SEGMENTS: int = 24
## Bis zu dieser Entfernung (m) zeichnet die Kette das Nah-Segment, darüber das Fern-Segment.
const NEAR_CHAIN_M: float = 120.0
## Wie stark die Zugspannung die Kette vom Boden hebt (Anteil des Durchhangs, der verschwindet).
const TAUT_MAX: float = 0.75
## Schaukeln der fahrenden Bulldozer: Nick-/Rollwinkel (rad) und Frequenz (rad/s).
const SWAY_PITCH: float = 0.022
const SWAY_ROLL: float = 0.016
const SWAY_FREQ: float = 7.0
## Wie schnell (m/s) ein Paar nach dem Zug zurückrollt.
const RETURN_SPEED: float = 3.0

static var _meshes: Dictionary[String, Mesh] = {}
static var _mats: Dictionary[String, Material] = {}


## Ergebnis von [method pose_pair]: Lage beider Bulldozer und die Kettenpunkte (lokal).
class Pose:
	extends RefCounted
	var transforms: Array[Transform3D] = []
	var hitches: Array[Vector3] = []
	var points: PackedVector3Array = PackedVector3Array()


## Paar-Szene: Behälter am lokalen Ursprung mit den Bulldozern „DozerA“/„DozerB“ (je mit
## Schäkel am Heck). Null, wenn das Bulldozer-Modell fehlt.
static func build_pair() -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "ChainPair"
	for i: int in 2:
		var d: Node3D = CrewFigures.machine(BULLDOZER, 1.0, "extra_bulldozer")
		if d == null:
			root.free()
			return null
		d.name = "DozerA" if i == 0 else "DozerB"
		var sh: Node3D = _shackle()
		if sh != null:
			sh.position = MOUNT
			d.add_child(sh)
		root.add_child(d)
	return root


## Die Bulldozer eines Paars (A, B).
static func dozers(root: Node3D) -> Array[Node3D]:
	return [root.get_node("DozerA") as Node3D, root.get_node("DozerB") as Node3D]


## Lage des Paars (Welt-x/z): Mitte [param mid], [param heading] = Blick zum Wald (rad wie
## rotation.y), [param pull] = Zugweg weg vom Wald (m), [param apex] = Haken der Kette oder
## `Vector2(INF, INF)` (liegt dann locker vor dem Heck), [param span] Abstand der Bulldozer (m),
## [param taut] 0..1 = Zugspannung (die Kette hebt sich vom Boden und hängt weniger durch).
## [param ground] liefert die Höhe (`func(x, z) -> float`, Welt); Ergebnis lokal
## (Welt − [param origin]).
static func pose_pair(
	mid: Vector2,
	heading: float,
	pull: float,
	apex: Vector2,
	span: float,
	ground: Callable,
	origin: Vector2,
	taut: float = 0.0
) -> Pose:
	var out: Pose = Pose.new()
	var f: Vector2 = Vector2(-sin(heading), -cos(heading))
	var r: Vector2 = Vector2(cos(heading), -sin(heading))
	var back_h: float = heading + PI
	var ends: Array[Vector3] = []
	for i: int in 2:
		var sgn: float = -1.0 if i == 0 else 1.0
		var q: Vector2 = mid + r * (span * 0.5 * sgn) - f * pull
		var pose: Vector3 = CrewPose.vehicle(ground, q, back_h, DOZER_DIMS.x, DOZER_DIMS.y)
		var b: Basis = VehiclePose.basis(back_h, Vector2(pose.y, pose.z))
		out.transforms.append(Transform3D(b, Vector3(q.x - origin.x, pose.x, q.y - origin.y)))
		var h: Vector2 = q + f * (MOUNT.z + SHACKLE_REACH)
		var hg: float = ground.call(h.x, h.y) as float
		ends.append(Vector3(h.x, hg + MOUNT.y, h.y))
	var top: Vector2 = apex
	if is_inf(apex.x):
		top = mid + f * (MOUNT.z + 4.5) - f * pull
	var tg: float = ground.call(top.x, top.y) as float
	var apex3: Vector3 = Vector3(top.x, tg + LIE_Y, top.y)
	for e: Vector3 in ends:
		out.hitches.append(e - Vector3(origin.x, 0.0, origin.y))
	var world: PackedVector3Array = curve(ends[0], apex3, ends[1], ground, taut)
	for p: Vector3 in world:
		out.points.append(p - Vector3(origin.x, 0.0, origin.y))
	return out


## Kettenpunkte von [param a] über den Scheitel [param apex] nach [param b] (Welt): quadratische
## Kurve, die erst vom Schäkel herabhängt und dann auf dem Boden liegt. [param taut] (0..1)
## spannt sie: Der Durchhang schrumpft um bis zu [constant TAUT_MAX].
static func curve(
	a: Vector3, apex: Vector3, b: Vector3, ground: Callable, taut: float = 0.0
) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var ctrl: Vector3 = apex * 2.0 - (a + b) * 0.5
	for k: int in CURVE_POINTS + 1:
		var t: float = float(k) / float(CURVE_POINTS)
		var p: Vector3 = a * (1.0 - t) * (1.0 - t) + ctrl * 2.0 * t * (1.0 - t) + b * t * t
		var hang: float = pow(absf(2.0 * t - 1.0), 2.5)
		hang = lerpf(hang, 1.0, clampf(taut, 0.0, 1.0) * TAUT_MAX)
		var gy: float = (ground.call(p.x, p.z) as float) + LIE_Y
		var hi: float = lerpf(a.y, b.y, t)
		p.y = lerpf(gy, maxf(hi, gy), hang)
		out.append(p)
	return out


## Leichtes Schaukeln eines fahrenden Bulldozers (Basis, an die Lage anzuhängen); [param k] =
## Index des Fahrzeugs, damit beide nicht im Gleichschritt schaukeln.
static func sway(time_s: float, k: int, moving: bool) -> Basis:
	if not moving:
		return Basis.IDENTITY
	var ph: float = time_s * SWAY_FREQ + float(k) * 1.9
	return Basis.from_euler(Vector3(sin(ph) * SWAY_PITCH, 0.0, sin(ph * 0.63 + 0.7) * SWAY_ROLL))


## Setzt das Paar des Mitglieds [param m] (Kind CHAIN) der [param v]: Bulldozer samt Zugweg
## und Animation; gibt die Segment-Transformationen der Kette zurück (leer, wenn unsichtbar).
static func place_member(v: CrewView, m: CrewView.Member, dt: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if m.node == null:
		return out
	var visible_now: bool = m.dist < CrewPlan.MACHINE_RANGE
	m.node.visible = visible_now
	if not visible_now:
		return out
	var task: CrewTask = m.task
	var f: Vector2 = Vector2(-sin(task.heading), -cos(task.heading))
	var want: float = 0.0
	if task.state == CrewTask.State.WORK:
		var done: float = (
			(float(task.cycles) + task.cycle_phase()) / float(maxi(task.params.min_cycles, 1))
		)
		want = PULL_M * clampf(done, 0.0, 1.0)
	var pull: float = m.node.get_meta("pull", 0.0) as float
	pull = move_toward(pull, want, RETURN_SPEED * maxf(dt, 0.0))
	m.node.set_meta("pull", pull)
	var apex: Vector2 = Vector2(INF, INF)
	var hooked: bool = (
		task.state in [CrewTask.State.SETUP, CrewTask.State.WORK, CrewTask.State.FELL]
	)
	if m.held != null and hooked:
		var t: ForestCells.TreeInfo = m.held.info
		apex = Vector2(t.wx, t.wz) - f * (t.trunk_radius() + 0.12)
	var org: Vector2 = Vector2(v.origin.x, v.origin.z)
	var pose: Pose = pose_pair(
		task.pos,
		task.heading,
		pull,
		apex,
		SPAN,
		v._ground_fn(),
		org,
		clampf(pull / PULL_M, 0.0, 1.0) if hooked and want > 0.0 else 0.0
	)
	var sc: float = CrewPose.min_scale(m.dist, 5.8, v._fov, v._view_px)
	var near: bool = m.dist < CrewMachines.ANIM_RANGE
	var moving: bool = task.state == CrewTask.State.WALK or absf(pull - want) > 0.02
	var ds: Array[Node3D] = dozers(m.node)
	for i: int in 2:
		var d: Node3D = ds[i]
		var base: Vector3 = d.get_meta("base_scale", d.scale)
		d.set_meta("base_scale", base)
		var rock: Basis = sway(Time.get_ticks_msec() * 0.001, i, moving and near)
		d.transform = Transform3D(
			pose.transforms[i].basis * rock * Basis.from_scale(base * sc), pose.transforms[i].origin
		)
		CrewFigures.play(d, "Drive" if moving else "Idle")
		if near:
			CrewFigures.advance(d, dt)
	for xf: Transform3D in segments(pose.points, MAX_SEGMENTS):
		var b: Basis = xf.basis
		out.append(Transform3D(Basis(b.x * sc * THICK, b.y * sc * THICK, b.z), xf.origin))
	return out


## Segment-Transformationen entlang der Punktfolge [param pts]: alle [constant SEGMENT_M] Meter
## ein Segment, Kettenachse (Modell-Z) entlang der Tangente. [param max_n] begrenzt die Zahl.
static func segments(pts: PackedVector3Array, max_n: int = 32) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if pts.size() < 2:
		return out
	var acc: float = 0.0
	var next: float = SEGMENT_M * 0.5
	for i: int in range(1, pts.size()):
		var d: Vector3 = pts[i] - pts[i - 1]
		var len_i: float = d.length()
		if len_i < 1e-4:
			continue
		while next <= acc + len_i and out.size() < max_n:
			var u: float = (next - acc) / len_i
			var pos: Vector3 = pts[i - 1] + d * u
			var z: Vector3 = d / len_i
			var x: Vector3 = Vector3.UP.cross(z)
			if x.length_squared() < 1e-6:
				x = Vector3.RIGHT
			x = x.normalized()
			var y: Vector3 = z.cross(x).normalized()
			out.append(Transform3D(Basis(x, y, z), pos))
			next += SEGMENT_M
		acc += len_i
	return out


## Länge (m) der Punktfolge.
static func length_of(pts: PackedVector3Array) -> float:
	var total: float = 0.0
	for i: int in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	return total


## Mesh eines Kettensegments (nah oder fern); null, wenn die Datei fehlt.
static func segment_mesh(far: bool = false) -> Mesh:
	var path: String = SEGMENT_FAR if far else SEGMENT
	if _meshes.has(path):
		return _meshes[path]
	var mi: MeshInstance3D = _first_mesh(path)
	if mi == null:
		return null
	_meshes[path] = mi.mesh
	var src: StandardMaterial3D = mi.get_active_material(0) as StandardMaterial3D
	if src != null:
		_mats[path] = AssetMeshes.toon_scene_material(src)
	mi.free()
	return _meshes[path]


## Toon-Material zum Kettensegment-Mesh (nah oder fern).
static func segment_material(far: bool = false) -> Material:
	segment_mesh(far)
	return _mats.get(SEGMENT_FAR if far else SEGMENT, null) as Material


## Ein MultiMesh für Kettensegmente (Kapazität [param cap]); unsichtbar, bis es gefüllt wird.
static func make_mm(parent: Node, node_name: String, far: bool, cap: int) -> MultiMeshInstance3D:
	var mmi: MultiMeshInstance3D = CrewProps.make_mm(parent, node_name, segment_mesh(far), cap)
	mmi.material_override = segment_material(far)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mmi


static func _shackle() -> Node3D:
	var path: String = SHACKLE
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = load(path) as PackedScene
	var n: Node3D = ps.instantiate() as Node3D if ps != null else null
	if n == null:
		return null
	AssetMeshes.toonify(n)
	n.name = "Shackle"
	return n


static func _first_mesh(path: String) -> MeshInstance3D:
	if not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = load(path) as PackedScene
	var root: Node = ps.instantiate() if ps != null else null
	if root == null:
		return null
	var list: Array[Node] = root.find_children("*", "MeshInstance3D", true, false)
	if list.is_empty():
		root.free()
		return null
	var mi: MeshInstance3D = list[0] as MeshInstance3D
	mi.get_parent().remove_child(mi)
	root.free()
	return mi
