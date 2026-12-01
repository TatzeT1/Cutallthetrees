class_name SaleHandoverView
extends Node3D
## Sichtbare Übergabe beim Holzankauf (Playtest-Runde 2, Paket A, Teil 3; Zeitplan in
## [SaleHandover]): Die Stämme wandern auf einem Bogen von der Trage (bzw. der Pritsche des
## Pick-ups) auf die Waagschale, die Waage wiegt ([method HandLogView.weigh]), dann fliegen
## Münzen von der Theke zum Spieler und der Erlös erscheint ([signal paid]). Dazu der kurze Flug
## eines aufgehobenen Stamms vom Boden auf die Trage ([method fly_in]).
##
## Reine Darstellung: Abgerechnet hat der Kern schon beim Befehl. Hängt an der Welt (lokale
## Koordinaten = global); [method shift_origin] verschiebt laufende Flüge mit dem Render-Ursprung.

## Die Münzen sind losgeflogen: Erlös, Zahl der Stämme, Ort (global) für die schwebende Anzeige.
signal paid(money: float, count: int, at: Vector3)

## Größe der fliegenden Stämme: beim Abflug wie auf der Trage, bei der Landung wie auf der Waage.
const LOG_SCALE: float = 0.45
const LOG_SCALE_END: float = 0.35
## Flug eines aufgehobenen Stamms zur Trage (s) und seine Bogenhöhe (m).
const PICKUP_S: float = 0.32
## Münzen: Radius, Dicke (m), Farbe.
const COIN_RADIUS: float = 0.075
const COIN_THICK: float = 0.018
const COIN_COLOR: Color = Color(1.0, 0.8, 0.22)
## Ziel der Münzen im Bild (Kamera-System: rechts unten vor dem Auge).
const WALLET: Vector3 = Vector3(0.28, -0.32, -0.55)

var logs: HandLogView = null
var carry: CarryView = null
var rig: PlayerRig = null
## Laufende Übergabe (null = keine) und ihre Uhr (s).
var plan: SaleHandover = null
var time: float = 0.0
## true: Uhr angehalten (Screenshots).
var frozen: bool = false
## Trage-Stufe beim Verkauf (Plätze auf Trage bzw. Karren).
var stage: int = 0

var _truck_at: Vector3 = Vector3.ZERO
var _from: PackedVector3Array = []
var _flying: Array[MeshInstance3D] = []
var _coins: Array[MeshInstance3D] = []
var _knocked: int = 0
var _coin_hit: PackedByteArray = []
var _weighed: bool = false
var _paid: bool = false
var _clock: float = 0.0
## Aufgehobene Stämme im Flug: [Startzeit (s), von (global), Platz auf der Trage].
var _pickups: Array[Array] = []
var _pickup_meshes: Array[MeshInstance3D] = []
var _coin_mat: StandardMaterial3D = null


func setup(p_logs: HandLogView, p_carry: CarryView, p_rig: PlayerRig) -> void:
	name = "SaleHandover"
	logs = p_logs
	carry = p_carry
	rig = p_rig


## Startet die Übergabe [param h] (eine laufende wird sofort abgeschlossen); [param truck_at] =
## globaler Punkt über der Pritsche (Start der Stämme vom Pick-up).
func start(h: SaleHandover, carry_stage: int, truck_at: Vector3) -> void:
	if plan != null:
		finish()
	plan = h
	time = 0.0
	stage = carry_stage
	_truck_at = truck_at
	_from = PackedVector3Array()
	_from.resize(h.count())
	_from.fill(Vector3.INF)
	_knocked = 0
	_coin_hit = PackedByteArray()
	_coin_hit.resize(h.coins())
	_weighed = false
	_paid = false
	while _flying.size() < h.count():
		_flying.append(_log_instance("Flying%d" % _flying.size()))
	while _coins.size() < h.coins():
		_coins.append(_coin_instance(_coins.size()))
	_apply()


## true, solange eine Übergabe läuft.
func active() -> bool:
	return plan != null


## Stämme, die noch auf der Trage liegen und erst abheben (für die Trage-Anzeige).
func carry_left() -> int:
	return plan.carry_left(time) if plan != null else 0


## Aufgehobene Stämme, die noch zur Trage fliegen (die Trage zeigt sie erst nach der Landung).
func incoming() -> int:
	return _pickups.size()


## Zahl der Stämme, die gerade durch die Luft fliegen (Tests, Screenshots).
func flying_count() -> int:
	var n: int = 0
	for mi: MeshInstance3D in _flying:
		if mi.visible:
			n += 1
	return n


## Übergabe sofort zu Ende bringen (Erlös wird gemeldet, alles ausgeblendet).
func finish() -> void:
	if plan == null:
		return
	time = plan.duration()
	_apply()
	_end()


## Uhr auf [param t] (s) stellen und anhalten (Screenshot „mitten im Flug“).
func freeze_at(t: float) -> void:
	frozen = true
	time = t
	if plan != null:
		_apply()


## Ein aufgehobener Stamm fliegt vom globalen Punkt [param from] auf Platz [param slot].
func fly_in(from: Vector3, slot: int) -> void:
	_pickups.append([_clock, from, slot])
	while _pickup_meshes.size() < _pickups.size():
		_pickup_meshes.append(_log_instance("Pickup%d" % _pickup_meshes.size()))


func shift_origin(delta: Vector3) -> void:
	for i: int in _from.size():
		if _from[i].is_finite():
			_from[i] -= delta
	_truck_at -= delta
	for p: Array in _pickups:
		p[1] = (p[1] as Vector3) - delta


