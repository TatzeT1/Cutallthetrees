extends SceneTree
## Erzeugt `tools/data/sim_modules.json` aus `balance.json` (M5.9 Teil 1, Paket C): die analytischen
## Zellen je Rezept und die konkrete Sägestraße ([SimModules]); prüft die Sägestraße mit dem
## Planungsrechner (Bretter und Späne je Los). Nicht Teil des Spiels.
##
## Aufruf: godot --headless -s res://tools/make_sim_modules.gd [-- --check]  (--check schreibt
## nicht, sondern vergleicht mit der Datei und beendet mit 1 bei Abweichung).

const OUT: String = "res://tools/data/sim_modules.json"


func _init() -> void:
	var defs: Defs = Defs.load_file()
	if not defs.is_valid() or not defs.factory3.enabled:
		print("MODULES FEHLER: balance.json: ", defs.errors)
		quit(1)
		return
	var bad: PackedStringArray = SimModules.check_saw_street(defs.factory3)
	for b: String in bad:
		print("MODULES FEHLER: ", b)
	if not bad.is_empty():
		quit(1)
		return
	var text: String = SimModules.file_text(defs.factory3)
	if "--check" in OS.get_cmdline_user_args():
		var cur: String = FileAccess.get_file_as_string(OUT)
		var same: bool = cur.replace("\r\n", "\n") == text
		print("MODULES ", "gleich" if same else "ABWEICHEND")
		quit(0 if same else 1)
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tools/data"))
	var f: FileAccess = FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	print("MODULES geschrieben: ", OUT)
	quit(0)
