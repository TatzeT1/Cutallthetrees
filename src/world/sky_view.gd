class_name SkyView
extends Node3D
## Darstellung von Tageszeit und Wetter (M5.13 Punkt 4, `docs/HOLZWIRTSCHAFT.md` 17.5): liest
## [SkyState] der Partie, leitet [SkyLook] ab ([method SkyCycle.look]) und überträgt es auf
## [WorldLook] (Sonne, Himmel, Nebel, Umgebungslicht, Blitz-Aufhellung). Dazu
## - Regen als GPU-Partikel um die Kamera (Anzahl nach Stärke, Stufe und Einstellung),
## - Spritzer auf den Werksbändern (CPU-Partikel, nur nahe Bänder),
## - Blitz (gezackter Streifen am Himmel) und Donner (nach Schall-Laufzeit, über [AudioManager]),
## - Regen-Ton, globale Shader-Werte `sky_wet` und `sky_lamp` (nasse Flächen, leuchtende Fenster),
## - die Lichter ([NightLights]).
## Alles ist reine Optik und Ton; der Zufall steckt im Spielstand (Blitznummer, Richtung,
## Entfernung), die Form des Blitzes folgt deterministisch aus der Blitznummer.

## Regen fällt nur in Bodennähe: voll bis [constant RAIN_FULL_H], weg ab [constant RAIN_GONE_H] (m).
const RAIN_FULL_H: float = 60.0
const RAIN_GONE_H: float = 220.0
const RAIN_BOX: float = 34.0
const RAIN_TOP: float = 15.0
const RAIN_LIFETIME: float = 1.15
const SPLASH_RADIUS: float = 20.0
const SPLASH_MAX: int = 64
const SPLASH_REFRESH_S: float = 0.5
## Der Blitz ist sichtbar, solange das Alter unter dieser Zeit (s) liegt.
const BOLT_SHOW_S: float = 0.55
const BOLT_TOP: float = 750.0
const BOLT_SEGMENTS: int = 16
## Donner, der älter ist als Laufzeit + diese Zeit (s), wird nicht mehr nachgeholt.
const THUNDER_STALE_S: float = 9.0
## Regen-Stärke unterhalb dieser Schwelle lässt Partikel und Ton aus.
const RAIN_MIN: float = 0.02

## Gezeigte Werte des letzten Bildes (Tests, Screenshots).
var look_now: SkyLook = SkyLook.new()
## >= 0: Blitz-Zeit (s) festhalten (Screenshots); sonst läuft der Blitz in Echtzeit.
var flash_hold: float = -1.0
## true: Regen springt sofort auf den Zielwert (Screenshots, Tests).
var snap: bool = false
var lights: NightLights = null
var rain_particles: GPUParticles3D = null
var splash: CPUParticles3D = null
var flash_now: float = 0.0
var thunder_count: int = 0

var _world: GameWorld = null
var _bolt: MeshInstance3D = null
var _bolt_mat: StandardMaterial3D = null
var _rain_mat: StandardMaterial3D = null
var _seen_seq: int = -1
var _thunder_done: int = -1
var _flash_t: float = 1.0e6
var _rain_vis: float = 0.0
var _wet_set: float = -1.0
var _lamp_set: float = -1.0
var _splash_acc: float = 0.0


func setup(w: GameWorld) -> void:
	_world = w
	name = "SkyView"
	top_level = true
	_build_rain()
	_build_splash()
	_build_bolt()
	lights = NightLights.new()
	lights.name = "NightLights"
	add_child(lights)
	lights.setup(w)
	apply_quality(w.quality)


## Der Render-Ursprung wurde um [param delta] verschoben: Regen und Blitz mitnehmen.
func shift_origin(delta: Vector3) -> void:
	_bolt.global_position -= delta
	if rain_particles.visible:
		rain_particles.restart()


## Stufe und Einstellungen übernehmen (Partikelzahl, Lichter-Budget).
func apply_quality(q: GraphicsQuality) -> void:
	if rain_particles != null:
		rain_particles.amount = maxi(q.rain_drops(), 16)
	if lights != null:
		lights.apply_quality(q)


