class_name BaseLook
extends Node
## Licht und Umgebung der Basis je Ausbaustufe (Paket B13, `docs/PLAN_BASIS.md` 4.4): eigenes
## `Environment` mit staubigem Dämmer in der Bruchbude (Stufe 1), warmem Werkstattlicht (2),
## kühlem Industrielicht (3) und klarem Labor mit Bloom (4). Ab Stufe 3 gibt es Fenster: ein
## Himmel und ein Panorama aus Bergen und Wald dahinter ([BaseBackdrop]), getönt nach der
## Tageszeit aus [SkyState]. Beim Stufenwechsel läuft ein Effekt: Umgebung blendet über, ein
## heller Blitz am Spieler und ein Ring aus Licht, dazu schalten die Raumlichter flackernd neu ein
## ([BaseRoomsView]).

## Dauer der Überblendung und des Blitzes (s).
const BLEND_S: float = 1.6
const FLASH_S: float = 1.2
## Je Stufe: Umgebungslicht (Farbe, Energie), Nebel (Farbe, Dichte), Belichtung, Glow-Stärke.
const AMBIENT_COLOR: Array[Color] = [
	Color(0.78, 0.66, 0.52),
	Color(0.9, 0.78, 0.6),
	Color(0.78, 0.84, 0.92),
	Color(0.84, 0.92, 1.0),
]
const AMBIENT_ENERGY: PackedFloat32Array = [0.55, 0.5, 0.45, 0.45]
const FOG_COLOR: Array[Color] = [
	Color(0.34, 0.27, 0.2),
	Color(0.3, 0.26, 0.2),
	Color(0.32, 0.36, 0.42),
	Color(0.5, 0.62, 0.74),
]
const FOG_DENSITY: PackedFloat32Array = [0.0035, 0.003, 0.002, 0.0008]
const EXPOSURE: PackedFloat32Array = [1.0, 1.0, 0.92, 0.85]
const GLOW: PackedFloat32Array = [0.0, 0.0, 0.15, 0.4]

var _env: Environment = null
var _rig: Node3D = null
var _backdrop: BaseBackdrop = BaseBackdrop.new()
var _stage: int = 1
var _from: int = 1
var _blend: float = 1.0
var _flash_t: float = 99.0
var _flash: OmniLight3D = null
var _ring: MeshInstance3D = null
var _clock: float = 0.0
var _day: float = 1.0
var _day_t: float = 99.0


## Umgebung [param we] übernehmen; [param rig] ist der Spieler (Ort des Stufen-Effekts).
func setup(we: WorldEnvironment, rig: Node3D) -> void:
	_rig = rig
	_env = we.environment
	_env.glow_enabled = true
	_env.glow_intensity = 0.0
	_env.glow_bloom = 0.0
	_env.glow_hdr_threshold = 1.4
	_env.fog_enabled = true
	_env.fog_light_energy = 1.0
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.adjustment_enabled = true
	_backdrop.name = "Backdrop"
	add_child(_backdrop)
	_flash = OmniLight3D.new()
	_flash.name = "StageFlash"
	_flash.light_color = Color(0.7, 0.95, 1.0)
	_flash.omni_range = 40.0
	_flash.light_energy = 0.0
	add_child(_flash)
	_ring = _make_ring()
	_ring.visible = false
	add_child(_ring)
	_apply(1.0)


## Stufe [param stage] setzen; [param animate]: mit Überblendung und Effekt.
func set_stage(stage: int, animate: bool) -> void:
	if _env == null:
		return
	if animate and stage != _stage:
		_from = _stage
		_blend = 0.0
		_flash_t = 0.0
		if _rig != null:
			_flash.position = _rig.position + Vector3(0.0, 1.6, 0.0)
			_ring.position = Vector3(_rig.position.x, 0.12, _rig.position.z)
	else:
		_from = stage
		_blend = 1.0
	_stage = stage
	_backdrop.visible = stage >= 3
	_apply(_blend)


## Läuft gerade der Stufen-Effekt?
func effect_active() -> bool:
	return _flash_t < FLASH_S or _blend < 1.0


func _process(delta: float) -> void:
	if _env == null:
		return
	_clock += delta
	var dirty: bool = false
	if _blend < 1.0:
		_blend = minf(_blend + delta / BLEND_S, 1.0)
		dirty = true
	if _flash_t < FLASH_S:
		_flash_t += delta
		var k: float = clampf(_flash_t / FLASH_S, 0.0, 1.0)
		_flash.light_energy = 14.0 * pow(1.0 - k, 2.0)
		_ring.visible = k < 1.0
		var r: float = 1.0 + k * 34.0
		_ring.scale = Vector3(r, 1.0, r)
		(_ring.material_override as StandardMaterial3D).albedo_color.a = 0.55 * (1.0 - k)
		_env.adjustment_brightness = 1.0 + 0.5 * pow(1.0 - k, 2.0)
	else:
		_env.adjustment_brightness = 1.0
		_flash.light_energy = 0.0
		_ring.visible = false
	_day_t += delta
	if _day_t > 2.0:
		_day_t = 0.0
		_read_day()
		dirty = true
	if dirty:
		_apply(_blend)


## Tageshelligkeit 0 .. 1 aus [SkyState] für Himmel und Panorama.
func _read_day() -> void:
	if not GameManager.is_running():
		return
	var s: GameSession = GameManager.session
	if s.defs.sky == null:
		return
	var sky: SkyLook = SkyCycle.look(s.defs.sky, s.state.sky)
	_day = sky.day
	# Fensterbilder der Starträume (Morgen, Gewitter, Abend) nach Tageszeit und Wetter.
	WindowPane.apply_all(get_tree(), WindowPanorama.weights(sky), WindowPanorama.brightness(sky))


func _apply(t: float) -> void:
	var a: int = _from - 1
	var b: int = _stage - 1
	var k: float = smoothstep(0.0, 1.0, t)
	_env.ambient_light_color = AMBIENT_COLOR[a].lerp(AMBIENT_COLOR[b], k)
	_env.ambient_light_energy = lerpf(AMBIENT_ENERGY[a], AMBIENT_ENERGY[b], k)
	_env.fog_light_color = FOG_COLOR[a].lerp(FOG_COLOR[b], k)
	_env.fog_density = lerpf(FOG_DENSITY[a], FOG_DENSITY[b], k)
	_env.tonemap_exposure = lerpf(EXPOSURE[a], EXPOSURE[b], k)
	var g: float = lerpf(GLOW[a], GLOW[b], k)
	_env.glow_intensity = g
	_env.glow_bloom = 0.08 * g
	_backdrop.set_day(_day)
	var sky_color: Color = Color(0.42, 0.62, 0.9).lerp(Color(0.02, 0.03, 0.08), 1.0 - _day)
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color(0.05, 0.06, 0.08).lerp(sky_color, 1.0 if _stage >= 3 else 0.0)


## Flacher, wachsender Lichtring des Stufen-Effekts.
func _make_ring() -> MeshInstance3D:
	var tm: TorusMesh = TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	tm.rings = 32
	tm.ring_segments = 6
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.5, 0.9, 1.0, 0.5)
	var n: MeshInstance3D = MeshInstance3D.new()
	n.name = "StageRing"
	n.mesh = tm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n
