class_name GymHall
extends Node3D
## Betriebssport-Halle der Werkssiedlung (M5.10 Teil B4): sechs Geräte an den Stellplätzen der
## Halle (`assets/models/gym/`, [GymLayout]) mit ihren Actions, Blickprüfung für E und die
## Kamera- und Standpunkte der Übungen. Hängt als Kind am Gebäudeknoten der [Settlement]
## (Koordinaten = Hallen-Koordinaten des Manifests); Wände, Boden und Geräte-Quader laufen über
## [InteriorLayout] wie bei jedem begehbaren Gebäude.
##
## Front und Dach der Halle bleiben eigene Knoten ([constant ROOF], [constant FRONT]), damit eine
## Schnitt-Ansicht sie ausblenden kann ([method set_cutaway]); der Ventilator an der Decke läuft
## ([constant FAN]). Das Laufband bewegt sein Band per UV-Scroll.

const ROOF: String = "gym_hall_roof"
const FRONT: String = "gym_hall_front"
const FAN: String = "fan_rotor"
const MIRROR: String = "gym_hall_mirror"
## Knoten der Halle, die [BuildingMesh] nicht verschmelzen darf.
const KEEP: PackedStringArray = [ROOF, FRONT, FAN, MIRROR]
## Spiegel: helle, leicht bläuliche Fläche statt echter Spiegelung.
const MIRROR_COLOR: Color = Color(0.74, 0.84, 0.9)
## Laufband: Bandgeschwindigkeit (m/s, `belt.speed_mps` im Manifest) und Name des Bands.
const BELT_SPEED: float = 0.817
const BELT_MESH: String = "belt"
## Schlagabstand am Boxsack (s) und erster Treffer nach Beginn (s): passt zur Action `gym_punch`
## der Figur (zwei Schläge je 2 s, Treffer bei Frame 9 und 33).
const BAG_PERIOD: float = 1.0
const BAG_HIT: float = 8.0 / 24.0
## Takt der Figur am Boxsack (s, zwei Schläge).
const PUNCH_CYCLE: float = 2.0 * BAG_PERIOD

var layout: GymLayout = null
## Gerätemodell (`gym_bench_press` …) -> Knoten.
var devices: Dictionary[String, Node3D] = {}

var _players: Dictionary[String, AnimationPlayer] = {}
var _running: Dictionary[String, bool] = {}
var _belt: StandardMaterial3D = null
var _hall: Node3D = null
var _clock: float = 0.0
## Zeit seit Beginn am Boxsack (s) und Zahl der Treffer (−1 = noch keiner).
var _bag_t: float = 0.0
var _bag_hits: int = -1
var _bench_up: bool = false


## Baut die Geräte unter diesem Knoten; [param hall] ist der Gebäudeknoten (Halle aus
## [BuildingMesh], Elternknoten dieses Knotens).
func build(p_layout: GymLayout, p_hall: Node3D) -> void:
	name = "GymHall"
	layout = p_layout
	_hall = p_hall
	for key: String in layout.by_model:
		var d: GymLayout.Device = layout.by_model[key]
		var path: String = GymLayout.DIR + key + ".glb"
		if not ResourceLoader.exists(path):
			continue
		var n: Node3D = (load(path) as PackedScene).instantiate() as Node3D
		n.name = key
		_toonify_device(n, key)
		n.position = d.slot
		n.rotation.y = d.yaw
		add_child(n)
		devices[key] = n
		var ap: AnimationPlayer = VehicleModels.player_of(n)
		if ap != null:
			_players[key] = ap
			for a: StringName in ap.get_animation_list():
				ap.get_animation(a).loop_mode = (
					Animation.LOOP_LINEAR if d.actions.has(String(a)) else Animation.LOOP_NONE
				)
	_fix_hall()


## Toon-Material für das Gerät; das Laufband-Band behält sein Standard-Material (UV-Scroll).
func _toonify_device(n: Node3D, key: String) -> void:
	var belt: MeshInstance3D = null
	if key == "gym_treadmill":
		belt = n.find_child(BELT_MESH, true, false) as MeshInstance3D
		if belt != null and belt.mesh != null:
			var src: StandardMaterial3D = belt.get_active_material(0) as StandardMaterial3D
			if src != null:
				_belt = src.duplicate() as StandardMaterial3D
	AssetMeshes.toonify(n)
	if belt != null and _belt != null:
		belt.set_surface_override_material(0, _belt)


