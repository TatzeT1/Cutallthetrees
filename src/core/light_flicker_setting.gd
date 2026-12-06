class_name LightFlickerSetting
extends RefCounted
## Einstellung „Flackernde Lichter“ (Barrierefreiheit): schaltet das Flackern der Basis-Lampen ab,
## solange das Leuchtmittel nicht getauscht ist ([BaseLight]). Gespeichert in `settings.cfg`,
## Abschnitt `[access]`, Schlüssel `flicker` (an/aus). Wie [BodyFxSetting].

const SECTION: String = "access"
const KEY: String = "flicker"

## Gilt für die laufende Sitzung (die Hauptszene lädt es beim Start).
static var enabled: bool = true


## Liest die Einstellung aus [param path]; fehlt Datei oder Eintrag, gilt „an“.
static func load_from(path: String) -> bool:
	var cfg: ConfigFile = ConfigFile.new()
	var on: bool = true
	if cfg.load(path) == OK:
		var raw: Variant = cfg.get_value(SECTION, KEY, true)
		on = raw if raw is bool else true
	enabled = on
	return on


## Schreibt die Einstellung nach [param path]; andere Abschnitte bleiben.
static func save_to(path: String) -> Error:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, KEY, enabled)
	return cfg.save(path)
