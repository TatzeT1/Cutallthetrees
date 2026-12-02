class_name WorldLook
extends RefCounted
## Licht, Himmel, Nebel und Farbstimmung der Ego-Welt (M3 Teil C, Cartoon-Look M5).
## Verbindet drei Quellen:
## - den **Höhen-Look** aus der [Palette] ([method Palette.stage_look]): Himmel, Nebel,
##   Sonne und Umgebungslicht, nach Augenhöhe zwischen den Stützstellen gemischt,
## - die **Höhe** (Nebeldichte und Weltraum-Anteil aus [ViewEnvelope] über [PlayerRig]),
## - die **Stimmung** ([WorldMood]: Bodenzustand, Dunst, Sättigung je nach Fortschritt).
##
## Der Himmel ist ein eigener Sky-Shader ([code]cartoon_sky.gdshader[/code]); die
## Environment-Ressource und ihr Himmel werden kopiert, die Szene bleibt unverändert.
## Der Nebel wird mit [constant FOG_RENDER_SCALE] dünner gezeichnet als die Sichtweite des
## Standorts (Rechengröße für die Passung, [VantageMath]); so bleiben die Farben nah und
## mittel kräftig (Cartoon-Look).

## Gezeichneter Nebel relativ zur Sichtweiten-Dichte des Standorts.
const FOG_RENDER_SCALE: float = 0.2
## Im Weltraum wird der Nebel zusätzlich ausgedünnt (sonst wirkt die Erde verwaschen); den
## Dunst am Erdrand zeichnet der Boden-Shader ([method Palette.limb_haze]).
const SPACE_FOG_SCALE: float = 0.35
## Der Dunst färbt den Himmel nur am Horizont stark, oben schwach.
const SKY_TOP_HAZE: float = 0.3
## Forward+-Abgleich (M5.12, gegen die Compatibility-Bilder von 93fc01d): Das Sonnenlicht ist
## dort etwas schwächer und der Szenen-Kontrast flacher; beides wird hier ausgeglichen.
const SUN_GAIN: float = 1.45
## Ohne Schatten (ab [constant GameWorld.SHADOW_MAX_EYE_HEIGHT]) trifft die Sonne die Baumkronen
## unter Forward+ heller als unter Compatibility; ein Faktor gleicht das aus.
const NO_SHADOW_SUN_GAIN: float = 0.72
const SATURATION_GAIN: float = 0.96
## Das Umgebungslicht füllt unter Forward+ die Schattenseiten stärker auf (flaches Bild).
const AMBIENT_GAIN: float = 1.0
## Luftsicht (ohne Schatten): kräftigerer Kontrast, damit die Kronen klar und satt bleiben.
## Augenhöhen (m), zwischen denen der Luftsicht-Look einblendet.
## Forward+ zeichnet den Himmel heller und violetter als Compatibility; ein Farbfaktor
## gleicht das aus.
## Forward+: Das warme Sonnenlicht färbt Boden und Holz sonst zu orange; etwas Weiß beigemischt.
const SUN_WHITEN: float = 0.35
const SKY_GRADE: Color = Color(0.7, 0.88, 0.86)
const AERIAL_FROM: float = 15.0
const AERIAL_TO: float = 90.0
## Luftsicht: Sonne gedämpft (die hellen Kronenflächen sind unter Forward+ sonst blass).
const AERIAL_SUN_GAIN: float = 0.66
## Luftsicht: Umgebungslicht gedämpft (sonst liegt ein flacher, heller Schleier über den Kronen).
const AERIAL_AMBIENT: float = 0.4
const AERIAL_CONTRAST: float = 1.3
## Luftsicht: Sättigung zusätzlich (die Kronen wirken dort sonst blass).
const AERIAL_SATURATION: float = 1.12

var env: Environment = null
var sun: DirectionalLight3D = null
var mood: WorldMood = WorldMood.from_progress(0.0)
## Zuletzt angewandte gebrochene Stufe (Standort-Look).
var stage_f: float = 0.0

