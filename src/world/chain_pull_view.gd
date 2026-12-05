class_name ChainPullView
extends Node3D
## Das Finale als riesiger Kettenzug: Sobald die Kettenrodung (P10) läuft und noch Urwald steht,
## ziehen mehrere Bulldozer-Paare Schiffs-Ankerketten im Fächer über die Rodungsfront; der
## restliche Urwald fällt dahinter in Wellen (die Fall-Welle des Waldes, [FallWave]). Reine
## Darstellung: Die Paare folgen dem Rodungsradius und stehen dort, wo die Welle ohnehin läuft.
##
## Vier Paare stehen auf festen Weltplätzen nahe dem Spieler (Raster [constant FAN_SPACING_M]
## entlang der Front, siehe [ChainSlots]; sie hängen nicht am Spieler, sondern springen erst,
## wenn er weit weg ist), zwei weitere auf festen Winkeln zum Start-Anker des Finales.
## Jedes Paar zieht im Takt [constant CYCLE_S]:
## einhaken, anrucken (rollt [constant PULL_M] vom Wald weg), nachlassen, nachsetzen. Bulldozer,
## Kette und Gelände wie bei [CrewChains].

## Paare im Fächer um den Spieler und weit abseits (Winkel zum Spieler, rad).
const FAN_PAIRS: int = 4
const FAN_SPACING_M: float = 70.0
const FAR_ANGLES: Array[float] = [2.1, -2.3]
## Abstand der Bulldozer (m) im Finale (breiter als bei den Crews) und Zugweg (m).
const SPAN: float = 24.0
const PULL_M: float = 7.0
## Dauer eines Zugs (s), Anteil davon, in dem angezogen wird.
const CYCLE_S: float = 7.0
const HEAVE: float = 0.62
## Abstand (m) der Bulldozer-Mitte hinter der Waldkante vor dem Zug.
const INSET_M: float = 13.0
## Höchstzahl Kettensegmente je Paar.
const MAX_SEGMENTS: int = 40
## Staub am Haken, wenn der Zug einsetzt: so weit (m) vom Betrachter noch zu sehen.
const DUST_RANGE: float = 400.0

var origin: WorldOrigin = WorldOrigin.new()
var terrain: Terrain = null
var pattern: ClearingPattern = null
var effects: FellingEffects = null
## Läuft das Finale gerade (zuletzt gesetzt)?
var active: bool = false
## Sichtbare Paare im letzten Bild (Tests, Screenshots).
var pairs_shown: int = 0

var _pairs: Array[Node3D] = []
var _chain_mm: MultiMeshInstance3D
var _chain_far_mm: MultiMeshInstance3D
var _time: float = 0.0
var _eye: Vector3 = Vector3.ZERO
var _player: Vector2 = Vector2.ZERO
var _fov: float = 75.0
var _view_px: float = 720.0
var _heaved: Array[bool] = []
## Beim Start des Finales eingefroren: Anker (θ) und Platzzahl des Rasters.
var _latched: bool = false
var _anchor: float = 0.0
var _slots: int = 1


func _init() -> void:
	name = "ChainPull"


## Verbindet die Darstellung mit Welt, Gelände und Rodungsmuster.
func setup(
	p_origin: WorldOrigin, p_terrain: Terrain, p_pattern: ClearingPattern, p_effects: FellingEffects
) -> void:
	origin = p_origin
	terrain = p_terrain
	pattern = p_pattern
	effects = p_effects
	var total: int = FAN_PAIRS + FAR_ANGLES.size()
	_chain_mm = CrewChains.make_mm(self, "Chains", false, total * MAX_SEGMENTS)
	_chain_far_mm = CrewChains.make_mm(self, "ChainsFar", true, total * MAX_SEGMENTS)
	for i: int in total:
		var pair: Node3D = CrewChains.build_pair()
		if pair == null:
			continue
		pair.name = "Pair%d" % i
		pair.visible = false
		add_child(pair)
		_pairs.append(pair)
		_heaved.append(false)


## Kamera (lokal) und Spieler (Welt) für Fächer und Sichtweite.
func follow(eye: Vector3, player_wx: float, player_wz: float) -> void:
	_eye = eye
	_player = Vector2(player_wx, player_wz)


## Anzahl der Paare (Tests).
func pair_count() -> int:
	return _pairs.size()


## Pro Bild: [param on] = Finale läuft, [param rho] = Rodungsradius der Front (m).
func update(on: bool, rho: float, dt: float) -> void:
	active = on and rho > 0.0 and not is_inf(rho) and pattern != null
	if not active:
		_latched = false
	elif not _latched:
		_latched = true
		_anchor = CrewPlan.anchor_for(_player.x, _player.y)
		_slots = ChainSlots.slot_count(rho, FAN_SPACING_M, FAN_PAIRS)
	_time += dt
	pairs_shown = 0
	var near: Array[Transform3D] = []
	var far: Array[Transform3D] = []
	_read_view()
	for i: int in _pairs.size():
		var pair: Node3D = _pairs[i]
		var ok: bool = active
		var spot: Vector3 = Vector3.ZERO
		if ok:
			spot = _spot(i, rho)
			ok = spot.z < INF
		pair.visible = ok
		if not ok:
			continue
		var segs: Array[Transform3D] = _place(i, pair, Vector2(spot.x, spot.y), dt)
		var dist: float = (CrewChains.dozers(pair)[0]).position.distance_to(_eye)
		if dist < CrewChains.NEAR_CHAIN_M:
			near.append_array(segs)
		else:
			far.append_array(segs)
		pairs_shown += 1
	_fill(_chain_mm, near)
	_fill(_chain_far_mm, far)


