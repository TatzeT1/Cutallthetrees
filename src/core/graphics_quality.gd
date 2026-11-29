class_name GraphicsQuality
extends RefCounted
## Grafik-Stufen (M5.5 Teil 6, Konzept Teil 6 und 0b.6): reine Daten, ohne Nodes.
## „Hoch“ ist der Standard (alle Messwerte in docs/RENDERING.md), „Niedrig“ entlastet schwache
## Rechner: Einzelbaum-Radius 240 m statt 360 m (die Kronendach-Kacheln rücken nach), Nah-Modelle
## nur bis 18 m statt 28 m, keine Schatten, kein Gras und Crews ab 30 m in Stop-Motion (jedes
## vierte Bild).
## Gespeichert in `user://settings.cfg`, Abschnitt `[graphics]`; andere Abschnitte bleiben.

const HIGH: String = "high"
const LOW: String = "low"
const LEVELS: PackedStringArray = [HIGH, LOW]
const DEFAULT_LEVEL: String = HIGH
const SECTION: String = "graphics"
const KEY_LEVEL: String = "quality"
## Einzelbaum-Radius der Stufe „Niedrig“ (m, Konzept Teil 6).
const LOW_TREES_RADIUS: float = 240.0
## Radius der Nah-Modelle (m): „Hoch“ wie [constant ForestStreamer.NEAR_RADIUS] (28 m),
## „Niedrig“ 18 m (die Nah-Modelle kosten je Baum ~3.500 Dreiecke, das Mittel-Modell ~200).
const HIGH_NEAR_RADIUS: float = 28.0
const LOW_NEAR_RADIUS: float = 18.0

## Gewählte Stufe (eine aus [constant LEVELS]).
var level: String = DEFAULT_LEVEL


## Stufe aus einem beliebigen gespeicherten Wert; Unbekanntes ergibt den Standard.
static func sanitize(v: Variant) -> String:
	if v is String and LEVELS.has(v as String):
		return v as String
	return DEFAULT_LEVEL


static func of(p_level: String) -> GraphicsQuality:
	var q: GraphicsQuality = GraphicsQuality.new()
	q.level = sanitize(p_level)
	return q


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
	if cfg.load(path) == OK:
		v = cfg.get_value(SECTION, KEY_LEVEL, DEFAULT_LEVEL)
	return of(sanitize(v))


## Schreibt die Stufe nach [param path]; andere Abschnitte (Audio, Telemetrie) bleiben.
func save_to(path: String) -> Error:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, KEY_LEVEL, level)
	return cfg.save(path)
