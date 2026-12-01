class_name PlaySettings
extends RefCounted
## Spiel-Einstellungen der Installation (Playtest-Runde 2, Paket A, Teil 3): reine Daten ohne
## Nodes, gespeichert in `user://settings.cfg`, Abschnitt `[gameplay]` (andere Abschnitte
## bleiben). Bisher eine: Stämme im Vorbeigehen automatisch aufheben (Standard aus; aufgehoben
## wird mit E, Halten von E nimmt mehrere).

const SECTION: String = "gameplay"
const KEY_AUTO_PICKUP: String = "auto_pickup"
const DEFAULT_AUTO_PICKUP: bool = false

## Stämme im Vorbeigehen aufheben ([method HandLogCommands.auto_command]).
var auto_pickup: bool = DEFAULT_AUTO_PICKUP


## Liest die Einstellungen aus [param path]; fehlt die Datei oder ein Eintrag, gilt der Standard.
## Nur echte Wahrheitswerte zählen (ein beliebiger Text in der Datei ergibt den Standard).
static func load_from(path: String) -> PlaySettings:
	var s: PlaySettings = PlaySettings.new()
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(path) == OK:
		var v: Variant = cfg.get_value(SECTION, KEY_AUTO_PICKUP, DEFAULT_AUTO_PICKUP)
		s.auto_pickup = v if typeof(v) == TYPE_BOOL else DEFAULT_AUTO_PICKUP
	return s


## Schreibt die Einstellungen nach [param path]; andere Abschnitte bleiben.
func save_to(path: String) -> Error:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(path)
	cfg.set_value(SECTION, KEY_AUTO_PICKUP, auto_pickup)
	return cfg.save(path)
