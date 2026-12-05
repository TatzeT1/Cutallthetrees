class_name SaveSlots
extends RefCounted
## Spielstand-Plätze (Konzept Freie Welt 0c.6, M5.5 Fix-Runde). Reine Logik ohne Nodes.
##
## - [constant SLOT_COUNT] Plätze, je eine eigene Datei `savegame_slot<n>.json` (Nummer ab 1)
##   mit Backup usw. wie bisher ([SaveStore], JSON, [SaveCodec]).
## - Migration: der alte Einzelspielstand `savegame.json` (samt `.bak`) wird beim ersten Start
##   nach Platz 1 umbenannt, sofern Platz 1 noch leer ist ([method migrate_legacy]).
## - [method info] liefert Zeit und Fortschritt eines Platzes für das Menü (Name = Platznummer,
##   der Text kommt aus der UI über einen Übersetzungs-Key).

const SLOT_COUNT: int = 3
const LEGACY_FILE: String = "savegame.json"
const SLOT_PATTERN: String = "savegame_slot%d.json"


## Kurzinfo eines Platzes.
class SlotInfo:
	extends RefCounted
	var slot: int = 0
	## Platz enthält einen lesbaren Stand.
	var used: bool = false
	## Datei vorhanden, aber nicht lesbar.
	var corrupt: bool = false
	## Datei stammt aus einer älteren Spielversion (keine Migration, [constant
	## SaveCodec.Problem.TOO_OLD]). Zählt zugleich als [member corrupt] (nicht ladbar, ersetzbar,
	## löschbar); die Datei selbst bleibt unangetastet.
	var too_old: bool = false
	var saved_unix: float = 0.0
	var play_time_s: float = 0.0
	var felled: float = 0.0
	## Anteil 0..1 am Ziel (390 Mrd.).
	var progress: float = 0.0
	## Logarithmischer Fortschritt 0..1 ([method WorldMood.progress_of]) für die Leiste im
	## Hauptmenü (der lineare Anteil bliebe bis spät im Spiel bei 0 %).
	var progress_log: float = 0.0
	## Höchste gekaufte Produzentenstufe 0..10 ([method Reporting.tier]).
	var tier: int = 0
	## Stufe der Werkzeug-Leiter (Index in balance.json `tools`).
	var tool_level: int = 0
	var finished: bool = false


## Ordner der Dateien (Tests: eigener Ordner unter user://).
var dir: String


func _init(p_dir: String = "user://") -> void:
	dir = p_dir


static func is_valid(slot: int) -> bool:
	return slot >= 1 and slot <= SLOT_COUNT


func slot_path(slot: int) -> String:
	return dir.path_join(SLOT_PATTERN % clampi(slot, 1, SLOT_COUNT))


func legacy_path() -> String:
	return dir.path_join(LEGACY_FILE)


func store(slot: int) -> SaveStore:
	return SaveStore.new(slot_path(slot))


## Verschiebt den alten Einzelspielstand nach Platz 1 (Haupt- und Backup-Datei). true, wenn
## etwas verschoben wurde. Ist Platz 1 schon belegt, bleibt die alte Datei unangetastet.
func migrate_legacy() -> bool:
	var legacy: SaveStore = SaveStore.new(legacy_path())
	if not legacy.has_save() or store(1).has_save():
		return false
	var target: SaveStore = store(1)
	var moved: bool = false
	for pair: Array in [[legacy.path, target.path], [legacy.backup_path(), target.backup_path()]]:
		if FileAccess.file_exists(pair[0] as String):
			if DirAccess.rename_absolute(pair[0] as String, pair[1] as String) == OK:
				moved = true
	return moved


## Info zu Platz [param slot]. Liest den Stand (ohne Offline-Rechnung).
func info(slot: int, defs: Defs) -> SlotInfo:
	var out: SlotInfo = SlotInfo.new()
	out.slot = slot
	if not is_valid(slot):
		return out
	var st: SaveStore = store(slot)
	if not st.has_save():
		return out
	var r: SaveStore.LoadResult = st.load_state(defs, -1.0)
	if not r.ok():
		out.corrupt = true
		out.too_old = r.main_problem == SaveCodec.Problem.TOO_OLD
		return out
	out.used = true
	out.saved_unix = r.state.last_saved_unix
	out.play_time_s = r.state.play_time_s
	out.felled = r.state.felled
	out.tool_level = r.state.tool_level
	if defs != null:
		out.tier = Reporting.tier(defs, r.state)
	if defs != null and defs.target_trees > 0.0:
		out.progress = clampf(r.state.felled / defs.target_trees, 0.0, 1.0)
		out.progress_log = WorldMood.progress_of(r.state.felled, defs.target_trees)
		out.finished = r.state.felled >= defs.target_trees
	return out


func infos(defs: Defs) -> Array[SlotInfo]:
	var out: Array[SlotInfo] = []
	for i: int in range(1, SLOT_COUNT + 1):
		out.append(info(i, defs))
	return out


## Löscht Platz [param slot] (alle zugehörigen Dateien).
func delete(slot: int) -> void:
	if is_valid(slot):
		store(slot).delete_all()


## true, wenn mindestens ein Platz aus einer älteren Version stammt (Hinweis im Hauptmenü).
static func any_too_old(list: Array[SlotInfo]) -> bool:
	for i: SlotInfo in list:
		if i != null and i.too_old:
			return true
	return false


## true, wenn mindestens ein Platz einen lesbaren Stand enthält (Hauptmenü: „Spiel laden“).
static func any_used(list: Array[SlotInfo]) -> bool:
	for i: SlotInfo in list:
		if i != null and i.used:
			return true
	return false
