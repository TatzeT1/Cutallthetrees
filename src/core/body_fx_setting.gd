class_name BodyFxSetting
extends RefCounted
## Einstellung „Körpereffekte“ (M6 Teil 1, Barrierefreiheit): schaltet Schwanken, Farbstich und
## Unschärfe nach Bier und Flachmann sowie den Rauch-Dunst ab. Die Hand-Animation bleibt.
## Gespeichert in `settings.cfg`, Abschnitt `[access]`, Schlüssel `body_fx` (an/aus).

const SECTION: String = "access"
const KEY: String = "body_fx"

## Gilt für die laufende Sitzung (die Hauptszene lädt es beim Start).
static var enabled: bool = true


## Stärke 1 (an) bzw. 0 (aus) für [method ConsumeFx.look].
static func strength() -> float:
	return 1.0 if enabled else 0.0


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
