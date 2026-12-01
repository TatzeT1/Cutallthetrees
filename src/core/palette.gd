class_name Palette
extends RefCounted
## Zentrale Farbpalette der Welt (M5 Schritt 1, „Farbpaletten-Atlas“). Reine Daten und
## Rechnungen, keine Nodes: Boden-Shader, Himmel, Nebel, Licht, Wolken, Atmosphäre und
## das Welt-Feedback ([WorldMood]) holen ihre Farben nur von hier.
##
## Ziel-Look (Wunsch des Users): Cartoon, bunt, „fancy“, nicht realistisch.
## - **Wald** satt und bunt (Smaragd, Limette, Petrol, dazu Blütenkronen).
## - **Rodung** warm statt grau: frisches Gras -> Ocker -> Terrakotta-Sand. Das Welt-Feedback
##   bleibt lesbar (immer wärmer und heller), wird aber nie braun-grau (Plan 2.4 sagte
##   „Beige und Grau“, siehe Änderungslog M5).
## - **Licht** warm, **Schatten** kühl violett getönt (Toon-Shading,
##   [code]toon_light.gdshaderinc[/code]).
## - **Himmel und Nebel je Stufe** ([method stage_look]): unten feucht-minzig, mit der Höhe
##   immer tieferes Blau, im Weltraum Schwarz mit Atmosphärensaum.
## Alle Farben in sRGB; die Shader wandeln über [code]source_color[/code] selbst um.
## [method swatches] ist der Atlas aller benannten Farben (Prüfungen, Atlas-Bild).

# --- Wald -------------------------------------------------------------------------
const CANOPY_DEEP: Color = Color(0.1, 0.5, 0.29)
const CANOPY_MID: Color = Color(0.2, 0.66, 0.28)
const CANOPY_LIGHT: Color = Color(0.58, 0.85, 0.27)
const CANOPY_TEAL: Color = Color(0.07, 0.6, 0.5)
const BLOOM_PINK: Color = Color(0.96, 0.47, 0.72)
const BLOOM_YELLOW: Color = Color(1.0, 0.83, 0.25)
const FOREST_FLOOR: Color = Color(0.26, 0.45, 0.17)

# --- Rodung (Welt-Feedback) ----------------------------------------------------------
## Frisch gerodet: Gras und Farnreste.
const GROUND_GRASS: Color = Color(0.45, 0.74, 0.24)
## Ausgetrocknet: warmes Ocker.
const GROUND_OCHRE: Color = Color(0.93, 0.71, 0.36)
## Ausgelaugt: heller Terrakotta-Sand (warm, nie grau).
const GROUND_SPENT: Color = Color(0.97, 0.72, 0.46)
const SOIL: Color = Color(0.86, 0.53, 0.26)
const SOIL_RED: Color = Color(0.82, 0.36, 0.22)
const STUMP: Color = Color(0.55, 0.34, 0.2)
const PASTURE: Color = Color(0.72, 0.87, 0.35)
const SOY: Color = Color(0.98, 0.85, 0.4)
const ROAD: Color = Color(0.99, 0.92, 0.74)

# --- Wasser und Umland ---------------------------------------------------------------
const RIVER: Color = Color(0.2, 0.7, 0.95)
const OCEAN_DEEP: Color = Color(0.07, 0.36, 0.8)
const OCEAN_SHALLOW: Color = Color(0.18, 0.8, 0.88)
const SURF: Color = Color(0.86, 0.97, 1.0)
const SAVANNA: Color = Color(0.78, 0.82, 0.34)
const SAVANNA_DRY: Color = Color(0.92, 0.78, 0.38)
const ROCK: Color = Color(0.66, 0.5, 0.45)
const SNOW: Color = Color(0.97, 0.98, 1.0)

