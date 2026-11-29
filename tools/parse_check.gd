extends SceneTree
## Lädt alle eigenen .gd- und .tscn-Dateien (ohne addons/), damit Parse-Fehler
## und als Fehler eingestufte GDScript-Warnungen im Log auftauchen.
## Exit-Code 1, wenn eine Ressource nicht geladen werden kann.
## Läuft in [method _initialize] statt in _init: Erst dann sind die Autoloads
## (GameManager, SaveManager) als globale Namen registriert.

const SELF_PATH: String = "res://tools/parse_check.gd"
const SKIP_DIRS: PackedStringArray = ["res://addons", "res://.godot", "res://build", "res://spikes"]


func _initialize() -> void:
	var files: PackedStringArray = []
	_collect("res://", files)
	var failed: int = 0
	for path: String in files:
		if path == SELF_PATH:
			continue
		var res: Resource = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_IGNORE)
		if res == null:
			push_error("PARSE_CHECK: konnte nicht laden: %s" % path)
			failed += 1
		elif res is GDScript and not (res as GDScript).can_instantiate():
			push_error("PARSE_CHECK: Skript nicht instanziierbar: %s" % path)
			failed += 1
	print("PARSE_CHECK: %d Dateien geprüft, %d Fehler" % [files.size(), failed])
	quit(1 if failed > 0 else 0)


func _collect(dir_path: String, out: PackedStringArray) -> void:
	if dir_path.trim_suffix("/") in SKIP_DIRS:
		return
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		if sub.begins_with("."):
			continue
		_collect(dir_path.path_join(sub), out)
	for f: String in dir.get_files():
		if f.ends_with(".gd") or f.ends_with(".tscn"):
			out.append(dir_path.path_join(f))