var _sky_mat: ShaderMaterial = null
var _sun_energy: float = 1.0
## Sonnenenergie aus Standort-Look und Stimmung.
var _sun_energy_now: float = 1.0
var _space: float = -1.0
var _stage_applied: float = -1.0
var _mood_progress: float = -1.0
var _heights: PackedFloat64Array = PackedFloat64Array()
## Horizontfarbe des Himmels (Paket W3): Dunst vor der Fernebene und Himmel unter dem Horizont.
var _haze: Color = Color(0.78, 0.95, 0.93)
var _dip: float = -1.0
var _ground_contrast: float = 1.0
var _base_saturation: float = 1.0
var _aerial: float = 0.0
var _base_ambient: float = 0.3


## Merkt sich die Sonne der Szene; [param environment] bekommt eine eigene Kopie der
## Environment-Ressource samt Himmel.
func capture(environment: WorldEnvironment, p_sun: DirectionalLight3D) -> void:
	sun = p_sun
	if sun != null:
		_sun_energy = sun.light_energy
	_heights = ViewEnvelope.heights()
	if environment == null or environment.environment == null:
		return
	environment.environment = environment.environment.duplicate(true) as Environment
	env = environment.environment
	_ground_contrast = env.adjustment_contrast
	if env.sky != null:
		_sky_mat = env.sky.sky_material as ShaderMaterial


## Neue Stimmung (nur bei Änderung des Fortschritts wirksam).
func set_mood(m: WorldMood) -> bool:
	if m == null or is_equal_approx(m.progress, _mood_progress):
		return false
	mood = m
	_mood_progress = m.progress
	_space = -1.0
	return true


## Gezeichnete Nebeldichte für die Sichtweiten-Dichte [param view_density] des Standorts
## beim Weltraum-Anteil [param space].
func fog_density_for(view_density: float, space: float = 0.0) -> float:
	var s: float = lerpf(1.0, SPACE_FOG_SCALE, clampf(space, 0.0, 1.0))
	return maxf(view_density, 0.0) * FOG_RENDER_SCALE * mood.fog_density_scale * s


