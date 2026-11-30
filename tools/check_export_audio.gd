extends SceneTree
## Prüft ein exportiertes Spielpaket (ZIP aus `godot --export-pack "Linux" <datei>.zip`) auf die
## Dateien des Motortons (Playtest-Runde 2, Paket A; User: „beim Fahren höre ich nichts“):
## Für jede Datei aus [method AudioCues.engine_paths] müssen die Import-Umleitung
## (`<pfad>.import`) und die importierte Ressource (`.godot/imported/…`) im Paket liegen und die
## Ressource darf nicht leer sein. Aufruf (verify.sh Schritt 6c):
##   godot --headless --audio-driver Dummy -s res://tools/check_export_audio.gd -- <paket.zip>

## Mindestgröße (Bytes) einer importierten Schleife.
const MIN_BYTES: int = 2048


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		_fail("kein Paket angegeben")
		return
	var zip: ZIPReader = ZIPReader.new()
	if zip.open(args[0]) != OK:
		_fail("Paket %s nicht lesbar" % args[0])
		return
	var files: Dictionary[String, bool] = {}
	for f: String in zip.get_files():
		files[f.trim_prefix("res://")] = true
	var bad: int = 0
	for path: String in AudioCues.engine_paths():
		var rel: String = path.trim_prefix("res://")
		var imported: String = _imported_path(path).trim_prefix("res://")
		var ok: bool = files.has(rel + ".import") and imported != "" and files.has(imported)
		var size: int = zip.read_file(imported).size() if ok else 0
		if not ok or size < MIN_BYTES:
			bad += 1
			print("EXPORT_AUDIO FEHLER: %s fehlt im Paket (%s, %d Bytes)" % [rel, imported, size])
		else:
			print("EXPORT_AUDIO: %s ok (%d Bytes)" % [rel, size])
	zip.close()
	if bad > 0:
		_fail("%d Datei(en) des Motortons fehlen" % bad)
		return
	print("EXPORT_AUDIO: alle %d Dateien im Paket" % AudioCues.engine_paths().size())
	quit(0)


## Pfad der importierten Ressource laut `<pfad>.import` (Abschnitt remap, Schlüssel path).
func _imported_path(path: String) -> String:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(path + ".import") != OK:
		return ""
	return str(cfg.get_value("remap", "path", ""))


func _fail(msg: String) -> void:
	print("EXPORT_AUDIO FEHLER: " + msg)
	quit(1)