## Ein Bild: Zustand lesen, Licht und Himmel setzen, Regen, Blitz, Donner, Lichter.
func update(delta: float) -> void:
	if _world == null:
		return
	var l: SkyLook = _read_look()
	look_now = l
	var cam: Camera3D = _world.rig.camera()
	var eye: Vector3 = cam.global_position if cam.is_inside_tree() else _world.rig.motion.pos
	var h: float = _world.rig.view().height
	_update_flash(l, delta)
	_world.look.set_sky(l, flash_now)
	_update_globals(l)
	var rain: float = l.rain * _world.quality.rain_factor()
	_update_rain(rain, eye, h, delta)
	_update_bolt(l, eye)
	_update_thunder(l)
	AudioManager.set_rain(rain * (1.0 - smoothstep(RAIN_FULL_H, RAIN_GONE_H * 2.0, h)))
	var lamp: float = (
		clampf(l.night() + l.cloud * 0.6 * l.day + l.mist * 0.25 * l.day, 0.0, 1.0)
		* (1.0 - smoothstep(2000.0, 20000.0, h))
	)
	if lights != null:
		lights.update(delta, eye, lamp)


func _read_look() -> SkyLook:
	if not GameManager.is_running():
		return look_now if look_now != null else SkyLook.new()
	var s: GameSession = GameManager.session
	return SkyCycle.look(s.defs.sky, s.state.sky, not _world.quality.day_cycle)


# --- Blitz ----------------------------------------------------------------------------------


func _update_flash(l: SkyLook, delta: float) -> void:
	if l.strike_seq != _seen_seq:
		# Beim ersten Bild nach dem Laden zählt nur ein ganz frischer Blitz.
		if _seen_seq >= 0 or l.strike_age_s < BOLT_SHOW_S:
			_flash_t = l.strike_age_s
		_seen_seq = l.strike_seq
	else:
		_flash_t += delta
	var t: float = flash_hold if flash_hold >= 0.0 else _flash_t
	flash_now = SkyPalette.flash(t) * clampf(l.storm * 2.0, 0.0, 1.0)


func _update_thunder(l: SkyLook) -> void:
	if l.strike_seq <= _thunder_done:
		return
	if l.strike_age_s < l.thunder_delay_s:
		return
	_thunder_done = l.strike_seq
	if l.strike_age_s <= l.thunder_delay_s + THUNDER_STALE_S:
		thunder_count += 1
		AudioManager.play_thunder(l.strike_dist)


func _build_bolt() -> void:
	_bolt = MeshInstance3D.new()
	_bolt.name = "Bolt"
	_bolt.top_level = true
	_bolt.visible = false
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt_mat = StandardMaterial3D.new()
	_bolt_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_bolt_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_bolt_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_bolt_mat.disable_fog = true
	_bolt_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolt_mat.albedo_color = Color(0.9, 0.95, 1.0, 1.0)
	_bolt.material_override = _bolt_mat
	add_child(_bolt)


func _update_bolt(l: SkyLook, eye: Vector3) -> void:
	var t: float = flash_hold if flash_hold >= 0.0 else _flash_t
	var shown: bool = t >= 0.0 and t < BOLT_SHOW_S and l.storm > 0.3 and l.strike_seq > 0
	_bolt.visible = shown
	if not shown:
		return
	var key: int = l.strike_seq
	var built: int = _bolt.get_meta("seq", -1)
	if built != key:
		_bolt.set_meta("seq", key)
		var cam: Camera3D = _world.rig.camera()
		var far: float = cam.far * 0.8 if cam.far > 0.0 else 3000.0
		var dist: float = minf(l.strike_dist, far)
		var dir: Vector3 = Vector3(sin(l.strike_az), 0.0, -cos(l.strike_az))
		var base: Vector3 = Vector3(eye.x, 0.0, eye.z) + dir * dist
		# Den Boden unter dem Einschlag grob an der Kamerahöhe ausrichten.
		base.y = eye.y - 20.0
		var side: Vector3 = dir.cross(Vector3.UP).normalized()
		_bolt.mesh = SkyView.bolt_mesh(key, BOLT_TOP + dist * 0.15, dist * 0.006, side)
		_bolt.global_position = base
	_bolt_mat.albedo_color = Color(0.9, 0.95, 1.0, clampf(flash_now * 1.4, 0.0, 1.0))