## Spiegel, Ventilator und Dach der Halle einrichten.
func _fix_hall() -> void:
	if _hall == null:
		return
	for n: Node in _hall.find_children(MIRROR, "MeshInstance3D", true, false):
		var m: StandardMaterial3D = StandardMaterial3D.new()
		m.albedo_color = MIRROR_COLOR
		m.metallic = 0.0
		m.roughness = 0.35
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		(n as MeshInstance3D).set_surface_override_material(0, m)
	# Front und Dach mit dem Gebäude-Shader (gedämpftes Himmelslicht innen) wie die Halle.
	var inner: AABB = InteriorLayout.shared().inner_box(GymLayout.HALL)
	for part: String in [ROOF, FRONT]:
		for n: Node in _hall.find_children(part, "MeshInstance3D", true, false):
			var mi: MeshInstance3D = n as MeshInstance3D
			for s: int in mi.mesh.get_surface_count():
				mi.set_surface_override_material(
					s, BuildingMesh.toon_material(mi.mesh.surface_get_material(s), inner)
				)
	var ap: AnimationPlayer = VehicleModels.player_of(_hall)
	if ap != null and ap.has_animation("spin"):
		ap.get_animation("spin").loop_mode = Animation.LOOP_LINEAR
		ap.play("spin")


## Front (Wand mit Tür) und Dach aus- bzw. einblenden (Schnitt-Ansicht von außen oder oben).
func set_cutaway(on: bool) -> void:
	if _hall == null:
		return
	for part: String in [ROOF, FRONT]:
		for n: Node in _hall.find_children(part, "MeshInstance3D", true, false):
			(n as MeshInstance3D).visible = not on


func is_cutaway() -> bool:
	if _hall == null:
		return false
	for n: Node in _hall.find_children(ROOF, "MeshInstance3D", true, false):
		return not (n as MeshInstance3D).visible
	return false


# --- Blickprüfung und Standpunkte ---------------------------------------------------------


## Gerät auf dem Blickstrahl ([param from], [param dir] normiert, global) bis [param max_t] m:
## [Modellname, Abstand] oder [].
func pick(from: Vector3, dir: Vector3, max_t: float) -> Array:
	var best: Array = []
	for key: String in devices:
		var n: Node3D = devices[key]
		if not n.is_visible_in_tree():
			continue
		var d: GymLayout.Device = layout.by_model[key]
		var inv: Transform3D = n.global_transform.affine_inverse()
		var o: Vector3 = inv * from
		var hit: Variant = d.box.grow(0.12).intersects_ray(o, inv.basis * dir)
		if hit == null:
			continue
		var p: Vector3 = hit
		var t: float = p.distance_to(o)
		if t <= max_t and (best.is_empty() or t < (best[1] as float)):
			best = [key, t]
	return best


## Deko (`vending`, `ashtray`) auf dem Blickstrahl bis [param max_t] m: [ID, Abstand] oder [].
func pick_deco(from: Vector3, dir: Vector3, max_t: float) -> Array:
	var inv: Transform3D = global_transform.affine_inverse()
	var o: Vector3 = inv * from
	var best: Array = []
	for id: String in layout.deco:
		var hit: Variant = layout.deco[id].grow(0.1).intersects_ray(o, inv.basis * dir)
		if hit == null:
			continue
		var p: Vector3 = hit
		var t: float = p.distance_to(o)
		if t <= max_t and (best.is_empty() or t < (best[1] as float)):
			best = [id, t]
	return best


