class_name MapSettings
extends RefCounted
## Einstellung der Minimap (M6 Teil 4): an oder aus. Client-Topf (`docs/MULTIPLAYER.md` R4): steht
## in `settings.cfg`, Abschnitt `[hud]`, nicht im Spielstand und nicht im Zustands-Hash.

const SECTION: String = "hud"
const KEY_MINIMAP: String = "minimap"
const DEFAULT_MINIMAP: bool = true


## Liest den Schalter aus [param path]; fehlt Datei oder Eintrag (oder hat er einen falschen Typ),
## gilt der Standard (an).
static func load_minimap(path: String) -> bool:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(path) != OK:
		return DEFAULT_MINIMAP
	var v: Variant = cfg.get_value(SECTION, KEY_MINIMAP, DEFAULT_MINIMAP)
	return v as bool if typeof(v) == TYPE_BOOL else DEFAULT_MINIMAP


## Schreibt den Schalter nach [param path]; andere Abschnitte (Audio, Grafik) bleiben.
static func save_minimap(path: String, on: bool) -> Error:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, KEY_MINIMAP, on)
	return cfg.save(path)