## Der Platz des Paars [param i]: x/z (Welt) auf der Front und die Richtung nach außen (z =
## INF, wenn dort kein Platz ist: Wasser, Hang, nicht gerodet).
func _spot(i: int, rho: float) -> Vector3:
	var theta: float
	if i < FAN_PAIRS:
		theta = ChainSlots.angle(i, FAN_PAIRS, _slots, CrewPlan.anchor_for(_player.x, _player.y))
	else:
		theta = _anchor + FAR_ANGLES[i - FAN_PAIRS]
	var edge: Vector2 = MachineExtras.front_point(pattern, theta, rho)
	if not pattern.is_forest_land(edge):
		return Vector3(0.0, 0.0, INF)
	var d: Vector2 = Vector2(cos(theta), sin(theta))
	var mid: Vector2 = edge - d * INSET_M
	if (
		terrain != null
		and (terrain.water_depth(mid.x, mid.y) > 0.05 or terrain.slope_deg(mid.x, mid.y) > 28.0)
	):
		return Vector3(0.0, 0.0, INF)
	return Vector3(mid.x, mid.y, theta)


func _place(i: int, pair: Node3D, mid: Vector2, dt: float) -> Array[Transform3D]:
	var theta: float = atan2(mid.y, mid.x)
	var d: Vector2 = Vector2(cos(theta), sin(theta))
	var heading: float = atan2(-d.x, -d.y)
	var phase: float = fposmod(_time / CYCLE_S + float(i) * 0.37, 1.0)
	var pull: float = PULL_M * smoothstep(0.0, HEAVE, phase) * (1.0 - smoothstep(HEAVE, 1.0, phase))
	var apex: Vector2 = mid + d * (INSET_M + 1.2)
	var org: Vector2 = Vector2(origin.x, origin.z)
	var ground: Callable = (
		terrain.height if terrain != null else func(_x: float, _z: float) -> float: return 0.0
	)
	var pose: CrewChains.Pose = CrewChains.pose_pair(
		mid, heading, pull, apex, SPAN, ground, org, clampf(pull / PULL_M, 0.0, 1.0)
	)
	var dist: float = Vector3(mid.x - origin.x, 0.0, mid.y - origin.z).distance_to(_eye)
	var sc: float = CrewPose.min_scale(dist, 5.8, _fov, _view_px)
	var moving: bool = pull > 0.05 and pull < PULL_M * 0.995
	var ds: Array[Node3D] = CrewChains.dozers(pair)
	for k: int in 2:
		var dz: Node3D = ds[k]
		var base: Vector3 = dz.get_meta("base_scale", dz.scale)
		dz.set_meta("base_scale", base)
		var rock: Basis = CrewChains.sway(
			_time, k + 2 * i, moving and dist < CrewMachines.ANIM_RANGE
		)
		dz.transform = Transform3D(
			pose.transforms[k].basis * rock * Basis.from_scale(base * sc), pose.transforms[k].origin
		)
		dz.visible = dist < CrewPlan.MACHINE_RANGE * 2.0
		CrewFigures.play(dz, "Drive" if moving else "Idle")
		if dist < CrewMachines.ANIM_RANGE:
			CrewFigures.advance(dz, dt)
	# Staubwolke am Haken, wenn der Zug einsetzt.
	var heaving: bool = phase > 0.05 and phase < HEAVE
	if heaving and not _heaved[i] and dist < DUST_RANGE and effects != null:
		var ay: float = ground.call(apex.x, apex.y) as float
		effects.dust(Vector3(apex.x - origin.x, ay, apex.y - origin.z), 1.8)
	_heaved[i] = heaving
	var out: Array[Transform3D] = []
	for xf: Transform3D in CrewChains.segments(pose.points, MAX_SEGMENTS):
		var b: Basis = xf.basis
		out.append(
			Transform3D(
				Basis(b.x * sc * CrewChains.THICK, b.y * sc * CrewChains.THICK, b.z), xf.origin
			)
		)
	return out


func _read_view() -> void:
	if not is_inside_tree():
		return
	var vp: Viewport = get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam != null:
		_fov = cam.fov
	if vp != null:
		_view_px = maxf(vp.get_visible_rect().size.y, 1.0)


func _fill(mmi: MultiMeshInstance3D, xfs: Array[Transform3D]) -> void:
	var mm: MultiMesh = mmi.multimesh
	var n: int = mini(xfs.size(), mm.instance_count)
	for i: int in n:
		mm.set_instance_transform(i, xfs[i])
	mm.visible_instance_count = n
	mmi.visible = n > 0