## Überträgt Nebeldichte, Weltraum-Anteil [param space] (0..1) und den Standort-Look zur
## Augenhöhe [param eye_height] (m; negativ = Stufe 0) auf Environment, Himmel und Sonne.
## Teure Farbänderungen nur, wenn sich Stufe, Weltraum-Anteil oder Stimmung ändern.
func apply(view_density: float, space: float, eye_height: float = -1.0) -> void:
	if env == null:
		return
	var density: float = fog_density_for(view_density, space)
	# Relativ vergleichen: is_equal_approx hält 2e-6 und 7e-6 für gleich.
	if absf(env.fog_density - density) > density * 1e-4:
		env.fog_density = density
	var st: float = Palette.stage_at_height(eye_height, _heights) if eye_height >= 0.0 else 0.0
	# Kimmtiefe nur bei spürbarer Änderung (jede Änderung rechnet das Himmelslicht neu).
	var dip: float = ViewEnvelope.horizon_dip(eye_height)
	if _sky_mat != null and absf(dip - _dip) > maxf(_dip * 0.02, 2e-4):
		_dip = dip
		_sky_mat.set_shader_parameter("horizon_dip", dip)
	# Luftsicht: ab etwa 15 m Augenhöhe wird der Look kräftiger (dunkleres Grün, mehr Kontrast).
	var aerial: float = smoothstep(AERIAL_FROM, AERIAL_TO, maxf(eye_height, 0.0))
	if absf(aerial - _aerial) > 0.01:
		_aerial = aerial
		_apply_grade()
		_apply_sun_energy()
	if absf(space - _space) < 1e-4 and absf(st - _stage_applied) < 1e-3:
		return
	_space = space
	_stage_applied = st
	stage_f = st
	var look: Palette.StageLook = Palette.stage_look(st)
	env.fog_light_color = mood.tint_haze(look.fog).lerp(Palette.SPACE_FOG, space)
	_base_saturation = lerpf(mood.saturation * SATURATION_GAIN, 1.05, space * 0.5)
	_apply_grade()
	_base_ambient = look.ambient * AMBIENT_GAIN
	_apply_grade()
	env.ambient_light_color = look.sky_horizon.lerp(look.sky_top, 0.35).lerp(
		Palette.SPACE_HORIZON, space
	)
	if sun != null:
		# Im Weltraum scheint die Sonne ungefiltert (der Dunst liegt unten in der Luft).
		sun.light_color = mood.sun_color.lerp(Color.WHITE, SUN_WHITEN).lerp(
			Palette.SPACE_SUN, space
		)
		_sun_energy_now = _sun_energy * look.sun_energy * mood.sun_energy_scale * SUN_GAIN
		_apply_sun_energy()
	if _sky_mat == null:
		return
	var top: Color = look.sky_top.lerp(WorldMood.SMOG_COLOR, mood.haze * SKY_TOP_HAZE)
	var horizon: Color = mood.tint_haze(look.sky_horizon)
	# Paket W3: Unter dem (abgesenkten) Horizont zeigt der Himmel nur noch die Dunstfarbe – der
	# Boden verschwindet vor der Fernebene in derselben Farbe, es gibt keine Kante und keinen
	# dunklen Streifen zwischen Erdrand und Himmel mehr.
	_haze = horizon.lerp(Palette.SPACE_HORIZON, space * 0.6)
	_sky_mat.set_shader_parameter("sky_top", top.lerp(Palette.SPACE_TOP, space))
	_sky_mat.set_shader_parameter("sky_horizon", _haze)
	_sky_mat.set_shader_parameter("ground_horizon", _haze)
	_sky_mat.set_shader_parameter("ground_bottom", _haze.lerp(Palette.FOREST_FLOOR, 0.25))
	_sky_mat.set_shader_parameter("space", space)
	_sky_mat.set_shader_parameter("sky_grade", Vector3(SKY_GRADE.r, SKY_GRADE.g, SKY_GRADE.b))
	_sky_mat.set_shader_parameter("cloud_amount", 1.0 - Palette.cloud_amount(eye_height))
	_sky_mat.set_shader_parameter("cloud_light", Palette.CLOUD_LIGHT)
	_sky_mat.set_shader_parameter("cloud_shade", Palette.CLOUD_SHADE)
	_sky_mat.set_shader_parameter("sun_color", mood.sun_color.lerp(Palette.SPACE_SUN, space))


## Horizontfarbe des Himmels (Dunst vor der Fernebene, Paket W3).
func haze_color() -> Color:
	return _haze


## Schaltet die Sonnenschatten (nur in Bodennähe, Plan 3.4) und gleicht die Helligkeit
## aus ([constant NO_SHADOW_SUN_GAIN], Forward+-Wert; der alte Compatibility-Faktor 2,0 entfällt).
func set_shadows(enabled: bool) -> void:
	if sun == null:
		return
	if sun.shadow_enabled != enabled:
		sun.shadow_enabled = enabled
	_apply_sun_energy()


## Kontrast und Sättigung: am Boden (mit Schatten) wie eingestellt, in der Luft kräftiger.
func _apply_grade() -> void:
	if env == null:
		return
	env.ambient_light_energy = _base_ambient * lerpf(1.0, AERIAL_AMBIENT, _aerial)
	env.adjustment_contrast = lerpf(_ground_contrast, AERIAL_CONTRAST, _aerial)
	env.adjustment_saturation = _base_saturation * lerpf(1.0, AERIAL_SATURATION, _aerial)


func _apply_sun_energy() -> void:
	if sun == null:
		return
	var gain: float = 1.0 if sun.shadow_enabled else NO_SHADOW_SUN_GAIN
	gain *= lerpf(1.0, AERIAL_SUN_GAIN, _aerial)
	sun.light_energy = _sun_energy_now * gain


## Aktuelle Himmelsfarben (für Tests): oben, Horizont.
func sky_colors() -> PackedColorArray:
	if _sky_mat == null:
		return PackedColorArray()
	return PackedColorArray(
		[
			_sky_mat.get_shader_parameter("sky_top") as Color,
			_sky_mat.get_shader_parameter("sky_horizon") as Color
		]
	)
