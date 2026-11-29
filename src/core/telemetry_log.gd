class_name TelemetryLog
extends RefCounted
## Lokale Telemetrie als CSV (Plan 4.1/4.4, M2 Schritt 5): Zeitstempel, Käufe, Rate,
## Fortschritt. Die Datei bleibt auf dem Rechner des Spielers (user://telemetry/); es gibt
## keine Netzwerk-Übertragung. Der Spieler kann sie nach einem Playtest verschicken.
##
## Reine Logik plus Datei-Anhängen mit Pfad-Parameter (wie [SaveStore]), keine Nodes und
## keine Uhr: Zeit und Kennzahlen kommen als Parameter herein. Jede Zeile wird sofort
## angehängt, damit bei einem Absturz nichts verloren geht.
##
## Zahlen stehen immer mit Punkt als Dezimaltrenner (unabhängig von der Spielsprache),
## Texte werden nach RFC 4180 maskiert.

## Abstand der regelmäßigen Messzeilen in Sekunden Echtzeit.
const SAMPLE_INTERVAL_S: float = 30.0
## So viele Telemetrie-Dateien bleiben höchstens liegen (älteste werden gelöscht).
const KEEP_FILES: int = 20
const DEFAULT_DIR: String = "user://telemetry"
const FILE_PREFIX: String = "telemetry_"

const HEADER: PackedStringArray = [
	"unix_time",
	"play_time_s",
	"event",
	"detail",
	"amount",
	"capital",
	"felled",
	"progress",
	"trees_per_s",
	"price_per_tree",
	"income_per_s",
	"click_trees",
	"clicks",
	"tier",
	"tool_level",
	"refinement_level",
	"stage",
]

## Ereignis-Namen (Spalte "event").
const EV_START: String = "session_start"
const EV_OFFLINE: String = "offline"
const EV_SAMPLE: String = "sample"
const EV_PURCHASE: String = "purchase"
const EV_INSPECTOR: String = "inspector_bribed"
const EV_RESISTANCE: String = "resistance_paid"
const EV_RESISTANCE_START: String = "resistance_started"
const EV_RESISTANCE_END: String = "resistance_ended"
const EV_FINALE: String = "finale_started"
const EV_SHUTDOWN: String = "finale_shutdown"
const EV_LANDMARK: String = "landmark_reached"
const EV_REPORT: String = "quarterly_report"
const EV_FINISHED: String = "game_finished"
const EV_DEBUG: String = "debug"
const EV_STOP: String = "session_stop"

var path: String = ""
## Geschriebene Zeilen (ohne Kopfzeile).
var rows_written: int = 0
var _sample_acc: float = 0.0


func _init(p_path: String) -> void:
	path = p_path


## Dateiname für eine neue Sitzung (lokale Zeit, sortierbar).
static func file_name_for(datetime: Dictionary) -> String:
	return (
		"%s%04d%02d%02d_%02d%02d%02d.csv"
		% [
			FILE_PREFIX,
			_part(datetime, "year"),
			_part(datetime, "month"),
			_part(datetime, "day"),
			_part(datetime, "hour"),
			_part(datetime, "minute"),
			_part(datetime, "second"),
		]
	)


## Rückt die Mess-Uhr vor. true, wenn eine Messzeile fällig ist (die Uhr beginnt dann neu).
func advance(real_dt: float) -> bool:
	if not (real_dt > 0.0 and is_finite(real_dt)):
		return false
	_sample_acc += real_dt
	if _sample_acc < SAMPLE_INTERVAL_S:
		return false
	_sample_acc = fmod(_sample_acc, SAMPLE_INTERVAL_S)
	return true


## Eine CSV-Zeile aus Ereignis und Kennzahlen der Partie.
static func format_row(
	now_unix: float, session: GameSession, event: String, detail: String, amount: float
) -> String:
	var st: GameState = session.state
	var s: GameSession.Stats = session.stats()
	var tier: int = 0
	for i: int in session.defs.producers.size():
		if st.get_bought(session.defs.producers[i].id) > 0:
			tier = i + 1
	var stage: int = ForestMapping.stage_for(st.felled, session.defs.zoom_thresholds())
	var cells: PackedStringArray = [
		_num(now_unix, 0),
		_num(st.play_time_s, 1),
		escape(event),
		escape(detail),
		_num(amount, 6),
		_num(s.capital, 6),
		_num(s.felled, 3),
		_num(session.eco.progress(st), 12),
		_num(s.trees_per_second, 6),
		_num(s.price_per_tree, 6),
		_num(s.income_per_second, 6),
		_num(s.click_trees, 6),
		str(st.clicks),
		str(tier),
		str(st.tool_level),
		str(st.refinement_level),
		str(stage + 1),
	]
	return ",".join(cells)


## Maskiert einen Text für CSV (Anführungszeichen, wenn Komma, Zeilenumbruch oder ").
static func escape(text: String) -> String:
	if text.contains(",") or text.contains('"') or text.contains("\n") or text.contains("\r"):
		return '"' + text.replace('"', '""') + '"'
	return text


## Hängt eine Zeile an (schreibt beim ersten Mal die Kopfzeile). OK oder der Fehler.
func append(line: String) -> Error:
	var dir: String = path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		var mk: Error = DirAccess.make_dir_recursive_absolute(dir)
		if mk != OK:
			return mk
	var exists: bool = FileAccess.file_exists(path)
	var f: FileAccess = FileAccess.open(path, FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.seek_end()
	if not exists or f.get_length() == 0:
		f.store_line(",".join(HEADER))
	f.store_line(line)
	f.close()
	rows_written += 1
	return OK


## Schreibt ein Ereignis der Partie. OK oder der Fehler.
func log_event(
	now_unix: float, session: GameSession, event: String, detail: String = "", amount: float = 0.0
) -> Error:
	return append(format_row(now_unix, session, event, detail, amount))


## Löscht die ältesten Telemetrie-Dateien in [param dir], bis höchstens [param keep]
## übrig sind. Gibt die Zahl der gelöschten Dateien zurück.
static func prune(dir: String, keep: int) -> int:
	var d: DirAccess = DirAccess.open(dir)
	if d == null:
		return 0
	var files: PackedStringArray = []
	for f: String in d.get_files():
		if f.begins_with(FILE_PREFIX) and f.ends_with(".csv"):
			files.append(f)
	files.sort()
	var removed: int = 0
	while files.size() > maxi(keep, 0):
		if d.remove(files[0]) == OK:
			removed += 1
		files.remove_at(0)
	return removed


static func _part(datetime: Dictionary, key: String) -> int:
	var v: Variant = datetime.get(key, 0)
	return v as int if v is int else 0


static func _num(v: float, decimals: int) -> String:
	if not is_finite(v):
		return "0"
	if decimals <= 0:
		return str(roundi(v)) if absf(v) < 9.0e15 else String.num(v, 0)
	return String.num(v, decimals)
