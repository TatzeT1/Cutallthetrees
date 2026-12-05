class_name GraphicsQuality
extends RefCounted
## Grafik-Stufen (M5.5 Teil 6, Konzept Teil 6 und 0b.6): reine Daten, ohne Nodes.
## „Hoch“ ist der Standard (alle Messwerte in docs/RENDERING.md), „Niedrig“ entlastet schwache
## Rechner: Einzelbaum-Radius 240 m statt 360 m (die Kronendach-Kacheln rücken nach), Nah-Modelle
## nur bis 18 m statt 28 m, keine Schatten, kein Gras und Crews ab 30 m in Stop-Motion (jedes
## vierte Bild).
## Gespeichert in `user://settings.cfg`, Abschnitt `[graphics]`; andere Abschnitte bleiben.

const HIGH: String = "high"
const MEDIUM: String = "medium"
const LOW: String = "low"
## Reihenfolge des Umschalt-Knopfs (Hoch, Mittel, Niedrig, wieder Hoch).
const LEVELS: PackedStringArray = [HIGH, MEDIUM, LOW]
const DEFAULT_LEVEL: String = HIGH
const SECTION: String = "graphics"
const KEY_LEVEL: String = "quality"
## Einzelbaum-Radius der Stufe „Niedrig“ (m, Konzept Teil 6).
const LOW_TREES_RADIUS: float = 240.0
## Radius der Nah-Modelle (m): „Hoch“ wie [constant ForestStreamer.NEAR_RADIUS] (28 m),
## „Niedrig“ 18 m (die Nah-Modelle kosten je Baum ~3.500 Dreiecke, das Mittel-Modell ~200).
const HIGH_NEAR_RADIUS: float = 28.0
const LOW_NEAR_RADIUS: float = 18.0

## Wetter-Optionen (M5.13 Punkt 4): Tageszeit-Zyklus (aus = immer Tag) und Regen-Stärke.
const KEY_DAY_CYCLE: String = "day_cycle"
const KEY_RAIN: String = "rain"
const RAIN_LEVELS: PackedStringArray = ["normal", "light", "off"]
const RAIN_FACTORS: PackedFloat32Array = [1.0, 0.5, 0.0]
const RAIN_KEYS: PackedStringArray = ["MENU_RAIN_NORMAL", "MENU_RAIN_LIGHT", "MENU_RAIN_OFF"]
## Regentropfen-Partikel (Obergrenze) bei „Hoch“ bzw. „Niedrig“ und Stärke 1.
const RAIN_DROPS_HIGH: int = 3200
const RAIN_DROPS_LOW: int = 1200
## Echte Lichter an Maschinen, Stationen, Händlern und Fahrzeugen nachts (Lichter-Budget):
## Rundumlichter in der Reichweite des Spielers, Scheinwerfer am eigenen Fahrzeug.
const LAMPS_HIGH: int = 16
const LAMPS_LOW: int = 8
const SPOTS: int = 2

## Wert des globalen Shader-Parameters `gfx_quality` (Grafik-Stufe 2026-12-05): 0 Niedrig,
## 1 Mittel, 2 Hoch. Die Shader schalten damit teure Effekte ab (Vertex-Wellen, Refraktion ...).
const SHADER_GLOBAL: StringName = &"gfx_quality"

## Gewählte Stufe (eine aus [constant LEVELS]).
var level: String = DEFAULT_LEVEL
var day_cycle: bool = true
var rain: String = RAIN_LEVELS[0]


## Stufe aus einem beliebigen gespeicherten Wert; Unbekanntes ergibt den Standard.
static func sanitize(v: Variant) -> String:
	if v is String and LEVELS.has(v as String):
		return v as String
	return DEFAULT_LEVEL


static func of(p_level: String) -> GraphicsQuality:
	var q: GraphicsQuality = GraphicsQuality.new()
	q.level = sanitize(p_level)
	return q


## Stufe als Zahl: 0 Niedrig, 1 Mittel, 2 Hoch (`graphics_quality`, Shader-Global).
func index() -> int:
	match level:
		LOW:
			return 0
		MEDIUM:
			return 1
	return 2