# --- Gelände (M5.5 Teil 2) ------------------------------------------------------------
## Feuchter Uferstreifen (dunkel, erdig).
const SHORE: Color = Color(0.36, 0.3, 0.2)
## Fels der Tafelberg-Wände: warmer Sandstein (Tepui), Bänder heller und dunkler.
const CLIFF: Color = Color(0.86, 0.56, 0.4)
## Höhenstufen (Nachtrag 6.1b): Gebirgsfels (grau-violett), Hochgras über der Baumgrenze,
## Bergnebelwald (bläuliches Grün), Wasserfall.
const MOUNTAIN_ROCK: Color = Color(0.6, 0.58, 0.66)
## Kalkstein der Schlucht des Nebenflusses (Paket W2), passend zum Dschungel-Kit.
const RAVINE_ROCK: Color = Color(0.37, 0.41, 0.34)
const ALPINE: Color = Color(0.62, 0.74, 0.44)
const CLOUD_FOREST: Color = Color(0.16, 0.48, 0.42)
const WATERFALL: Color = Color(0.72, 0.93, 1.0)
## Seen und Flussarme: flach türkis, tief kräftig blau, Schaumrand, brauner Schlamm (Rodung).
const LAKE_SHALLOW: Color = Color(0.25, 0.82, 0.86)
const LAKE_DEEP: Color = Color(0.1, 0.48, 0.86)
const LAKE_FOAM: Color = Color(0.93, 0.99, 1.0)
const LAKE_MUD: Color = Color(0.6, 0.5, 0.28)
## Grasbüschel: Fuß und Spitze (Instanzen mischen dazwischen).
const GRASS_BASE: Color = Color(0.22, 0.5, 0.17)
const GRASS_TIP: Color = Color(0.56, 0.8, 0.29)

# --- Licht, Wolken, Weltraum ---------------------------------------------------------
## Faktor auf das Sonnenlicht im Schatten (Toon-Shading): kühl violett statt grau.
## Ausnahme: **linearer** Faktor, kein sRGB-Farbwert (wird nicht umgerechnet).
const SHADOW_TINT: Color = Color(0.62, 0.6, 0.92)
## Toon-Licht des Bodens: Helligkeit der Lichtseite und ohne Lichtsaum (der flache Boden
## würde am Horizont sonst aufhellen und verwaschen wirken).
const GROUND_TOON_LIT: float = 0.32
const GROUND_TOON_RIM: float = 0.0
const CLOUD_LIGHT: Color = Color(1.0, 1.0, 1.0)
const CLOUD_SHADE: Color = Color(0.72, 0.77, 0.95)
## Atmosphärensaum aus dem Weltraum: innen hell-türkis, außen tiefblau.
const ATMO_INNER: Color = Color(0.55, 0.9, 1.0)
const ATMO_OUTER: Color = Color(0.18, 0.46, 1.0)
const SPACE_TOP: Color = Color(0.012, 0.016, 0.07)
const SPACE_HORIZON: Color = Color(0.3, 0.62, 1.0)
const SPACE_FOG: Color = Color(0.45, 0.72, 1.0)
const SPACE_SUN: Color = Color(1.0, 0.98, 0.94)
## Dunst aus Brandrodung und Staub: rosiger Abenddunst statt Braungrau. Gemischt wird mit
## erhaltener Sättigung ([method WorldMood.tint_haze]): Blau + Rosé ergibt Flieder, nicht Grau.
const HAZE: Color = Color(0.98, 0.62, 0.66)
## Sonne ohne und mit vollem Dunst.
const SUN_CLEAN: Color = Color(1.0, 0.95, 0.84)
const SUN_HAZE: Color = Color(1.0, 0.8, 0.58)