## Standpunkt für die Übung am Gerät [param key]: `use_spot` (Füße; bei der Hantelbank auf der
## Bank), Blickrichtung des Spielers (Yaw, rad), Kamera-Ort und -Blick (global). Leer ohne Gerät.
func use_pose(key: String) -> Dictionary:
	var d: GymLayout.Device = layout.by_model.get(key, null)
	var n: Node3D = devices.get(key, null)
	if d == null or n == null:
		return {}
	var spot: Vector3 = d.point("use_spot")
	var fwd: Vector3 = (n.global_transform.basis * Vector3(0.0, 0.0, -1.0)).normalized()
	var uf: Vector3 = (global_transform.basis * d.use_forward).normalized()
	var out: Dictionary = {
		"spot": to_global(spot),
		"yaw": atan2(-uf.x, -uf.z),
		"camera": to_global(d.point("camera_use")),
		"look": (global_transform.basis * d.camera_forward).normalized(),
		"stand": to_global(_stand_point(d)),
		"device": fwd,
	}
	return out


## Wo der Spieler nach der Übung steht (zwischen den Fußpunkten, auf dem Hallenboden).
func _stand_point(d: GymLayout.Device) -> Vector3:
	var fl: Vector3 = d.point("foot_l")
	var fr: Vector3 = d.point("foot_r")
	var mid: Vector3 = (fl + fr) * 0.5 if fl.is_finite() and fr.is_finite() else d.slot
	mid.y = d.slot.y
	return mid


# --- Betrieb -----------------------------------------------------------------------------


## Gerät [param key] läuft ([param on] = true) bzw. steht.
func set_running(key: String, on: bool) -> void:
	_running[key] = on
	var ap: AnimationPlayer = _players.get(key, null)
	if ap == null:
		return
	if not on:
		ap.stop()
		ap.seek(0.0, true)
		return
	match key:
		"gym_bench_press":
			_bench_up = false
			ap.play("bench_press_down")
		"gym_dumbbell_rack":
			ap.play("curl")
		"gym_treadmill":
			ap.play("belt_run")
		"gym_chop_stump":
			ap.play("chop_training")
		"gym_punching_bag":
			_bag_t = 0.0
			_bag_hits = -1
	# Pose des ersten Frames sofort setzen: die Figur greift im selben Frame nach den Griffen.
	if ap.is_playing():
		ap.advance(0.0)


func is_running(key: String) -> bool:
	return _running.get(key, false)


func _process(delta: float) -> void:
	_clock += delta
	if _belt != null and _running.get("gym_treadmill", false):
		_belt.uv1_offset.y = fposmod(_belt.uv1_offset.y - BELT_SPEED * delta, 1.0)
	var bench: AnimationPlayer = _players.get("gym_bench_press", null)
	if bench != null and _running.get("gym_bench_press", false) and not bench.is_playing():
		_bench_up = not _bench_up
		bench.play("bench_press_up" if _bench_up else "bench_press_down")
	var bag: AnimationPlayer = _players.get("gym_punching_bag", null)
	if bag != null and _running.get("gym_punching_bag", false):
		_bag_t += delta
		var hits: int = floori((_bag_t - BAG_HIT) / BAG_PERIOD)
		if hits > _bag_hits:
			_bag_hits = hits
			bag.stop()
			bag.play("swing")


## Zeit (s) in der Gym-Action der Figur am Gerät [param key], im Takt der Geräte-Action
## (Hantelbank: Ablage -> Brust -> Ablage über `bench_press_down`/`_up`; Kurzhanteln und
## Hackstumpf: Lage der Action; Boxsack: zwei Treffer je Takt). −1, wenn das Gerät keinen Takt
## vorgibt (Laufband, Klimmzug) oder nicht läuft.
func cycle_time(key: String) -> float:
	if not _running.get(key, false):
		return -1.0
	if key == "gym_punching_bag":
		return GymFigure.FRAME0 + fposmod(_bag_t, PUNCH_CYCLE)
	var ap: AnimationPlayer = _players.get(key, null)
	if ap == null or ap.assigned_animation == "":
		return -1.0
	var anim: String = ap.assigned_animation
	# Zwischen zwei Richtungen der Hantelbank steht die Action einen Frame am Ende.
	var pos: float = (
		ap.current_animation_position if ap.is_playing() else ap.get_animation(anim).length
	)
	match key:
		"gym_bench_press":
			return pos + (1.0 if anim == "bench_press_up" else 0.0)
		"gym_dumbbell_rack", "gym_chop_stump":
			return pos
	return -1.0


## Zeit seit dem Bau (s; Posen der Figur laufen darauf).
func clock() -> float:
	return _clock
