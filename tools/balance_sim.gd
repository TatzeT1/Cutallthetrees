extends SceneTree
## Balancing-Simulator (Plan 2.3, 4.2 Schritt 5; M5.8 `docs/FORTSCHRITT.md` 12). Headless, fester
## Seed.
##
## Spielt die Profile aus [BalanceProfiles] mit der echten Core-Logik ([BalanceRunner]) durch,
## prüft die Asserts ([BalanceChecks]) und schreibt CSV-Kurven nach build/sim/. Alle
## Ausgabezeilen beginnen mit "SIM". Exit-Code 1, wenn ein Assert verletzt ist; Warnungen
## ("SIM WARN") lassen den Lauf grün.
##
## Aufruf: godot --headless -s res://tools/balance_sim.gd [-- --profile=normal] [--out=PFAD]
##         [--group=a|b|c]  (Teile sim_1..sim_3 von verify.sh; a = normal, nur_charakter,
##                         nur_automatik; b = aktiv, idle, ungeschickt, werkmuffel mit
##                         Seed-Streuung; c = normal als Bezug, normal_ohne_gym,
##                         normal_ohne_boosts. Alle Verhältnis-Checks bleiben erhalten.)
##         [--no-sweep]  (ohne Seed-Streuung, schneller)
##         [--legacy]  (alter Werkspfad F2 statt der Fabrik F3; F3 ist der Standard und geeicht)
##         [--balance=PFAD]  (andere balance.json, z. B. für Parameter-Studien)

const GROUP_A: PackedStringArray = ["normal", "nur_charakter", "nur_automatik"]
## normal läuft hier als Bezugslauf für die Verhältnis-Checks (G5 usw.) mit.
const GROUP_C: PackedStringArray = ["normal", "normal_ohne_gym", "normal_ohne_boosts"]
const GROUP_B: PackedStringArray = ["aktiv", "idle", "ungeschickt", "werkmuffel"]
## Zusätzliche Seeds je Profil (Seed-Streuung: Ereignisse, Besuchszeiten, Zufallskäufe).
const SWEEP_SEEDS: Dictionary[String, Array] = {"aktiv": [2], "ungeschickt": [1, 2]}
const DEFAULT_OUT: String = "res://build/sim"


func _init() -> void:
	var started: int = Time.get_ticks_msec()
	var args: Dictionary[String, String] = _parse_args()
	var out_dir: String = ProjectSettings.globalize_path(args.get("out", DEFAULT_OUT) as String)
	var defs: Defs = Defs.load_file(args.get("balance", Defs.DEFAULT_PATH) as String)
	if not defs.is_valid():
		for e: String in defs.errors:
			print("SIM FAIL balance.json: %s" % e)
		quit(1)
		return
	if args.has("legacy"):
		defs.factory3.active = false
	DirAccess.make_dir_recursive_absolute(out_dir)
	var names: PackedStringArray = BalanceProfiles.NAMES
	var tag: String = ""
	if args.get("group", "") in ["a", "b", "c"]:
		names = {"a": GROUP_A, "b": GROUP_B, "c": GROUP_C}[args["group"]]
		tag = "_" + args["group"]
	if args.has("profile"):
		names = [args["profile"]]
		tag = "_" + args["profile"]
	var c: BalanceChecks = BalanceChecks.new(defs)
	c.f3 = FactoryPricing.f3(defs)
	if tag == "" or tag == "_a":
		c.check_static()
	var results: Dictionary[String, BalanceRunner.Result] = {}
	for name: String in names:
		var t0: int = Time.get_ticks_msec()
		var r: BalanceRunner.Result = (
			BalanceRunner.new(defs, BalanceRunner.make_profile(name)).run()
		)
		results[name] = r
		BalanceOutput.report(defs, r, (Time.get_ticks_msec() - t0) / 1000.0)
		c.check_profile(r)
		BalanceChecksW.check(c, r)
		_write(c, out_dir.path_join("curves_%s.csv" % r.profile), BalanceOutput.curves(r))
	c.check_cross(results)
	if not args.has("no-sweep"):
		for name: String in names:
			for sd: Variant in SWEEP_SEEDS.get(name, []):
				var prof: BalanceRunner.Profile = BalanceRunner.make_profile(name)
				prof.rng_seed = sd as int
				c.check_sweep(BalanceRunner.new(defs, prof).run(), sd as int)
	var list: Array[BalanceRunner.Result] = []
	for r: BalanceRunner.Result in results.values():
		list.append(r)
	_write(c, out_dir.path_join("unlocks%s.csv" % tag), BalanceOutput.unlocks(defs, list))
	_write(c, out_dir.path_join("summary%s.csv" % tag), c.summary)
	print(
		(
			"SIM ERGEBNIS: %d Asserts, %d verletzt, %d Warnungen, Laufzeit %.1f s, CSV in %s"
			% [c.checks, c.fails, c.warns, (Time.get_ticks_msec() - started) / 1000.0, out_dir]
		)
	)
	quit(1 if c.fails > 0 else 0)


func _write(c: BalanceChecks, path: String, lines: PackedStringArray) -> void:
	if not BalanceOutput.write_text(path, lines):
		c.fails += 1


func _parse_args() -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1]
		elif a.begins_with("--"):
			out[a.substr(2)] = ""
	return out