## Wolken: Bedeckung 0..1 und Zellgröße (m); eingeblendet zwischen diesen Augenhöhen (m),
## also ab dem Frachtflugzeug (5 km, Wolkenschicht in 2,6 km) – darunter lägen sie über der
## Kamera und verdeckten nur den Himmel. Paket W3: Bedeckung 0,42 → 0,28 (aus der Höhe lagen
## große weiße Flächen wie Schneefelder über dem Wald).
const CLOUD_COVER: float = 0.28
const CLOUD_SCALE: float = 20000.0
const CLOUD_FADE_FROM: float = 3200.0
const CLOUD_FADE_TO: float = 4800.0
## Wolken aus großer Höhe durchscheinender (Paket W3): von, bis (m), Deckkraft oben.
const CLOUD_HIGH_FADE: Vector3 = Vector3(25000.0, 150000.0, 0.55)

## Himmel, Nebel und Licht der neun Standorte (Index = Aufstiegsstufe 0..8):
## [Himmel oben, Horizont, Nebel, Faktor Sonnenenergie, Energie Umgebungslicht].
## Unten feucht und minzig, mit der Höhe klarer und tiefer blau.
const STAGE_LOOKS: Array[Array] = [
	[Color(0.29, 0.64, 0.95), Color(0.78, 0.95, 0.93), Color(0.62, 0.86, 0.8), 1.0, 0.3],
	[Color(0.28, 0.62, 0.95), Color(0.78, 0.94, 0.95), Color(0.64, 0.86, 0.86), 1.0, 0.3],
	[Color(0.25, 0.58, 0.94), Color(0.77, 0.93, 0.97), Color(0.64, 0.84, 0.93), 1.02, 0.3],
	[Color(0.23, 0.54, 0.92), Color(0.75, 0.91, 0.98), Color(0.63, 0.82, 0.95), 1.04, 0.3],
	[Color(0.2, 0.5, 0.9), Color(0.72, 0.88, 0.99), Color(0.6, 0.8, 0.96), 1.06, 0.3],
	[Color(0.17, 0.44, 0.87), Color(0.68, 0.85, 0.99), Color(0.57, 0.77, 0.96), 1.08, 0.3],
	[Color(0.1, 0.3, 0.74), Color(0.62, 0.82, 1.0), Color(0.55, 0.74, 0.96), 1.1, 0.3],
	[Color(0.04, 0.12, 0.4), Color(0.5, 0.76, 1.0), Color(0.52, 0.72, 0.98), 1.12, 0.3],
	[Color(0.02, 0.05, 0.2), Color(0.42, 0.7, 1.0), Color(0.5, 0.72, 1.0), 1.14, 0.3],
]


## Himmel, Nebel und Licht an einem Standort (oder zwischen zwei Standorten).
class StageLook:
	extends RefCounted
	var sky_top: Color = Color.BLACK
	var sky_horizon: Color = Color.BLACK
	var fog: Color = Color.BLACK
	## Faktor auf die Sonnenenergie.
	var sun_energy: float = 1.0
	## Energie des Umgebungslichts (Himmel).
	var ambient: float = 0.55


## Anzahl der Standorte mit eigenem Look.
static func stage_count() -> int:
	return STAGE_LOOKS.size()


## Look an der (gebrochenen) Stufe [param stage_f]: zwischen zwei Standorten wird linear
## gemischt (Aufstiegsfahrt); außerhalb begrenzt.
static func stage_look(stage_f: float) -> StageLook:
	var n: int = STAGE_LOOKS.size()
	var s: float = clampf(stage_f, 0.0, float(n - 1)) if is_finite(stage_f) else 0.0
	var i: int = mini(floori(s), n - 1)
	var a: Array = STAGE_LOOKS[i]
	var b: Array = STAGE_LOOKS[mini(i + 1, n - 1)]
	var t: float = s - float(i)
	var look: StageLook = StageLook.new()
	look.sky_top = _mix(a[0] as Color, b[0] as Color, t)
	look.sky_horizon = _mix(a[1] as Color, b[1] as Color, t)
	look.fog = _mix(a[2] as Color, b[2] as Color, t)
	look.sun_energy = lerpf(a[3] as float, b[3] as float, t)
	look.ambient = lerpf(a[4] as float, b[4] as float, t)
	return look


