class_name SaveStore
extends RefCounted
## Datei-Ebene des Spielstands (Plan 3.3): atomar schreiben, `.bak`-Kopie behalten,
## beim Laden auf das Backup ausweichen. Der Pfad ist ein Parameter (Tests benutzen
## user://test_*), die Zeit ebenfalls. Inhalt erledigt [SaveCodec].
##
## Speichern:
## 1. Neuen Stand nach `<pfad>.tmp` schreiben und zur Kontrolle wieder einlesen.
## 2. Ist der bisherige Stand lesbar, wird er über `<pfad>.bak.tmp` nach `<pfad>.bak`
##    kopiert (ein beschädigter Stand überschreibt nie ein gutes Backup).
##    Stammt der bisherige Stand aus einer neueren Spielversion (FUTURE_VERSION), wird er
##    stattdessen nach `<pfad>.future` kopiert: Wer nach einem Update ein älteres Build
##    startet, verliert den neueren Stand so nicht beim ersten Speichern.
##    Ebenso wird ein zu alter Stand (TOO_OLD, keine Migration mehr) nach `<pfad>.old` kopiert,
##    bevor ein neues Spiel die Hauptdatei ersetzt.
## 3. `<pfad>.tmp` per Umbenennen auf `<pfad>` (ersetzt die alte Datei, auch unter
##    Windows; geprüft in test_example.gd und in der CI auf windows-latest).
##
## Laden: erst `<pfad>`, bei Fehler `<pfad>.bak`. Feinschliff (Hinweis an den Spieler,
## kaputte Datei aufheben) folgt in M6.

## Woher ein geladener Stand stammt.
enum Source { NONE, MAIN, BACKUP }

const TMP_SUFFIX: String = ".tmp"
const BAK_SUFFIX: String = ".bak"
const FUTURE_SUFFIX: String = ".future"
const OLD_SUFFIX: String = ".old"


## Ergebnis von [method load_state].
class LoadResult:
	extends RefCounted
	## Geladener Stand oder null (kein Spielstand oder beide unlesbar).
	var state: GameState = null
	var source: Source = Source.NONE
	## Problem mit der Hauptdatei (NONE, wenn sie fehlt oder lesbar war).
	var main_problem: SaveCodec.Problem = SaveCodec.Problem.NONE
	## Problem mit dem Backup (nur gesetzt, wenn es gebraucht wurde).
	var backup_problem: SaveCodec.Problem = SaveCodec.Problem.NONE
	## Klartext für das Log (kein UI-Text).
	var error: String = ""
	var from_version: int = -1

	## true, wenn ein Stand geladen wurde.
	func ok() -> bool:
		return state != null

	## true, wenn eine Datei existierte, aber nichts davon lesbar war.
	func corrupt() -> bool:
		return state == null and main_problem != SaveCodec.Problem.NONE


var path: String


func _init(p_path: String) -> void:
	path = p_path


func tmp_path() -> String:
	return path + TMP_SUFFIX


func backup_path() -> String:
	return path + BAK_SUFFIX


## Ablage für einen zu alten Stand (siehe Klassenbeschreibung).
func old_path() -> String:
	return path + OLD_SUFFIX


## true, wenn die Hauptdatei existiert, aber aus einer älteren Version stammt (TOO_OLD).
func main_too_old() -> bool:
	if not FileAccess.file_exists(path):
		return false
	return _decode_file(path, null, -1.0).problem == SaveCodec.Problem.TOO_OLD


## Ablage für einen Stand aus einer neueren Spielversion (siehe Klassenbeschreibung).
func future_path() -> String:
	return path + FUTURE_SUFFIX


## true, wenn Haupt- oder Backup-Datei existiert.
func has_save() -> bool:
	return FileAccess.file_exists(path) or FileAccess.file_exists(backup_path())


