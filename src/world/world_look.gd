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

## Tonemapping je Stufe (Niedrig, Mittel, Hoch): Linear wie bisher, ACES, ACES. Belichtung und
## Sättigung gleichen den Look an die bisherigen Farben an (Stylized: satt, nicht ausgewaschen).
const TM_MODE: PackedInt32Array = [0, 3, 3]
const TM_EXPOSURE: PackedFloat32Array = [1.0, 0.72, 0.72]
const TM_SATURATION: PackedFloat32Array = [1.0, 1.25, 1.25]

## Volumennebel (Stufe Hoch): Dichte bei klarem Mittag, Farbe klar bzw. staubig. Aus (0): Er
## legt über die Sichtweite hinaus einen grauen Schleier über Berge und Ferne (Review 2026-12-05).
const VOL_DENSITY: float = 0.0
const VOL_ALBEDO: Color = Color(1.0, 0.97, 0.88)
const VOL_ALBEDO_DUST: Color = Color(0.9, 0.74, 0.52)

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
## Schattenweite (m) der Lichtquelle bei hohem bzw. tief stehendem Licht (Szene: 50 m).
const SUN_SHADOW_M: float = 50.0
const LOW_SUN_SHADOW_M: float = 32.0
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
var _quality: GraphicsQuality = GraphicsQuality.new()
var _base_exposure: float = 1.0
var _tm_saturation: float = 1.0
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
## Tageszeit und Wetter (M5.13 Punkt 4, [SkyLook]); Standard = klarer Mittag, dann ändert sich
## gegenüber dem Stand vor M5.13 nichts.
var _sky: SkyLook = SkyLook.new()
var _sky_key: Vector4 = Vector4(-1.0, 0.0, 0.0, 0.0)
var _flash: float = 0.0
var _eye_h: float = 0.0
## true: Die Lichtquelle zeigt den Mond (Nacht), sonst die Sonne.
var _moon: bool = false
var _light_dir: Vector3 = Vector3.ZERO
var _sun_color_now: Color = Color.WHITE


## Merkt sich die Sonne der Szene; [param environment] bekommt eine eigene Kopie der
## Environment-Ressource samt Himmel.
func capture(environment: WorldEnvironment, p_sun: DirectionalLight3D) -> void:
	sun = p_sun
	if sun != null:
		_sun_energy = sun.light_energy
		_sun_color_now = sun.light_color
	_heights = ViewEnvelope.heights()
	if environment == null or environment.environment == null:
		return
	environment.environment = environment.environment.duplicate(true) as Environment
	env = environment.environment
	_ground_contrast = env.adjustment_contrast
	_base_exposure = env.tonemap_exposure
	if env.sky != null:
		_sky_mat = env.sky.sky_material as ShaderMaterial
	apply_quality(_quality)


## Grafik-Stufe für Licht und Atmosphäre (Grafik-Runde 2026-12-05): Tonemapping, Umgebungs-
## verdeckung (SSAO/SSIL), Glühen, Volumennebel (Lichtstrahlen im Wald) und Schattenweichheit je
## Stufe. Niedrig bleibt exakt der Look vor der Runde (linear, keine Zusatz-Effekte).
func apply_quality(q: GraphicsQuality) -> void:
	_quality = q if q != null else GraphicsQuality.new()
	var lv: int = _quality.index()
	_tm_saturation = TM_SATURATION[lv]
	if env != null:
		env.tonemap_mode = TM_MODE[lv] as Environment.ToneMapper
		env.tonemap_exposure = _base_exposure * TM_EXPOSURE[lv]
		env.tonemap_white = 1.0
		env.ssao_enabled = lv >= 1
		env.ssao_radius = 1.6
		env.ssao_intensity = 1.5 if lv == 1 else 1.9
		env.ssao_power = 1.4
		env.ssao_detail = 0.4
		env.ssao_light_affect = 0.25
		env.ssil_enabled = lv >= 2
		env.ssil_radius = 4.0
		env.ssil_intensity = 0.6
		env.glow_enabled = lv >= 1
		env.glow_intensity = 0.45
		env.glow_strength = 0.9
		env.glow_bloom = 0.0
		env.glow_hdr_threshold = 1.0
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
		env.volumetric_fog_enabled = false
		env.volumetric_fog_density = 0.0
		env.volumetric_fog_albedo = Color(1.0, 0.96, 0.86)
		env.volumetric_fog_length = 70.0
		env.volumetric_fog_anisotropy = 0.62
		env.volumetric_fog_ambient_inject = 0.0
		env.volumetric_fog_sky_affect = 0.0
	if sun != null:
		sun.shadow_blur = 1.0 if lv < 2 else 1.4
		sun.light_volumetric_fog_energy = 1.0 if lv >= 2 else 0.0
	var sq: RenderingServer.ShadowQuality = (
		RenderingServer.SHADOW_QUALITY_SOFT_LOW
		if lv == 0
		else (
			RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
			if lv == 1
			else RenderingServer.SHADOW_QUALITY_SOFT_HIGH
		)
	)
	RenderingServer.directional_soft_shadow_filter_set_quality(sq)
	_stage_applied = -1.0
	_apply_grade()


## Neue Stimmung (nur bei Änderung des Fortschritts wirksam).
func set_mood(m: WorldMood) -> bool:
	if m == null or is_equal_approx(m.progress, _mood_progress):
		return false
	mood = m
	_mood_progress = m.progress
	_space = -1.0
	return true


## Überträgt Tageszeit und Wetter ([param l]) und die Blitzstärke [param flash] (0..1). Teure
## Farbänderungen nur bei spürbarer Änderung; die Richtung der Lichtquelle folgt Sonne bzw. Mond.
func set_sky(l: SkyLook, flash: float = 0.0) -> void:
	if l == null:
		return
	_sky = l
	var key: Vector4 = Vector4(
		roundf(l.day * 100.0) + roundf(l.twilight * 100.0) * 1000.0,
		roundf(l.cloud * 100.0) + roundf(l.mist * 100.0) * 1000.0,
		roundf(sin(l.sun_elev) * 100.0),
		roundf(l.rain * 100.0)
	)
	if key != _sky_key:
		_sky_key = key
		_stage_applied = -1.0
	_apply_light_dir()
	if absf(flash - _flash) > 0.01 or (flash == 0.0 and _flash != 0.0):
		_flash = flash
		_apply_sun_energy()
		_apply_grade()
		if _sky_mat != null:
			_sky_mat.set_shader_parameter("flash", flash)


## Aktuelle Darstellungswerte (für Tests und die Lichter).
func sky_look() -> SkyLook:
	return _sky


## Sonne bzw. Mond: Richtung der Lichtquelle, nur bei Änderung (jede Änderung rechnet die
## Schatten neu).
func _apply_light_dir() -> void:
	if sun == null:
		return
	var moon: bool = _sky.sun_dir.y < 0.0
	var dir: Vector3 = _sky.moon_dir if moon else _sky.sun_dir
	if moon != _moon:
		_moon = moon
		_stage_applied = -1.0
	if dir.distance_to(_light_dir) < 0.004:
		return
	_light_dir = dir
	# Tief stehendes Licht wirft Schatten weit (viel mehr Schattenwerfer, Draw-Calls): die
	# Schattenweite schrumpft dann auf [constant LOW_SUN_SHADOW_M].
	sun.directional_shadow_max_distance = lerpf(
		LOW_SUN_SHADOW_M, SUN_SHADOW_M, smoothstep(0.1, 0.45, dir.y)
	)
	var up: Vector3 = Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT
	sun.basis = Basis.looking_at(-dir, up)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("sun_dir_u", _sky.sun_dir)
		_sky_mat.set_shader_parameter("moon_dir_u", _sky.moon_dir)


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
	_eye_h = maxf(eye_height, 0.0)
	var density: float = fog_density_for(view_density, space) * SkyPalette.fog_scale(_sky, _eye_h)
	# Relativ vergleichen: is_equal_approx hält 2e-6 und 7e-6 für gleich.
	if absf(env.fog_density - density) > density * 1e-4:
		env.fog_density = density
	var st: float = Palette.stage_at_height(eye_height, _heights) if eye_height >= 0.0 else 0.0
	_apply_volumetric()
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
	var l: SkyLook = _sky
	env.fog_light_color = SkyPalette.fog_color(mood.tint_haze(look.fog), l).lerp(
		Palette.SPACE_FOG, space
	)
	env.fog_sun_scatter = l.mist * 0.35 * l.day
	_base_saturation = lerpf(mood.saturation * SATURATION_GAIN, 1.05, space * 0.5)
	_apply_grade()
	_base_ambient = SkyPalette.ambient_energy(look.ambient * AMBIENT_GAIN, l)
	_apply_grade()
	var amb_day: Color = look.sky_horizon.lerp(look.sky_top, 0.35)
	env.ambient_light_color = SkyPalette.ambient_color(amb_day, l).lerp(
		Palette.SPACE_HORIZON, space
	)
	if sun != null:
		# Im Weltraum scheint die Sonne ungefiltert (der Dunst liegt unten in der Luft).
		var sun_day: Color = mood.sun_color.lerp(Color.WHITE, SUN_WHITEN)
		_sun_color_now = SkyPalette.sun_color(sun_day, l).lerp(Palette.SPACE_SUN, space)
		_sun_energy_now = (
			_sun_energy
			* look.sun_energy
			* mood.sun_energy_scale
			* SUN_GAIN
			* SkyPalette.sun_energy(l)
		)
		if _moon:
			_sun_color_now = SkyPalette.MOON_LIGHT.lerp(Palette.SPACE_SUN, space)
			_sun_energy_now = SkyPalette.moon_energy(l) * lerpf(1.0, 0.0, space)
		_apply_sun_energy()
	if _sky_mat == null:
		return
	var top: Color = look.sky_top.lerp(WorldMood.SMOG_COLOR, mood.haze * SKY_TOP_HAZE)
	top = SkyPalette.sky_top(top, l)
	var horizon: Color = SkyPalette.sky_horizon(mood.tint_haze(look.sky_horizon), l)
	# Paket W3: Unter dem (abgesenkten) Horizont zeigt der Himmel nur noch die Dunstfarbe – der
	# Boden verschwindet vor der Fernebene in derselben Farbe, es gibt keine Kante und keinen
	# dunklen Streifen zwischen Erdrand und Himmel mehr.
	_haze = horizon.lerp(Palette.SPACE_HORIZON, space * 0.6)
	var top_now: Color = top.lerp(Palette.SPACE_TOP, space)
	_sky_mat.set_shader_parameter("sky_top", top_now)
	_publish_sky(top_now, _haze)
	_sky_mat.set_shader_parameter("sky_horizon", _haze)
	_sky_mat.set_shader_parameter("ground_horizon", _haze)
	var floor_c: Color = Palette.FOREST_FLOOR.lerp(SkyPalette.NIGHT_TOP, l.night())
	_sky_mat.set_shader_parameter("ground_bottom", _haze.lerp(floor_c, 0.25))
	_sky_mat.set_shader_parameter("space", space)
	_sky_mat.set_shader_parameter("sky_grade", Vector3(SKY_GRADE.r, SKY_GRADE.g, SKY_GRADE.b))
	var cover: float = SkyPalette.cloud_cover(l)
	_sky_mat.set_shader_parameter(
		"cloud_amount", lerpf(1.0 - Palette.cloud_amount(eye_height), 1.0, cover)
	)
	_sky_mat.set_shader_parameter("cloud_cover", cover)
	_sky_mat.set_shader_parameter("cloud_light", SkyPalette.cloud_light(Palette.CLOUD_LIGHT, l))
	_sky_mat.set_shader_parameter("cloud_shade", SkyPalette.cloud_shade(Palette.CLOUD_SHADE, l))
	_sky_mat.set_shader_parameter(
		"sun_color", SkyPalette.sun_color(mood.sun_color, l).lerp(Palette.SPACE_SUN, space)
	)
	_sky_mat.set_shader_parameter("sun_dir_u", l.sun_dir)
	_sky_mat.set_shader_parameter("moon_dir_u", l.moon_dir)
	_sky_mat.set_shader_parameter("moon_color", SkyPalette.MOON_LIGHT.lerp(Color.WHITE, 0.45))
	_sky_mat.set_shader_parameter("moon_vis", smoothstep(0.55, 0.95, l.night()) * (1.0 - space))
	_sky_mat.set_shader_parameter("star_amount", SkyPalette.star_amount(l))


## Volumennebel (nur Hoch): dünner Dunst in Bodennähe, in dem die Sonnenstrahlen durch die Kronen
## sichtbar werden. Je trockener die Welt, desto dichter und brauner (Staub in der Luft). Aus,
## wenn die Sonne fehlt (Nacht, Luftsicht, keine Schatten) – dann kostet er nichts.
func _apply_volumetric() -> void:
	if env == null or _quality.index() < 2:
		return
	var lit: float = _sky.day * (1.0 - clampf(_sky.cloud * 0.7, 0.0, 0.8))
	var near: float = 1.0 - smoothstep(25.0, 90.0, _eye_h)
	var shadows: float = 1.0 if (sun != null and sun.shadow_enabled) else 0.0
	var d: float = VOL_DENSITY * (1.0 + mood.ground_state * 1.6) * lit * near * shadows
	var on: bool = d > 0.0004
	if env.volumetric_fog_enabled != on:
		env.volumetric_fog_enabled = on
	if on:
		if absf(env.volumetric_fog_density - d) > d * 0.02:
			env.volumetric_fog_density = d
		env.volumetric_fog_albedo = VOL_ALBEDO.lerp(VOL_ALBEDO_DUST, mood.ground_state)


## Himmelsfarben für die Spiegelung im Wasser (globale Shader-Parameter, linear).
func _publish_sky(top_c: Color, horizon_c: Color) -> void:
	var t: Color = top_c.srgb_to_linear()
	var h: Color = horizon_c.srgb_to_linear()
	RenderingServer.global_shader_parameter_set("gfx_sky_top", Vector3(t.r, t.g, t.b))
	RenderingServer.global_shader_parameter_set("gfx_sky_horizon", Vector3(h.r, h.g, h.b))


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
	var aerial: float = _aerial * _sky.day
	env.ambient_light_energy = (
		_base_ambient * lerpf(1.0, AERIAL_AMBIENT, aerial)
		+ SkyPalette.FLASH_AMBIENT_ENERGY * _flash
	)
	env.adjustment_contrast = lerpf(_ground_contrast, AERIAL_CONTRAST, _aerial)
	env.adjustment_saturation = (
		_base_saturation * _tm_saturation * lerpf(1.0, AERIAL_SATURATION, _aerial)
	)


func _apply_sun_energy() -> void:
	if sun == null:
		return
	var gain: float = 1.0 if sun.shadow_enabled else NO_SHADOW_SUN_GAIN
	gain *= lerpf(1.0, AERIAL_SUN_GAIN, _aerial)
	sun.light_energy = _sun_energy_now * gain + SkyPalette.FLASH_SUN_ENERGY * _flash
	sun.light_color = _sun_color_now.lerp(SkyPalette.FLASH_COLOR, clampf(_flash, 0.0, 1.0))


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