## Setzt den globalen Shader-Parameter `gfx_quality` (ohne Renderer wirkungslos, aber harmlos).
func apply_shader_global() -> void:
	RenderingServer.global_shader_parameter_set(SHADER_GLOBAL, float(index()))


## Faktor auf den Einzelbaum-Radius ([method ViewEnvelope.trees_radius]).
func trees_radius_scale() -> float:
	return LOW_TREES_RADIUS / ViewEnvelope.TREES_RADIUS if level == LOW else 1.0


## Radius der Nah-Modelle (m).
func near_radius() -> float:
	return LOW_NEAR_RADIUS if level == LOW else HIGH_NEAR_RADIUS


## Dürfen Schatten gerechnet werden (sonst nie, unabhängig von der Höhe)?
func shadows() -> bool:
	return level != LOW


## Grasbüschel um die Kamera.
func grass() -> bool:
	return level != LOW


## Crew-Figuren jenseits [constant CrewPlan.FULL_ANIM_RANGE] nur jedes vierte Bild animiert.
func crew_stop_motion() -> bool:
	return level == LOW


## Regen-Faktor 0..1 aus der Einstellung (Partikel, Ton).
func rain_factor() -> float:
	return RAIN_FACTORS[maxi(RAIN_LEVELS.find(rain), 0)]


## Obergrenze der Regentropfen-Partikel dieser Stufe.
func rain_drops() -> int:
	return RAIN_DROPS_LOW if level == LOW else RAIN_DROPS_HIGH


## Zahl der Rundumlichter, die gleichzeitig brennen dürfen.
func lamp_budget() -> int:
	return LAMPS_LOW if level == LOW else LAMPS_HIGH


## Nächste Regen-Stärke (Umschalt-Knopf).
func next_rain() -> String:
	return RAIN_LEVELS[(maxi(RAIN_LEVELS.find(rain), 0) + 1) % RAIN_LEVELS.size()]


## Übersetzungs-Key der Regen-Stärke.
func rain_key() -> String:
	return RAIN_KEYS[maxi(RAIN_LEVELS.find(rain), 0)]


## Wetter-Optionen von [param o] übernehmen (die Stufe wechselt, die Optionen bleiben).
func carry_from(o: GraphicsQuality) -> GraphicsQuality:
	day_cycle = o.day_cycle
	rain = o.rain
	return self


## Nächste Stufe (Umschalt-Knopf im Einstellungsmenü).
func next_level() -> String:
	return LEVELS[(LEVELS.find(level) + 1) % LEVELS.size()]


## Übersetzungs-Key des Stufennamens.
func name_key() -> String:
	return "MENU_GFX_" + level.to_upper()


## Liest die Stufe aus [param path]; fehlt die Datei oder der Eintrag, gilt der Standard.
static func load_from(path: String) -> GraphicsQuality:
	var cfg: ConfigFile = ConfigFile.new()
	var v: Variant = DEFAULT_LEVEL
	var q: GraphicsQuality = null
	if cfg.load(path) == OK:
		v = cfg.get_value(SECTION, KEY_LEVEL, DEFAULT_LEVEL)
		q = of(sanitize(v))
		var dc: Variant = cfg.get_value(SECTION, KEY_DAY_CYCLE, true)
		q.day_cycle = not (typeof(dc) == TYPE_BOOL and dc == false)
		var r: Variant = cfg.get_value(SECTION, KEY_RAIN, RAIN_LEVELS[0])
		q.rain = r if r is String and RAIN_LEVELS.has(r as String) else RAIN_LEVELS[0]
		return q
	return of(sanitize(v))


## Schreibt die Stufe nach [param path]; andere Abschnitte (Audio, Telemetrie) bleiben.
func save_to(path: String) -> Error:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, KEY_LEVEL, level)
	cfg.set_value(SECTION, KEY_DAY_CYCLE, day_cycle)
	cfg.set_value(SECTION, KEY_RAIN, rain)
	return cfg.save(path)
