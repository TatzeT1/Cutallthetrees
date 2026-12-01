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
##         [--group=a|b]  (Standardlauf von verify.sh: zwei Prozesse parallel; a = Leitprofil
##                         „normal“ mit Varianten, „nur Charakter“, „nur Automatik“; b = aktiv,
##                         idle, ungeschickt, werkmuffel mit Seed-Streuung)
##         [--no-sweep]  (ohne Seed-Streuung, schneller)
##         [--factory3]  (Fabrik F3 statt des alten Werkspfads, Asserts W1–W4, W9–W11 als Warnung)
##         [--balance=PFAD]  (andere balance.json, z. B. für Parameter-Studien)

const GROUP_A: PackedStringArray = [
	"normal", "normal_ohne_gym", "normal_ohne_boosts", "nur_charakter", "nur_automatik"
]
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
	BalanceRunner.use_factory3 = args.has("factory3")
	DirAccess.make_dir_recursive_absolute(out_dir)
	var names: PackedStringArray = BalanceProfiles.NAMES
	var tag: String = ""
	if args.get("group", "") in ["a", "b"]:
		names = GROUP_A if args["group"] == "a" else GROUP_B
		tag = "_" + args["group"]
	if args.has("profile"):
		names = [args["profile"]]
		tag = "_" + args["profile"]
	var c: BalanceChecks = BalanceChecks.new(defs)
	c.f3_soft = args.has("factory3")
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
