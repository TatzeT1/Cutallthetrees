extends Node
## Autoload „SaveManager“: dünne Hülle um [SaveStore] mit dem festen Pfad
## user://savegame.json und der Systemuhr. Die Logik (atomar, Backup, Version,
## Migration) liegt in src/core/ und ist dort getestet.
##
## Autosave alle 30 s, beim Schließen und das Laden beim Start übernimmt der GameManager
## (src/autoload/game_manager.gd, Autosave-Uhr in [GameSession]); hier gibt es bewusst keine
## Timer und kein automatisches Laden.

const DEFAULT_PATH: String = "user://savegame.json"

var store: SaveStore = SaveStore.new(DEFAULT_PATH)


## Pfad ändern (Tests, Debug-Checkpoints).
func use_path(p_path: String) -> void:
	store = SaveStore.new(p_path)


## Aktuelle Unix-Zeit (einzige Stelle, an der der Spielstand die Uhr liest).
func now_unix() -> float:
	return Time.get_unix_time_from_system()


func has_save() -> bool:
	return store.has_save()


## Speichert atomar mit der aktuellen Zeit. Setzt bei Erfolg
## [member GameState.last_saved_unix].
func save_game(state: GameState) -> Error:
	var now: float = now_unix()
	var err: Error = store.save_state(state, now)
	if err == OK:
		state.last_saved_unix = now
	else:
		push_warning("SaveManager: Speichern fehlgeschlagen (%s)" % error_string(err))
	return err


## Lädt den Spielstand (Hauptdatei, sonst Backup). Probleme landen im Log.
func load_game(defs: Defs) -> SaveStore.LoadResult:
	var r: SaveStore.LoadResult = store.load_state(defs, now_unix())
	if r.error != "":
		push_warning("SaveManager: %s" % r.error)
	return r


func delete_save() -> void:
	store.delete_all()