func _process(delta: float) -> void:
	_clock += delta
	if plan != null and not frozen:
		time += delta
		_apply()
		if time >= plan.duration():
			_end()
	_update_pickups()


func _apply() -> void:
	var target: Vector3 = logs.scale_global()
	for i: int in plan.count():
		var mi: MeshInstance3D = _flying[i]
		var u: float = plan.flight(i, time)
		if u < 0.0 or u >= 1.0:
			mi.visible = false
			continue
		if not _from[i].is_finite():
			_from[i] = _source(i)
		_place_log(mi, _from[i], target, u, float(i), LOG_SCALE, LOG_SCALE_END)
	for i: int in range(plan.count(), _flying.size()):
		_flying[i].visible = false
	var landed: int = plan.landed(time)
	while _knocked < landed:
		_knocked += 1
		if not frozen:
			AudioManager.play(AudioCues.LOG_KNOCK, target)
	var ph: SaleHandover.Phase = plan.phase(time)
	logs.set_scale_load(landed > 0 and ph != SaleHandover.Phase.DONE)
	if ph != SaleHandover.Phase.FLYING and not _weighed:
		_weighed = true
		logs.weigh()
	if (ph == SaleHandover.Phase.PAYING or ph == SaleHandover.Phase.DONE) and not _paid:
		_paid = true
		if not frozen:
			AudioManager.play(AudioCues.BUY)
		paid.emit(plan.money, plan.count(), target + Vector3.UP * 0.9)
	var counter: Vector3 = logs.counter_global()
	var wallet: Vector3 = _wallet()
	for k: int in _coins.size():
		var c: MeshInstance3D = _coins[k]
		var cu: float = plan.coin_flight(k, time) if k < plan.coins() else -1.0
		c.visible = cu >= 0.0 and cu < 1.0
		if cu >= 1.0 and k < _coin_hit.size() and _coin_hit[k] == 0:
			_coin_hit[k] = 1
			if not frozen:
				AudioManager.play(AudioCues.COIN)
		if not c.visible:
			continue
		var at: Vector3 = SaleHandover.arc(counter, wallet, cu)
		c.global_transform = Transform3D(
			Basis(Vector3.RIGHT, PI * 0.5).rotated(Vector3.UP, cu * TAU * 2.0 + k), at
		)


func _end() -> void:
	for mi: MeshInstance3D in _flying:
		mi.visible = false
	for c: MeshInstance3D in _coins:
		c.visible = false
	plan = null


## Startpunkt von Stamm [param i]: oberster Platz der Trage, sonst über der Pritsche.
func _source(i: int) -> Vector3:
	if plan.is_carry(i) and carry != null:
		return carry.slot_global(plan.from_carry - 1 - i, stage)
	return _truck_at + Vector3(randf_range(-0.4, 0.4), 0.0, randf_range(-0.4, 0.4))


func _wallet() -> Vector3:
	if rig == null:
		return logs.counter_global() + Vector3.UP
	return rig.camera().global_transform * WALLET


func _update_pickups() -> void:
	var kept: Array[Array] = []
	for p: Array in _pickups:
		if (_clock - (p[0] as float)) / PICKUP_S < 1.0:
			kept.append(p)
		elif not frozen:
			AudioManager.play(AudioCues.LOG_KNOCK, p[1] as Vector3)
	_pickups = kept
	for k: int in _pickup_meshes.size():
		var mi: MeshInstance3D = _pickup_meshes[k]
		mi.visible = k < _pickups.size()
		if not mi.visible:
			continue
		var p: Array = _pickups[k]
		var u: float = (_clock - (p[0] as float)) / PICKUP_S
		var to: Vector3 = carry.slot_global(p[2] as int, stage) if carry != null else p[1]
		_place_log(mi, p[1] as Vector3, to, u, 3.0 * k, 1.0, LOG_SCALE)


## Stamm quer zur Flugrichtung, dreht sich im Flug leicht; Größe von [param s0] nach [param s1].
func _place_log(
	mi: MeshInstance3D, from: Vector3, to: Vector3, u: float, seed_v: float, s0: float, s1: float
) -> void:
	var at: Vector3 = SaleHandover.arc(from, to, u)
	var d: Vector3 = to - from
	var yaw: float = atan2(d.x, d.z) + PI * 0.5
	var b: Basis = (
		Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, (u - 0.5) * 0.7 + sin(seed_v) * 0.2)
	)
	var sc: float = lerpf(s0, s1, clampf(u, 0.0, 1.0))
	mi.global_transform = Transform3D(b.scaled(Vector3.ONE * sc), at)
	mi.visible = true


func _log_instance(node_name: String) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = HandLogView.log_mesh()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


func _coin_instance(k: int) -> MeshInstance3D:
	if _coin_mat == null:
		_coin_mat = StandardMaterial3D.new()
		_coin_mat.albedo_color = COIN_COLOR
		_coin_mat.metallic = 0.7
		_coin_mat.roughness = 0.3
		_coin_mat.emission_enabled = true
		_coin_mat.emission = COIN_COLOR * 0.35
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = COIN_RADIUS
	cyl.bottom_radius = COIN_RADIUS
	cyl.height = COIN_THICK
	cyl.radial_segments = 14
	cyl.rings = 1
	cyl.material = _coin_mat
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Coin%d" % k
	mi.mesh = cyl
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi
