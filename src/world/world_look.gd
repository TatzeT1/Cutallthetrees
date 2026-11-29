class_name WorldLook
extends RefCounted
## Licht, Himmel, Nebel und Farbstimmung der Ego-Welt (M3 Teil C). Verbindet drei Quellen:
## - den **Taghimmel der Szene** (warme Sonne, Farbverlauf-Himmel, getönter Nebel; Werte aus
##   scenes/main.tscn, hier nur gemerkt),
## - den **Standort** (Nebeldichte und Weltraum-Anteil aus [FirstPersonRig], auch während
##   der Aufstiegsfahrt),
## - die **Stimmung** ([WorldMood]: Bodenzustand, Smog, Sättigung je nach Fortschritt).
##
## Der Nebel wird mit [constant FOG_RENDER_SCALE] dünner gezeichnet als die Sichtweite des
## Standorts (Rechengröße für die Passung, [VantageMath]); so bleiben die Farben nah und
## mittel kräftig (Cartoon-Look), der Smog dichtet ihn mit dem Fortschritt wieder an.
## Die Environment-Ressource wird kopiert, die Szene bleibt unverändert.

## Gezeichneter Nebel relativ zur Sichtweiten-Dichte des Standorts.
const FOG_RENDER_SCALE: float = 0.5
## Himmel im Weltraum ([member VantagePoint.space] = 1): fast schwarz, dünnes Horizontband.
const SPACE_SKY_TOP: Color = Color(0.01, 0.015, 0.05)
const SPACE_SKY_HORIZON: Color = Color(0.36, 0.55, 0.86)
const SPACE_FOG: Color = Color(0.55, 0.7, 0.92)
## Sonnenlicht im Weltraum (fast weiß, ohne Abendrot und Smog).
const SPACE_SUN: Color = Color(1.0, 0.98, 0.95)
## Der Smog färbt den Himmel nur am Horizont stark, oben schwach.
const SKY_TOP_HAZE: float = 0.35

var env: Environment = null
var sun: DirectionalLight3D = null
var mood: WorldMood = WorldMood.from_progress(0.0)

var _sky_mat: ProceduralSkyMaterial = null
var _sky_top: Color = Color.BLACK
var _sky_horizon: Color = Color.BLACK
var _ground_horizon: Color = Color.BLACK
var _ground_bottom: Color = Color.BLACK
var _fog_color: Color = Color.BLACK
var _sun_color: Color = Color.WHITE
var _sun_energy: float = 1.0
var _space: float = -1.0
var _mood_progress: float = -1.0


## Merkt sich Himmel, Nebel und Sonne der Szene; [param environment] bekommt eine eigene
## Kopie der Environment-Ressource.
func capture(environment: WorldEnvironment, p_sun: DirectionalLight3D) -> void:
	sun = p_sun
	if sun != null:
		_sun_color = sun.light_color
		_sun_energy = sun.light_energy
	if environment == null or environment.environment == null:
		return
	environment.environment = environment.environment.duplicate(true) as Environment
	env = environment.environment
	_fog_color = env.fog_light_color
	if env.sky != null:
		_sky_mat = env.sky.sky_material as ProceduralSkyMaterial
	if _sky_mat != null:
		_sky_top = _sky_mat.sky_top_color
		_sky_horizon = _sky_mat.sky_horizon_color
		_ground_horizon = _sky_mat.ground_horizon_color
		_ground_bottom = _sky_mat.ground_bottom_color


## Neue Stimmung (nur bei Änderung des Fortschritts wirksam).
func set_mood(m: WorldMood) -> bool:
	if m == null or is_equal_approx(m.progress, _mood_progress):
		return false
	mood = m
	_mood_progress = m.progress
	_space = -1.0
	return true


## Gezeichnete Nebeldichte für die Sichtweiten-Dichte [param view_density] des Standorts.
func fog_density_for(view_density: float) -> float:
	return maxf(view_density, 0.0) * FOG_RENDER_SCALE * mood.fog_density_scale


## Überträgt Nebeldichte und Weltraum-Anteil [param space] (0..1) auf Environment, Himmel
## und Sonne. Teure Farbänderungen nur, wenn sich Weltraum-Anteil oder Stimmung ändern.
func apply(view_density: float, space: float) -> void:
	if env == null:
		return
	var density: float = fog_density_for(view_density)
	# Relativ vergleichen: is_equal_approx hält 2e-6 und 7e-6 für gleich.
	if absf(env.fog_density - density) > density * 1e-4:
		env.fog_density = density
	if absf(space - _space) < 1e-4:
		return
	_space = space
	var haze_fog: Color = mood.tint_haze(_fog_color)
	env.fog_light_color = haze_fog.lerp(SPACE_FOG, space)
	env.adjustment_saturation = lerpf(mood.saturation, 1.0, space * 0.5)
	if sun != null:
		# Im Weltraum scheint die Sonne ungefiltert (der Smog liegt unten in der Luft); sonst
		# wirken Stationsteile und Fensterrahmen ockerbraun.
		sun.light_color = (_sun_color * mood.sun_color).lerp(SPACE_SUN, space)
		sun.light_energy = _sun_energy * mood.sun_energy_scale
	if _sky_mat == null:
		return
	var top: Color = _sky_top.lerp(WorldMood.SMOG_COLOR, mood.haze * SKY_TOP_HAZE)
	var horizon: Color = mood.tint_haze(_sky_horizon)
	var ground_h: Color = mood.tint_haze(_ground_horizon)
	# Aus der Höhe liegt der Erdrand unter der Waagerechten; dort zeigt der Himmel seine
	# „Boden“-Farben, deshalb werden sie ebenfalls zum Weltraum überblendet.
	_sky_mat.sky_top_color = top.lerp(SPACE_SKY_TOP, space)
	_sky_mat.sky_horizon_color = horizon.lerp(SPACE_SKY_HORIZON, space * 0.6)
	_sky_mat.ground_horizon_color = ground_h.lerp(SPACE_SKY_TOP, space)
	_sky_mat.ground_bottom_color = _ground_bottom.lerp(SPACE_SKY_TOP, space)


## Aktuelle Himmelsfarben (für Tests): oben, Horizont.
func sky_colors() -> PackedColorArray:
	if _sky_mat == null:
		return PackedColorArray()
	return PackedColorArray([_sky_mat.sky_top_color, _sky_mat.sky_horizon_color])
