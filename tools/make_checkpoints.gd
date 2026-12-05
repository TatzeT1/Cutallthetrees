extends SceneTree
## Erzeugt die Checkpoint-Spielstände für das Debug-Menü (Plan 4.4, M2 Schritt 5) aus dem
## Balancing-Simulator: Profil „aktiv“ ([BalanceRunner]) bis direkt nach dem ersten Kauf
## der Stufe P3, P5 bzw. P10 (Beginn des Kettenzug-Finales). Ergebnis:
## data/checkpoints/<id>.json (normale Spielstände plus Feld "checkpoint" mit der Herkunft).
##
## Aufruf: godot --headless -s res://tools/make_checkpoints.gd [-- --check]
##   --check: nichts schreiben, nur prüfen, ob die eingecheckten Dateien zum aktuellen
##            balance.json passen (Exit-Code 1, wenn nicht).
## Nach jeder Änderung an data/balance.json neu erzeugen (ein GUT-Test prüft das).
## Die Checkpoints entstehen ohne Werk (der Bot der Fabrik F3 ist noch nicht geeicht, `docs/PLAN.md`
## M5.9; der alte Werkspfad F2 ist seit Paket B1 entfernt); mit `-- --f3` läuft der Simulator mit
## der Fabrik F3. Die Knoten des Pfads „Fabrik“, die die Veredelungsstufe nach der alten Tabelle
## freigab, sind gesetzt ([method FactoryUnlocks.grant_legacy]), damit der Stand in der Partie F3
## bauen kann.

const PROFILE: String = "aktiv"
## Checkpoint-ID -> Produzentenstufe (0-basiert).
const TIERS: Dictionary[String, int] = {"p3": 2, "p5": 4, "p10": 9}
## Feste Speicherzeit, damit die Dateien reproduzierbar sind.
const SAVED_UNIX: float = 0.0


func _initialize() -> void:
	var check_only: bool = OS.get_cmdline_user_args().has("--check")
	var defs: Defs = Defs.load_file()
	if not defs.is_valid():
		print("CHECKPOINT FEHLER balance.json: %s" % "; ".join(defs.errors))
		quit(1)
		return
	defs.factory3.active = OS.get_cmdline_user_args().has("--f3")
	var fails: int = 0
	for id: String in TIERS:
		var text: String = build_text(defs, id)
		var path: String = DebugTools.BUILTIN[id]
		if check_only:
			var current: String = (
				FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
			)
			if current.strip_edges() != text.strip_edges():
				print("CHECKPOINT FEHLER %s veraltet: tools/make_checkpoints.gd ausführen" % path)
				fails += 1
			else:
				print("CHECKPOINT %s aktuell" % path)
			continue
		var abs_path: String = ProjectSettings.globalize_path(path)
		DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
		var f: FileAccess = FileAccess.open(abs_path, FileAccess.WRITE)
		if f == null:
			print("CHECKPOINT FEHLER %s nicht schreibbar" % path)
			fails += 1
			continue
		f.store_string(text + "\n")
		f.close()
		print("CHECKPOINT %s geschrieben" % path)
	quit(1 if fails > 0 else 0)


## Spielstand des Profils direkt nach dem Freischalten von [param id] (z. B. "p3").
static func build_state(defs: Defs, id: String) -> GameState:
	var p: BalanceRunner.Profile = BalanceRunner.make_profile(PROFILE)
	p.stop_after_tier = TIERS[id]
	var runner: BalanceRunner = BalanceRunner.new(defs, p)
	runner.run()
	FactoryUnlocks.grant_legacy(defs, runner.state)
	return runner.state


## JSON-Text des Checkpoints [param id] (Spielstand plus Herkunft).
static func build_text(defs: Defs, id: String) -> String:
	var st: GameState = build_state(defs, id)
	var meta: Dictionary = {
		"source": "tools/make_checkpoints.gd",
		"profile": PROFILE,
		"tier": id,
		"play_time_s": snappedf(st.play_time_s, 0.1),
	}
	return DebugTools.checkpoint_text(st, SAVED_UNIX, meta)