## Gezackter Blitz mit Verzweigungen: Streifen von der Wolkendecke ([param height]) zum Boden,
## Breite [param width] (m), seitlich entlang [param side]. Form deterministisch aus
## [param seed_value].
static func bolt_mesh(seed_value: int, height: float, width: float, side: Vector3) -> ArrayMesh:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value * 7919 + 11
	var verts: PackedVector3Array = []
	var idx: PackedInt32Array = []
	var main: PackedVector3Array = _jagged(
		rng, Vector3(0.0, height, 0.0), Vector3.ZERO, side, BOLT_SEGMENTS, height * 0.045
	)
	_strip(verts, idx, main, width, side, 1.0)
	for _b: int in 3:
		var from: int = rng.randi_range(3, BOLT_SEGMENTS - 4)
		var start: Vector3 = main[from]
		var drop: float = rng.randf_range(0.18, 0.4) * start.y
		var lateral: float = rng.randf_range(-1.0, 1.0) * height * 0.16
		var branch: PackedVector3Array = _jagged(
			rng, start, start + side * lateral + Vector3(0.0, -drop, 0.0), side, 7, height * 0.022
		)
		_strip(verts, idx, branch, width * 0.5, side, 0.55)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	var m: ArrayMesh = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


static func _jagged(
	rng: RandomNumberGenerator, a: Vector3, b: Vector3, side: Vector3, n: int, amp: float
) -> PackedVector3Array:
	var out: PackedVector3Array = []
	for i: int in n + 1:
		var f: float = float(i) / float(n)
		var p: Vector3 = a.lerp(b, f)
		if i > 0 and i < n:
			p += side * rng.randf_range(-amp, amp)
		out.append(p)
	return out


static func _strip(
	verts: PackedVector3Array,
	idx: PackedInt32Array,
	path: PackedVector3Array,
	width: float,
	side: Vector3,
	taper: float
) -> void:
	var base: int = verts.size()
	for i: int in path.size():
		var f: float = float(i) / float(path.size() - 1)
		var w: float = width * lerpf(1.0, 0.35, f) * taper
		verts.append(path[i] - side * w)
		verts.append(path[i] + side * w)
	for i: int in path.size() - 1:
		var o: int = base + i * 2
		idx.append_array([o, o + 1, o + 2, o + 1, o + 3, o + 2])


# --- Regen ----------------------------------------------------------------------------------


func _build_rain() -> void:
	rain_particles = GPUParticles3D.new()
	rain_particles.name = "Rain"
	rain_particles.amount = _world.quality.rain_drops()
	rain_particles.lifetime = RAIN_LIFETIME
	rain_particles.local_coords = false
	rain_particles.explosiveness = 0.0
	rain_particles.visibility_aabb = AABB(
		Vector3(-RAIN_BOX, -RAIN_TOP - 8.0, -RAIN_BOX),
		Vector3(RAIN_BOX * 2.0, RAIN_TOP + 12.0, RAIN_BOX * 2.0)
	)
	rain_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain_particles.amount_ratio = 0.0
	rain_particles.preprocess = RAIN_LIFETIME
	var pm: ParticleProcessMaterial = ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(RAIN_BOX * 0.5, 0.3, RAIN_BOX * 0.5)
	pm.direction = Vector3(0.1, -1.0, 0.04)
	pm.spread = 1.5
	pm.initial_velocity_min = 17.0
	pm.initial_velocity_max = 21.0
	pm.gravity = Vector3.ZERO
	rain_particles.process_material = pm
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2(0.012, 0.9)
	_rain_mat = StandardMaterial3D.new()
	_rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rain_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	_rain_mat.billboard_keep_scale = true
	_rain_mat.albedo_color = Color(0.8, 0.9, 1.0, 0.5)
	_rain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Tropfen dicht vor der Kamera blenden aus (sonst riesige Streifen im Bild).
	_rain_mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	_rain_mat.distance_fade_min_distance = 1.2
	_rain_mat.distance_fade_max_distance = 5.0
	quad.material = _rain_mat
	rain_particles.draw_pass_1 = quad
	rain_particles.top_level = true
	add_child(rain_particles)