## Speichert atomar. Liefert OK oder den ersten Fehler; bei Fehlern bleibt die
## bisherige Hauptdatei unverändert.
func save_state(state: GameState, now_unix: float) -> Error:
	var text: String = SaveCodec.serialize(state, now_unix)
	var err: Error = _write_verified(tmp_path(), text)
	if err != OK:
		_remove(tmp_path())
		return err
	if FileAccess.file_exists(path):
		var problem: SaveCodec.Problem = _decode_file(path, null, -1.0).problem
		if problem == SaveCodec.Problem.NONE:
			err = _copy_atomic(path, backup_path())
		elif problem == SaveCodec.Problem.FUTURE_VERSION:
			err = _copy_atomic(path, future_path())
		elif problem == SaveCodec.Problem.TOO_OLD:
			err = _copy_atomic(path, old_path())
		if err != OK:
			_remove(tmp_path())
			return err
	err = DirAccess.rename_absolute(tmp_path(), path)
	if err != OK:
		_remove(tmp_path())
	return err


## Lädt den Stand: Hauptdatei, sonst Backup. Fehlen beide, ist [member LoadResult.state]
## null und [member LoadResult.source] NONE (neues Spiel).
func load_state(defs: Defs = null, now_unix: float = -1.0) -> LoadResult:
	var r: LoadResult = LoadResult.new()
	var errors: PackedStringArray = []
	if FileAccess.file_exists(path):
		var main: SaveCodec.DecodeResult = _decode_file(path, defs, now_unix)
		if main.ok:
			_fill(r, main, Source.MAIN)
			return r
		r.main_problem = main.problem
		errors.append("%s: %s" % [path, main.error])
	if FileAccess.file_exists(backup_path()):
		var bak: SaveCodec.DecodeResult = _decode_file(backup_path(), defs, now_unix)
		if bak.ok:
			_fill(r, bak, Source.BACKUP)
			r.error = "; ".join(errors)
			return r
		r.backup_problem = bak.problem
		errors.append("%s: %s" % [backup_path(), bak.error])
		if r.main_problem == SaveCodec.Problem.NONE:
			# Hauptdatei fehlt, Backup kaputt: zählt als beschädigter Stand.
			r.main_problem = SaveCodec.Problem.IO
	r.error = "; ".join(errors)
	return r


## Löscht Haupt-, Backup-, Future-, Old- und Temp-Dateien.
func delete_all() -> void:
	for p: String in [
		path,
		backup_path(),
		tmp_path(),
		backup_path() + TMP_SUFFIX,
		future_path(),
		future_path() + TMP_SUFFIX,
		old_path(),
		old_path() + TMP_SUFFIX,
	]:
		_remove(p)


func _fill(r: LoadResult, d: SaveCodec.DecodeResult, source: Source) -> void:
	r.state = d.state
	r.source = source
	r.from_version = d.from_version


func _decode_file(file_path: String, defs: Defs, now_unix: float) -> SaveCodec.DecodeResult:
	var f: FileAccess = FileAccess.open(file_path, FileAccess.READ)
	if f == null:
		return SaveCodec.DecodeResult.fail(
			SaveCodec.Problem.IO, "nicht lesbar (%s)" % error_string(FileAccess.get_open_error())
		)
	if f.get_length() > SaveCodec.MAX_TEXT_BYTES:
		f.close()
		return SaveCodec.DecodeResult.fail(SaveCodec.Problem.TOO_LARGE, "Spielstand ist zu groß")
	var text: String = f.get_as_text()
	f.close()
	return SaveCodec.deserialize(text, defs, now_unix)


## Schreibt [param text] und liest zur Kontrolle zurück (volle Platte, defekte Medien).
func _write_verified(file_path: String, text: String) -> Error:
	var f: FileAccess = FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(text)
	f.flush()
	var err: Error = f.get_error()
	f.close()
	if err != OK:
		return err
	if FileAccess.get_file_as_string(file_path) != text:
		return ERR_FILE_CORRUPT
	return OK


func _copy_atomic(from_path: String, to_path: String) -> Error:
	var tmp: String = to_path + TMP_SUFFIX
	var err: Error = DirAccess.copy_absolute(from_path, tmp)
	if err != OK:
		_remove(tmp)
		return err
	err = DirAccess.rename_absolute(tmp, to_path)
	if err != OK:
		_remove(tmp)
	return err


func _remove(file_path: String) -> void:
	if FileAccess.file_exists(file_path):
		DirAccess.remove_absolute(file_path)