## Mischung ohne Rundungsfehler an den Enden (Standorte zeigen exakt ihre Tabellenwerte).
static func _mix(a: Color, b: Color, t: float) -> Color:
	if t <= 0.0:
		return a
	if t >= 1.0:
		return b
	return a.lerp(b, t)


## Gebrochene Stufe zur Augenhöhe [param eye_height] (m): logarithmisch zwischen den
## Augenhöhen [param heights] der Standorte (aufsteigend). So gleitet der Look während der
## Aufstiegsfahrt stetig von Standort zu Standort.
static func stage_at_height(eye_height: float, heights: PackedFloat64Array) -> float:
	var n: int = heights.size()
	if n == 0 or not is_finite(eye_height):
		return 0.0
	if eye_height <= heights[0]:
		return 0.0
	for i: int in range(1, n):
		if eye_height <= heights[i]:
			var lo: float = log(maxf(heights[i - 1], 1e-3))
			var hi: float = log(maxf(heights[i], 1e-3))
			if hi - lo <= 1e-9:
				return float(i)
			return float(i - 1) + clampf((log(eye_height) - lo) / (hi - lo), 0.0, 1.0)
	return float(n - 1)


## Deckkraft der Wolkenschicht 0..1 bei Augenhöhe [param eye_height] (m).
static func cloud_amount(eye_height: float) -> float:
	if not is_finite(eye_height):
		return 0.0
	return smoothstep(CLOUD_FADE_FROM, CLOUD_FADE_TO, eye_height)


## Deckkraft der Wolkenschicht aus großer Höhe (Paket W3): Ab dem Raumgleiter werden die Wolken
## durchscheinender – aus dem Orbit lagen sie sonst wie große weiße Flächen auf dem Wald.
static func cloud_opacity(eye_height: float) -> float:
	if not is_finite(eye_height):
		return 1.0
	return lerpf(
		1.0, CLOUD_HIGH_FADE.z, smoothstep(CLOUD_HIGH_FADE.x, CLOUD_HIGH_FADE.y, eye_height)
	)


## Stärke des Atmosphärensaums 0..1 beim Weltraum-Anteil [param space] (M3: ab der Kapsel).
static func atmosphere_glow(space: float) -> float:
	return smoothstep(0.5, 0.95, space) if is_finite(space) else 0.0


## Dunst am Erdrand im Boden-Shader 0..1 beim Weltraum-Anteil [param space]: schon im
## Ballon ein Hauch, aus dem Orbit eine blaue Kugelkante.
static func limb_haze(space: float) -> float:
	return smoothstep(0.2, 1.0, space) if is_finite(space) else 0.0


## Alle benannten Farben (Atlas), Reihenfolge fest: Wald, Rodung, Wasser/Umland, Licht.
static func swatches() -> Dictionary[String, Color]:
	return {
		"canopy_deep": CANOPY_DEEP,
		"canopy_mid": CANOPY_MID,
		"canopy_light": CANOPY_LIGHT,
		"canopy_teal": CANOPY_TEAL,
		"bloom_pink": BLOOM_PINK,
		"bloom_yellow": BLOOM_YELLOW,
		"forest_floor": FOREST_FLOOR,
		"ground_grass": GROUND_GRASS,
		"ground_ochre": GROUND_OCHRE,
		"ground_spent": GROUND_SPENT,
		"soil": SOIL,
		"soil_red": SOIL_RED,
		"stump": STUMP,
		"pasture": PASTURE,
		"soy": SOY,
		"road": ROAD,
		"river": RIVER,
		"ocean_deep": OCEAN_DEEP,
		"ocean_shallow": OCEAN_SHALLOW,
		"surf": SURF,
		"savanna": SAVANNA,
		"savanna_dry": SAVANNA_DRY,
		"rock": ROCK,
		"snow": SNOW,
		"shore": SHORE,
		"cliff": CLIFF,
		"mountain_rock": MOUNTAIN_ROCK,
		"ravine_rock": RAVINE_ROCK,
		"alpine": ALPINE,
		"cloud_forest": CLOUD_FOREST,
		"waterfall": WATERFALL,
		"lake_shallow": LAKE_SHALLOW,
		"lake_deep": LAKE_DEEP,
		"lake_foam": LAKE_FOAM,
		"lake_mud": LAKE_MUD,
		"grass_base": GRASS_BASE,
		"grass_tip": GRASS_TIP,
		"shadow_tint": SHADOW_TINT,
		"cloud_light": CLOUD_LIGHT,
		"cloud_shade": CLOUD_SHADE,
		"atmo_inner": ATMO_INNER,
		"atmo_outer": ATMO_OUTER,
		"space_top": SPACE_TOP,
		"haze": HAZE,
	}