func _build_splash() -> void:
	splash = CPUParticles3D.new()
	splash.name = "BeltSplash"
	splash.top_level = true
	splash.amount = SPLASH_MAX
	splash.lifetime = 0.4
	splash.local_coords = false
	splash.one_shot = false
	splash.emitting = false
	splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splash.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	splash.emission_points = PackedVector3Array([Vector3.ZERO])
	splash.direction = Vector3.UP
	splash.spread = 55.0
	splash.initial_velocity_min = 0.7
	splash.initial_velocity_max = 1.7
	splash.gravity = Vector3(0.0, -7.0, 0.0)
	splash.scale_amount_min = 0.5
	splash.scale_amount_max = 1.0
	var q: QuadMesh = QuadMesh.new()
	q.size = Vector2(0.14, 0.14)
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.albedo_color = Color(0.85, 0.93, 1.0, 0.8)
	q.material = m
	splash.mesh = q
	add_child(splash)


func _update_rain(rain: float, eye: Vector3, height: float, delta: float) -> void:
	var fade: float = 1.0 - smoothstep(RAIN_FULL_H, RAIN_GONE_H, height)
	var target: float = clampf(rain * fade, 0.0, 1.0)
	var was_on: bool = _rain_vis > RAIN_MIN
	_rain_vis = target if snap else move_toward(_rain_vis, target, delta * 1.5)
	var on: bool = _rain_vis > RAIN_MIN
	if on and not was_on:
		rain_particles.restart()
	rain_particles.visible = on
	rain_particles.amount_ratio = _rain_vis if on else 0.0
	if on:
		rain_particles.global_position = eye + Vector3(0.0, RAIN_TOP, 0.0)
	_rain_mat.albedo_color.a = lerpf(0.28, 0.55, clampf(rain, 0.0, 1.0))
	_update_splash(rain, eye, delta)


## Spritzer auf den Bändern des Werks, nur nahe Bänder und höchstens [constant SPLASH_MAX].
func _update_splash(rain: float, eye: Vector3, delta: float) -> void:
	_splash_acc += delta
	var views: Array[FactoryWorld] = factory_views(_world)
	if views.is_empty() or rain <= RAIN_MIN:
		splash.emitting = false
		return
	if _splash_acc < SPLASH_REFRESH_S:
		return
	_splash_acc = 0.0
	var pts: PackedVector3Array = []
	for works: FactoryWorld in views:
		var cam: Vector3 = works.to_local(eye)
		for p: Vector3 in works.parts.belt_spots():
			if Vector2(p.x - cam.x, p.z - cam.z).length() < SPLASH_RADIUS:
				pts.append(works.to_global(p))
				if pts.size() >= SPLASH_MAX:
					break
	if pts.is_empty():
		splash.emitting = false
		return
	splash.emission_points = pts
	splash.amount = clampi(roundi(float(pts.size()) * 4.0 * rain), 8, SPLASH_MAX * 4)
	splash.emitting = true


## Alle Werks-Ansichten der Welt: das Werk der Partie und Demo-Werke (Screenshots, Benchmark).
static func factory_views(world: GameWorld) -> Array[FactoryWorld]:
	var out: Array[FactoryWorld] = []
	if world == null:
		return out
	if world.works_link != null and world.works_link.works() != null:
		out.append(world.works_link.view)
	for c: Node in world.get_children():
		var fw: FactoryWorld = c as FactoryWorld
		if fw != null and fw.map != null and fw.visible and not out.has(fw):
			out.append(fw)
	return out


## Globale Shader-Werte: Nässe der Flächen und Leuchten (Fenster) nur bei Änderung.
func _update_globals(l: SkyLook) -> void:
	if absf(l.wet - _wet_set) > 0.005:
		_wet_set = l.wet
		RenderingServer.global_shader_parameter_set("sky_wet", l.wet)
	var lamp: float = clampf(l.night() + l.cloud * 0.5 * l.day, 0.0, 1.0)
	if absf(lamp - _lamp_set) > 0.01:
		_lamp_set = lamp
		RenderingServer.global_shader_parameter_set("sky_lamp", lamp)
