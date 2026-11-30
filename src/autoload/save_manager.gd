extends Node
## Autoload „SaveManager“: dünne Hülle um [SaveStore] mit dem Pfad des aktiven Spielstand-
## Platzes ([SaveSlots], seit der M5.5-Fix-Runde drei Plätze user://savegame_slot<n>.json; der
## alte Einzelstand user://savegame.json wandert beim ersten Start nach Platz 1) und der
## Systemuhr. Die Logik (atomar, Backup, Version,
## Migration) liegt in src/core/ und ist dort getestet.
##
## Autosave alle 30 s, beim Schließen und das Laden beim Start übernimmt der GameManager
## (src/autoload/game_manager.gd, Autosave-Uhr in [GameSession]); hier gibt es bewusst keine
## Timer und kein automatisches Laden.

const DEFAULT_PATH: String = "user://savegame_slot1.json"
## Abschnitt/Schlüssel des aktiven Platzes in user://settings.cfg.
const CFG_SECTION: String = "save"
const CFG_SLOT: String = "slot"

var store: SaveStore = SaveStore.new(DEFAULT_PATH)
var slots: SaveSlots = SaveSlots.new("user://")
## Aktiver Platz (1..SaveSlots.SLOT_COUNT).
var active_slot: int = 1
var _custom_path: bool = false


## Spielstand-Platz [param slot] aktivieren (Pfad wechselt, nichts wird geladen).
func use_slot(slot: int) -> void:
	active_slot = clampi(slot, 1, SaveSlots.SLOT_COUNT)
	store = slots.store(active_slot)
	_custom_path = false


## Alten Einzelstand nach Platz 1 übernehmen (nicht bei eigenem Pfad). Das Hauptmenü ruft das
## vor dem Lesen der Platz-Infos auf, damit ein alter Stand dort als belegter Platz 1 erscheint
## (Überschreiben-Warnung, Laden) statt beim Neustart ohne Rückfrage gelöscht zu werden.
func migrate_legacy_slot() -> void:
	if _custom_path:
		return
	if slots.migrate_legacy():
		print("SaveManager: alter Spielstand nach Platz 1 übernommen")


## Start der Partie des Spielers: alten Einzelstand migrieren, zuletzt aktiven Platz wählen.
func prepare_player_slots(settings_path: String) -> void:
	if _custom_path:
		return
	migrate_legacy_slot()
	var cfg: ConfigFile = ConfigFile.new()
	var slot: int = 1
	if cfg.load(settings_path) == OK:
		var v: Variant = cfg.get_value(CFG_SECTION, CFG_SLOT, 1)
		if typeof(v) == TYPE_INT:
			slot = v
	use_slot(slot)


## Merkt den aktiven Platz in der Einstellungsdatei (andere Abschnitte bleiben).
func remember_slot(settings_path: String) -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.load(settings_path)
	cfg.set_value(CFG_SECTION, CFG_SLOT, active_slot)
	cfg.save(settings_path)


## Pfad ändern (Tests, Debug-Checkpoints). Ein eigener Pfad schaltet die Platz-Logik ab
## ([method prepare_player_slots] lässt ihn dann stehen), damit Tests und Werkzeuge nie den
## Spielstand des Spielers berühren.
func use_path(p_path: String) -> void:
	store = SaveStore.new(p_path)
	_custom_path = p_path != DEFAULT_PATH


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