## Uniform-Werte des Boden-Shaders ([code]forest_ground.gdshader[/code]): Name -> Farbe.
static func ground_shader_params() -> Dictionary[String, Color]:
	return {
		"col_floor": FOREST_FLOOR,
		"col_soil": SOIL,
		"col_soil_red": SOIL_RED,
		"col_pasture": PASTURE,
		"col_soy": SOY,
		"col_stump": STUMP,
		"col_leaf_deep": CANOPY_DEEP,
		"col_leaf_mid": CANOPY_MID,
		"col_leaf_light": CANOPY_LIGHT,
		"col_leaf_teal": CANOPY_TEAL,
		"col_bloom_pink": BLOOM_PINK,
		"col_bloom_yellow": BLOOM_YELLOW,
		"col_savanna": SAVANNA,
		"col_savanna_dry": SAVANNA_DRY,
		"col_rock": ROCK,
		"col_snow": SNOW,
		"col_ocean": OCEAN_DEEP,
		"col_ocean_shallow": OCEAN_SHALLOW,
		"col_surf": SURF,
		"col_river": RIVER,
		"col_road": ROAD,
		"col_shore": SHORE,
		"col_cliff": CLIFF,
		"col_mountain_rock": MOUNTAIN_ROCK,
		"col_ravine_rock": RAVINE_ROCK,
		"col_alpine": ALPINE,
		"col_cloud_forest": CLOUD_FOREST,
		"col_waterfall": WATERFALL,
		"col_lake": LAKE_DEEP,
		"toon_shadow_tint": SHADOW_TINT,
	}


## Uniform-Werte des Wasser-Shaders ([code]water.gdshader[/code]).
static func water_shader_params() -> Dictionary[String, Color]:
	return {
		"col_shallow": LAKE_SHALLOW,
		"col_deep": LAKE_DEEP,
		"col_foam": LAKE_FOAM,
		"col_mud": LAKE_MUD,
		"col_sky": ATMO_INNER,
		"toon_shadow_tint": SHADOW_TINT,
	}


## Uniform-Werte des Gras-Shaders ([code]grass.gdshader[/code]).
static func grass_shader_params() -> Dictionary[String, Color]:
	return {
		"col_base": GRASS_BASE,
		"col_tip": GRASS_TIP,
		"col_dry": GROUND_OCHRE,
		"toon_shadow_tint": SHADOW_TINT,
	}


## Atlas als Farbfeld: [param columns] Spalten, Reihenfolge wie [method swatches].
## Liefert die Farben zeilenweise (Länge = Zeilen × Spalten, Rest schwarz).
static func atlas_colors(columns: int = 8) -> PackedColorArray:
	var cols: int = maxi(columns, 1)
	var list: Array = swatches().values()
	var rows: int = ceili(float(list.size()) / float(cols))
	var out: PackedColorArray = PackedColorArray()
	out.resize(rows * cols)
	out.fill(Color.BLACK)
	for i: int in list.size():
		out[i] = list[i] as Color
	return out


## Wahrgenommene Helligkeit (sRGB, Rec. 601), für Prüfungen der Lesbarkeit.
static func luma(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114
