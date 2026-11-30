extends SceneTree
## Balancing-Simulator (Plan 2.3, 4.2 Schritt 5). Headless, fester Seed.
##
## Spielt die Profile „aktiv“, „idle“ und „ungeschickt“ mit der echten Core-Logik
## ([BalanceRunner]) durch, prüft die Budgets und Pacing-Asserts aus Plan 2.3 und schreibt
## CSV-Kurven nach build/sim/. Alle Ausgabezeilen beginnen mit "SIM". Exit-Code 1, wenn
## ein Assert verletzt ist; Warnungen ("SIM WARN") lassen den Lauf grün.
##
## Aufruf: godot --headless -s res://tools/balance_sim.gd [-- --profile=aktiv] [--out=PFAD]
##         [--no-sweep]  (ohne Seed-Streuung, schneller)
##         [--balance=PFAD]  (andere balance.json, z. B. für Parameter-Studien)
## Die Grenzwerte stehen unten als Konstanten; docs/BALANCING.md erklärt sie.

const PROFILES: PackedStringArray = ["aktiv", "idle", "ungeschickt", "werkmuffel"]
## Für diese Profile ist das 2–10-%-Fenster bei P10 ein Assert, sonst eine Warnung
## (ungeschickt ist ein Robustheitstest, siehe docs/BALANCING.md).
const PROGRESS_WINDOW_PROFILES: PackedStringArray = ["aktiv", "idle"]
## Zusätzliche Seeds je Profil (Seed-Streuung: Ereignisse, Besuchszeiten, Zufallskäufe).
const SWEEP_SEEDS: Dictionary[String, Array] = {
	"aktiv": [1, 2, 3],
	"idle": [1, 2, 3, 4],
	"ungeschickt": [1, 2, 3, 4, 5, 6, 7, 8],
}
## „ungeschickt“ (Zufallskäufe) hat einen langen Schwanz: ein Ausreißer-Seed über 8 h ist eine
## Warnung (M5.7 Teil 2, Handholz; Messung über 30 Seeds im Änderungslog).
const SWEEP_OUTLIERS: Dictionary[String, int] = {"ungeschickt": 1}
const DEFAULT_OUT: String = "res://build/sim"

const MIN: float = 60.0
const HOUR: float = 3600.0
## Plan 2.3: Pacing. Seit M5.6b (Werkzeug-Leiter von ganz unten, Startkapital 0) kommt der
## erste Kauf erst nach dem ersten von Hand gefällten Baum: Er ist das erste Werkzeug-Upgrade
## und muss binnen 3 min fallen (statt „erster Kauf < 30 s, erstes Werkzeug < 60 s“).
const FIRST_PURCHASE_MAX_S: float = 180.0
const FIRST_TOOL_MAX_S: float = 180.0
## M5.6b: Der erste Baum mit dem Zahnstocher dauert 40–90 s, das zweite Werkzeug ist nach
## höchstens 2 von Hand gefällten Bäumen bezahlbar, die Kettensäge kommt nicht vor ~30 % der
## Spielzeit (Mid-Game), aber vor dem Nanobot-Finale.
const FIRST_TREE_MIN_S: float = 40.0
const FIRST_TREE_MAX_S: float = 90.0
const UPGRADE_AFFORDABLE_MAX_TREES: float = 2.0
const CHAINSAW_MIN_SHARE: float = 0.3
const TIER_GAP_MIN_S: float = 10.0 * MIN
const TIER_GAP_MAX_S: float = 20.0 * MIN
const NO_AFFORDABLE_MAX_S: float = 3.0 * MIN
const P10_PROGRESS_MIN: float = 0.02
const P10_PROGRESS_MAX: float = 0.10
const P10_TO_END_MAX_S: float = 10.0 * MIN
## „Wald nicht leer vor P10“ messbar gemacht: Beim Freischalten von P10 muss noch mindestens
## die Hälfte des Waldes stehen (für alle Profile und Seeds, auch „ungeschickt“).
const P10_FOREST_LEFT_MIN: float = 0.5
const ACTIVE_TOTAL_MIN_S: float = 2.0 * HOUR
const ACTIVE_TOTAL_MAX_S: float = 4.0 * HOUR
const SLOW_TOTAL_MIN_S: float = 1.5 * HOUR
## „Nie festhängen“: längste Zeit ohne Kauf vor dem Freischalten von P10.
const STUCK_GAP_MAX_S: float = 60.0 * MIN
## Plan 2.3: Budgets.
const RATE_STEP_MIN: float = 7.0
const RATE_STEP_MAX: float = 8.0
## Einzelne Stufen dürfen vom Mittel abweichen (Richtwert), aber nicht beliebig.
const RATE_STEP_SINGLE_MIN: float = 3.5
const RATE_STEP_SINGLE_MAX: float = 16.0
## M5.6b: Die Phase P1 enthält jetzt den Aufbau aus der Handarbeit (Startkapital 0, Zahnstocher):
## Ihr Mittel liegt niedriger, der Sprung zur Phase P2 darf deshalb größer sein.
const RATE_STEP_FIRST_MAX: float = 25.0
const START_RATE_MIN: float = 0.1
const START_RATE_MAX: float = 0.8
const RATE_AT_P10_MIN: float = 2e7
const RATE_AT_P10_MAX: float = 4e7
const PRICE_STEP_MIN: float = 2.0
const PRICE_STEP_MAX: float = 4.0
const COST_STEP_MIN: float = 20.0
const COST_STEP_MAX: float = 40.0
## Plan 2.3: Einkommen ×20–30 je Stufe (automatisches Einkommen, wie die Baumrate).
const INCOME_STEP_MIN: float = 20.0
const INCOME_STEP_MAX: float = 30.0
## Plan 2.3: Kapital bleibt <= ~1e15, über das ganze Spiel inklusive Nanobot-Finale.
const CAPITAL_MAX: float = 1e15
## Plan 2.4: Wahrzeichen etwa alle 5–8 min (Warnung, siehe _check_landmark_pace).
const LANDMARK_GAP_MIN_S: float = 5.0 * MIN
const LANDMARK_GAP_MAX_S: float = 8.0 * MIN
## Bezugszeit bis P10, falls „aktiv“ nicht im selben Lauf war (--profile=idle).
const LANDMARK_REF_P10_S: float = 2.0 * 3600.0
## M5.5 Teil 3 (Konzept 4): jedes Fahrzeug spätestens so lange nach dem ersten Kauf seines
## Produzenten gekauft (aktiv); Anfahrt zur Front höchstens [constant Fleet.APPROACH_MAX_S].
const VEHICLE_BUY_MAX_S: float = 120.0
## Kompakte Welt (M5.5b Teil 3, Konzept 0d): Die Front bleibt in der Welt sichtbar in Bewegung,
## ohne zu rasen (Weltbäume je Sekunde), der Nachwuchs beginnt früh genug, die Erstrodung endet
## mitten im Spiel (nicht vor P4, nicht nach P7), am Ende ist alles gerodet.
const WORLD_RATE_MAX: float = 400.0
const WORLD_RATE_MIN_AFTER_P3: float = 1.0
## Holzwirtschaft (M5.7 Teil 1, `docs/HOLZWIRTSCHAFT.md` 10.2): Asserts F1–F10.
## F1/F2: Musterwerke (Vollausbau ≥ 150 St/s mit eigener Stromversorgung; Gesamtwerk P9 trägt
## wS = 150 auf allen Stufen). F3/F4: Auslastung der neuesten Stufe zeitgewichtet ab P2.
## F5: Anteil der Werksausgaben. F6: „werkmuffel“ (baut nie) ist nach 40 h nicht fertig, hat
## mindestens P6 und kauft weiter. F7: Preis ohne Werk bei P8. F8: Drosselung höchstens 60 s am
## Stück. F9: Abholservice ≤ 12 min (aktiv, seit Teil 2). F10 (Tick-Teilung, Offline) ist ein
## GUT-Test.
const F1_MIN_CAP: float = 150.0
const F2_WS: float = 150.0
const F3_MIN_U: float = 0.90
const F4_MIN_U: float = 0.70
const F5_MIN_SHARE: float = 0.03
const F5_MAX_SHARE: float = 0.12
const F6_MIN_S: float = 40.0 * HOUR
const F6_MIN_TIER: int = 5
const F6_MAX_GAP_S: float = 8.0 * HOUR
const F7_MAX_SHARE: float = 0.10
const F8_MAX_THROTTLE_S: float = 60.0
## F9 (seit M5.7 Teil 2): Abholservice im Profil „aktiv“ spätestens nach 12 min gekauft.
const F9_MAX_S: float = 12.0 * MIN

## Spalten in [member BalanceRunner.CSV_HEADER].
var _rate_column: int = BalanceRunner.CSV_HEADER.find("trees_per_s")
var _income_column: int = BalanceRunner.CSV_HEADER.find("auto_income_per_s")

var _fails: int = 0
var _warns: int = 0
var _checks: int = 0
## Zeit bis P10 im Profil „aktiv“ dieses Laufs (Bezug für den Wahrzeichen-Takt).
var _active_p10_s: float = -1.0
var _summary: PackedStringArray = ["profile,level,check,value,limit"]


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
	DirAccess.make_dir_recursive_absolute(out_dir)
	var names: PackedStringArray = PROFILES
	if args.has("profile"):
		names = [args["profile"]]
	_check_static(defs)
	_check_world_static(defs)
	_check_factory_static(defs)
	var results: Array[BalanceRunner.Result] = []
	for name: String in names:
		var t0: int = Time.get_ticks_msec()
		var r: BalanceRunner.Result = (
			BalanceRunner.new(defs, BalanceRunner.make_profile(name)).run()
		)
		results.append(r)
		_report(defs, r, (Time.get_ticks_msec() - t0) / 1000.0)
		if name == "werkmuffel":
			_check_werkmuffel(defs, r)
			_write_curves(out_dir, r)
			continue
		_check_common(defs, r)
		_check_factory(r)
		if name == "aktiv":
			_check_active(defs, r)
		else:
			_check_slow(r)
		_write_curves(out_dir, r)
	if not args.has("no-sweep"):
		for name: String in names:
			_sweep(defs, name)
	_write_unlocks(out_dir, defs, results)
	_write_landmarks(out_dir, defs, results)
	_write_text(out_dir.path_join("summary.csv"), _summary)
	print(
		(
			"SIM ERGEBNIS: %d Asserts, %d verletzt, %d Warnungen, Laufzeit %.1f s, CSV in %s"
			% [_checks, _fails, _warns, (Time.get_ticks_msec() - started) / 1000.0, out_dir]
		)
	)
	quit(1 if _fails > 0 else 0)


# --- Prüfungen ----------------------------------------------------------------------------


## Budgets, die direkt aus balance.json folgen (Plan 2.3).
func _check_static(defs: Defs) -> void:
	for i: int in range(1, defs.refinements.size()):
		var ratio: float = (
			defs.refinements[i].price_per_tree / defs.refinements[i - 1].price_per_tree
		)
		_assert(
			"daten",
			(
				"Preis/Baum %s -> %s ×%.2f"
				% [defs.refinements[i - 1].id, defs.refinements[i].id, ratio]
			),
			ratio >= PRICE_STEP_MIN and ratio <= PRICE_STEP_MAX,
			ratio,
			"×%.0f–%.0f" % [PRICE_STEP_MIN, PRICE_STEP_MAX]
		)
	var n: int = defs.producers.size()
	var cost_mean: float = pow(
		defs.producers[n - 1].base_cost / defs.producers[0].base_cost, 1.0 / (n - 1)
	)
	_assert(
		"daten",
		"Stufenkosten im Mittel ×%.1f je Stufe" % cost_mean,
		cost_mean >= COST_STEP_MIN and cost_mean <= COST_STEP_MAX,
		cost_mean,
		"×%.0f–%.0f" % [COST_STEP_MIN, COST_STEP_MAX]
	)
	# Einzelne Stufen: nur Warnung (bewusste Abweichungen stehen im Änderungslog von PLAN.md).
	for i: int in range(1, n):
		var step: float = defs.producers[i].base_cost / defs.producers[i - 1].base_cost
		_warn(
			"daten",
			(
				"Stufenkosten %s -> %s ×%.1f außerhalb ×%.0f–%.0f"
				% [
					defs.producers[i - 1].id,
					defs.producers[i].id,
					step,
					COST_STEP_MIN,
					COST_STEP_MAX
				]
			),
			step >= COST_STEP_MIN and step <= COST_STEP_MAX,
			step
		)


func _check_common(defs: Defs, r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	var last: int = defs.producers.size() - 1
	_assert(
		p,
		"Spielende erreicht (nie festgehangen) nach %s" % _hms(r.total_s),
		r.finished,
		r.total_s,
		"Ende vor %s" % _hms(BalanceRunner.make_profile(p).max_time_s)
	)
	var p10_s: float = r.unlock_s(last)
	_assert(p, "P10 freigeschaltet", p10_s >= 0.0, p10_s, "ja")
	if p10_s < 0.0:
		return
	var at: BalanceRunner.Unlock = r.unlocks[last]
	_assert(
		p,
		"Wald bei P10 noch %.1f %% übrig" % ((1.0 - at.progress) * 100.0),
		1.0 - at.progress >= P10_FOREST_LEFT_MIN,
		1.0 - at.progress,
		">= %.0f %%" % (P10_FOREST_LEFT_MIN * 100.0)
	)
	var in_window: bool = at.progress >= P10_PROGRESS_MIN and at.progress <= P10_PROGRESS_MAX
	if p in PROGRESS_WINDOW_PROFILES:
		_assert(
			p,
			"Fortschritt bei P10: %.2f %%" % (at.progress * 100.0),
			in_window,
			at.progress,
			"2–10 %"
		)
	else:
		_warn(
			p,
			"Fortschritt bei P10 außerhalb 2–10 %%: %.2f %%" % (at.progress * 100.0),
			in_window,
			at.progress
		)
	if r.finished:
		var tail: float = r.total_s - p10_s
		_assert(
			p,
			"P10 bis Ende: %s" % _hms(tail),
			tail <= P10_TO_END_MAX_S,
			tail,
			"<= %s" % _hms(P10_TO_END_MAX_S)
		)
	_assert(
		p,
		"Kapital max %s (vor P10 %s)" % [_sci(r.max_capital), _sci(r.max_capital_before_last)],
		r.max_capital <= CAPITAL_MAX,
		r.max_capital,
		"<= %s" % _sci(CAPITAL_MAX)
	)
	_check_landmark_pace(defs, r, p10_s)


## Plan 2.4: Wahrzeichen etwa alle 5–8 min (Warnung). Das Ziel gilt für das Profil „aktiv“.
## Ausnahmen (Änderungslog M4):
## - Nach dem Freischalten von P10 (Finale, <= 10 min für über 95 % der Fläche) folgen die
##   Wahrzeichen bewusst dicht aufeinander; dort zählt nur die Obergrenze.
## - Langsamere Profile („idle“, „ungeschickt“) brauchen für dieselben Flächen länger. Für sie
##   gilt nur die Obergrenze, gestreckt um ihr Tempo (Zeit bis P10 / Zeit bis P10 bei „aktiv“).
func _check_landmark_pace(defs: Defs, r: BalanceRunner.Result, p10_s: float) -> void:
	var p: String = r.profile
	var tempo: float = 1.0
	if p != "aktiv" and p10_s > 0.0:
		var ref: float = _active_p10_s if _active_p10_s > 0.0 else LANDMARK_REF_P10_S
		tempo = maxf(p10_s / ref, 1.0)
	var hi: float = LANDMARK_GAP_MAX_S * tempo
	var prev: float = 0.0
	var bad: PackedStringArray = []
	for i: int in r.landmark_times.size():
		var t: float = r.landmark_times[i]
		var gap: float = t - prev
		prev = t
		if i == 0:
			continue
		var finale: bool = p10_s >= 0.0 and t > p10_s
		var too_fast: bool = p == "aktiv" and not finale and gap < LANDMARK_GAP_MIN_S
		if too_fast or gap > hi:
			bad.append("%s %.1f min" % [defs.landmarks[i].id, gap / MIN])
	if p == "aktiv":
		_active_p10_s = p10_s
	var window: String = (
		"5–8 min" if p == "aktiv" else "<= %.1f min (Tempo ×%.2f)" % [hi / MIN, tempo]
	)
	_warn(
		p,
		(
			"Wahrzeichen-Takt %s verfehlt bei %d von %d: %s"
			% [window, bad.size(), maxi(r.landmark_times.size() - 1, 0), ", ".join(bad)]
		),
		bad.is_empty(),
		bad.size()
	)


## M5.6b: Spielanfang mit dem Zahnstocher und Mid-Game-Kettensäge (Profil „aktiv“).
func _check_tool_ladder(defs: Defs, r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	_assert(
		p,
		"Erster Baum mit %s nach %.1f s" % [defs.tools[0].id, r.first_tree_s],
		r.first_tree_s >= FIRST_TREE_MIN_S and r.first_tree_s <= FIRST_TREE_MAX_S,
		r.first_tree_s,
		"%.0f–%.0f s" % [FIRST_TREE_MIN_S, FIRST_TREE_MAX_S]
	)
	if defs.tools.size() > 1:
		_assert(
			p,
			(
				"%s bezahlbar nach %.2f von Hand gefällten Bäumen (%.0f s)"
				% [defs.tools[1].id, r.upgrade_affordable_trees, r.upgrade_affordable_s]
			),
			(
				r.upgrade_affordable_trees >= 0.0
				and r.upgrade_affordable_trees <= UPGRADE_AFFORDABLE_MAX_TREES
			),
			r.upgrade_affordable_trees,
			"<= %.0f Bäume" % UPGRADE_AFFORDABLE_MAX_TREES
		)
	var last: Defs.ToolDef = defs.tools[defs.tools.size() - 1]
	var at: float = r.tool_buy_s.get(last.id, -1.0)
	var p10_s: float = r.unlock_s(defs.producers.size() - 1)
	var share: float = at / r.total_s if r.total_s > 0.0 else -1.0
	_assert(
		p,
		"%s gekauft nach %s (%.0f %% der Spielzeit)" % [last.id, _hms(at), share * 100.0],
		at >= 0.0 and share >= CHAINSAW_MIN_SHARE and (p10_s < 0.0 or at <= p10_s),
		share,
		">= %.0f %%, vor P10" % (CHAINSAW_MIN_SHARE * 100.0)
	)
	var line: PackedStringArray = []
	for t: Defs.ToolDef in defs.tools:
		if r.tool_buy_s.has(t.id):
			line.append("%s %s" % [t.id, _hms(r.tool_buy_s[t.id])])
	print("SIM %s: Werkzeuge %s" % [p, ", ".join(line)])


func _check_active(defs: Defs, r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	_check_fleet(defs, r)
	_check_world(defs, r)
	# Plan 2.6: aktives Finale. Das Profil übertaktet gezielt knapp unter der Grenze und
	# überhitzt dabei nie (sonst wäre die Ziel-Wärmelast falsch eingestellt).
	_assert(
		p,
		(
			"Nanobot-Finale aktiv gespielt: %d Klicks zum Übertakten, %d Notabschaltungen"
			% [r.finale_clicks, r.finale_shutdowns]
		),
		r.finale_clicks > 0 and r.finale_shutdowns == 0,
		float(r.finale_clicks),
		"> 0 Klicks, 0 Notabschaltungen"
	)
	_assert(
		p,
		"Erster Kauf nach %.1f s" % r.first_purchase_s,
		r.first_purchase_s >= 0.0 and r.first_purchase_s < FIRST_PURCHASE_MAX_S,
		r.first_purchase_s,
		"< %.0f s" % FIRST_PURCHASE_MAX_S
	)
	_assert(
		p,
		"Erstes Werkzeug-Upgrade nach %.1f s" % r.first_tool_s,
		r.first_tool_s >= 0.0 and r.first_tool_s < FIRST_TOOL_MAX_S,
		r.first_tool_s,
		"< %.0f s" % FIRST_TOOL_MAX_S
	)
	_check_tool_ladder(defs, r)
	for i: int in range(1, defs.producers.size()):
		var a: float = r.unlock_s(i - 1)
		var b: float = r.unlock_s(i)
		var gap: float = b - a if a >= 0.0 and b >= 0.0 else -1.0
		_assert(
			p,
			"Stufe P%d -> P%d nach %.1f min" % [i, i + 1, gap / MIN],
			gap >= TIER_GAP_MIN_S and gap <= TIER_GAP_MAX_S,
			gap,
			"10–20 min"
		)
	_assert(
		p,
		(
			"Längste Zeit ohne bezahlbares Angebot %.0f s (bis %s)"
			% [r.max_no_affordable_s, _hms(r.max_no_affordable_at_s)]
		),
		r.max_no_affordable_s <= NO_AFFORDABLE_MAX_S,
		r.max_no_affordable_s,
		"<= 180 s"
	)
	_assert(
		p,
		"Gesamtzeit %s" % _hms(r.total_s),
		r.finished and r.total_s >= ACTIVE_TOTAL_MIN_S and r.total_s <= ACTIVE_TOTAL_MAX_S,
		r.total_s,
		"2–4 h"
	)
	# Budgets: effektive Baumrate je Stufe (gemessen beim ersten Kauf der Stufe).
	var first: int = 1
	var last: int = defs.producers.size() - 1
	if r.unlock_s(first) < 0.0 or r.unlock_s(last) < 0.0:
		_assert(p, "Raten-Budget messbar", false, 0.0, "P2 und P10 erreicht")
		return
	# Einzelstufen: mittlere automatische Baumrate in der Phase jeder Stufe (vom ersten Kauf
	# von Pk bis zum ersten Kauf von Pk+1). Der Momentwert beim Freischalten schwankt je nach
	# Kaufreihenfolge (ein ×2-Upgrade kurz davor oder danach), das Phasenmittel nicht.
	var phase: PackedFloat64Array = _phase_means(r, last, _rate_column)
	for i: int in range(1, phase.size()):
		var ratio: float = phase[i] / maxf(phase[i - 1], 1e-9)
		var hi: float = RATE_STEP_FIRST_MAX if i == 1 else RATE_STEP_SINGLE_MAX
		_assert(
			p,
			"Baumrate Phase P%d -> P%d ×%.1f" % [i, i + 1, ratio],
			ratio >= RATE_STEP_SINGLE_MIN and ratio <= hi,
			ratio,
			"×%.1f–%.0f (einzeln)" % [RATE_STEP_SINGLE_MIN, hi]
		)
	# Mittel über alle 9 Stufen: von der Startrate (automatische Baumrate nach 60 s,
	# Plan 2.3 „Start ~0,4 Bäume/s“) bis zur Baumrate beim Freischalten von P10.
	_assert(
		p,
		"Startrate 1 min nach dem ersten Produzenten %.2f Bäume/s" % r.start_rate,
		r.start_rate >= START_RATE_MIN and r.start_rate <= START_RATE_MAX,
		r.start_rate,
		"~0,4 (%.1f–%.1f)" % [START_RATE_MIN, START_RATE_MAX]
	)
	var mean: float = pow(r.unlocks[last].trees_per_s / maxf(r.start_rate, 1e-9), 1.0 / last)
	_assert(
		p,
		"Baumrate im Mittel ×%.2f je Stufe (Startrate bis P10)" % mean,
		mean >= RATE_STEP_MIN and mean <= RATE_STEP_MAX,
		mean,
		"×7–8"
	)
	var rate10: float = r.unlocks[last].trees_per_s
	_assert(
		p,
		"Baumrate bei P10 %s/s" % _sci(rate10),
		rate10 >= RATE_AT_P10_MIN and rate10 <= RATE_AT_P10_MAX,
		rate10,
		"2e7–4e7"
	)
	var price_mean: float = pow(
		r.unlocks[last].price_per_tree / r.unlocks[first].price_per_tree, 1.0 / (last - first)
	)
	_assert(
		p,
		"Preis/Baum beim Freischalten im Mittel ×%.2f je Stufe" % price_mean,
		price_mean >= PRICE_STEP_MIN and price_mean <= PRICE_STEP_MAX,
		price_mean,
		"×2–4"
	)
	# Einkommen: automatisches Einkommen (Produzenten, ohne Klicks und Ereignisse), gemessen
	# wie die Baumrate von der ersten Spielminute bis zum Freischalten von P10.
	var income_mean: float = pow(
		r.unlocks[last].income_per_s / maxf(r.start_income, 1e-9), 1.0 / last
	)
	_assert(
		p,
		"Einkommen im Mittel ×%.1f je Stufe (Startminute bis P10)" % income_mean,
		income_mean >= INCOME_STEP_MIN and income_mean <= INCOME_STEP_MAX,
		income_mean,
		"×%.0f–%.0f" % [INCOME_STEP_MIN, INCOME_STEP_MAX]
	)
	# Einzelstufen über das Phasenmittel (wie bei der Baumrate), nur als Warnung.
	var income_phase: PackedFloat64Array = _phase_means(r, last, _income_column)
	var off: PackedStringArray = []
	for i: int in range(1, income_phase.size()):
		var ratio: float = income_phase[i] / maxf(income_phase[i - 1], 1e-9)
		_summary.append('%s,info,"Einkommen Phase P%d -> P%d",%s,""' % [p, i, i + 1, str(ratio)])
		if ratio < INCOME_STEP_MIN or ratio > INCOME_STEP_MAX:
			off.append("P%d->P%d ×%.1f" % [i, i + 1, ratio])
	print("SIM INFO %-11s Einkommen je Phase außerhalb ×20–30: %s" % [p, ", ".join(off)])
	_warn(
		p,
		"Einkommen je Phase außerhalb ×20–30 bei %d von %d Stufen" % [off.size(), last - 1],
		off.is_empty(),
		off.size()
	)


## Kompakte Welt (Konzept 0d.2): Umrechnung Konzernstatistik → Weltbäume aus balance.json.
func _check_world_static(defs: Defs) -> void:
	var k: Concession = Concession.from_defs(defs)
	var end: float = k.world_felled(defs.target_trees)
	_assert(
		"statisch",
		(
			"Welt: am Ziel alle %d Rotationen gerodet (%.0f von %.0f Weltbäumen)"
			% [k.rotations, end, k.total_world()]
		),
		absf(end - k.total_world()) < 1.0,
		end,
		"= Rotationen · Bäume"
	)
	var ok: bool = true
	var prev: float = 0.0
	for e: int in 116:
		var n: float = k.factor(pow(10.0, e * 0.1))
		ok = ok and n >= 1.0 and n >= prev - 1e-9
		prev = n
	_assert(
		"statisch",
		"Konzernstatistik-Faktor steigt monoton von 1 auf %s" % _sci(k.factor(defs.target_trees)),
		ok,
		k.factor(defs.target_trees),
		"monoton, ≥ 1"
	)


## Kompakte Welt im Spielverlauf: Front-Tempo, Nachwuchs, Erstrodung.
func _check_world(defs: Defs, r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	var k: Concession = Concession.from_defs(defs)
	_assert(
		p,
		"Front in der Welt bis P10 höchstens %.0f Weltbäume/s" % r.max_world_rate,
		r.max_world_rate <= WORLD_RATE_MAX,
		r.max_world_rate,
		"<= %.0f" % WORLD_RATE_MAX
	)
	_assert(
		p,
		"Front in der Welt ab P3 mindestens %.2f Weltbäume/s" % r.min_world_rate_after_p3,
		r.min_world_rate_after_p3 >= WORLD_RATE_MIN_AFTER_P3,
		r.min_world_rate_after_p3,
		">= %.0f" % WORLD_RATE_MIN_AFTER_P3
	)
	var p4: float = r.unlock_s(mini(3, defs.producers.size() - 1))
	var p7: float = r.unlock_s(mini(6, defs.producers.size() - 1))
	_assert(
		p,
		"Nachwuchs beginnt nach %s (vor P4 bei %s)" % [_hms(r.regrow_start_s), _hms(p4)],
		r.regrow_start_s >= 0.0 and r.regrow_start_s <= p4,
		r.regrow_start_s,
		"<= P4"
	)
	_assert(
		p,
		"Erstrodung fertig nach %s (zwischen P4 und P7)" % _hms(r.first_rotation_s),
		r.first_rotation_s >= p4 and r.first_rotation_s <= p7,
		r.first_rotation_s,
		"P4–P7"
	)
	_assert(
		p,
		(
			"Am Ende ist die Konzession gerodet (%.0f von %.0f)"
			% [r.world_felled_end, k.total_world()]
		),
		not r.finished or absf(r.world_felled_end - k.total_world()) < 1.0,
		r.world_felled_end,
		"= alle Rotationen"
	)


## Fuhrpark (M5.5 Teil 3, Konzept 4): „Fahrzeug bezahlbar“ und „Anfahrt“.
func _check_fleet(defs: Defs, r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	var late: PackedStringArray = []
	var worst: float = 0.0
	for v: DefsVehicles.VehicleDef in defs.vehicles:
		var unlock: float = r.unlock_s(defs.producer_index(v.req_producer))
		var bought: float = r.vehicle_buy_s.get(v.id, -1.0)
		var wait: float = bought - unlock if unlock >= 0.0 and bought >= 0.0 else INF
		worst = maxf(worst, wait)
		if wait > VEHICLE_BUY_MAX_S:
			late.append("%s %s" % [v.id, "nie" if wait == INF else "%.0f s" % wait])
	_assert(
		p,
		(
			"Fahrzeug bezahlbar: alle %d spätestens %.0f s nach ihrem Produzenten gekauft %s"
			% [defs.vehicles.size(), worst, ", ".join(late)]
		),
		late.is_empty(),
		worst,
		"<= 120 s"
	)
	_assert(
		p,
		(
			"Anfahrt zur Front höchstens %.0f s (bei %s)"
			% [r.max_approach_s, _hms(r.max_approach_at_s)]
		),
		r.max_approach_s <= Fleet.APPROACH_MAX_S,
		r.max_approach_s,
		"<= 180 s"
	)


## Seed-Streuung: dasselbe Profil mit anderen Seeds. Geprüft wird, was für jeden Spieler
## dieses Typs gelten muss (Ende erreicht, bei P10 >= 50 % Wald übrig, Finale <= 10 min,
## Gesamtzeit, Kapital <= 1e15), für aktiv/idle auch das 2–10-%-Fenster.
func _sweep(defs: Defs, name: String) -> void:
	var seeds: Array = SWEEP_SEEDS.get(name, [])
	if seeds.is_empty():
		return
	var last: int = defs.producers.size() - 1
	var ok_end: bool = true
	var ok_finale: bool = true
	var ok_total: bool = true
	var ok_window: bool = true
	var cap_hi: float = 0.0
	var lo: float = INF
	var hi: float = 0.0
	var t_lo: float = INF
	var t_hi: float = 0.0
	var saw_lo: float = INF
	var saw_id: String = defs.tools[defs.tools.size() - 1].id
	var outliers: PackedInt32Array = []
	for sd: Variant in seeds:
		var prof: BalanceRunner.Profile = BalanceRunner.make_profile(name)
		prof.rng_seed = sd as int
		var r: BalanceRunner.Result = BalanceRunner.new(defs, prof).run()
		var at: BalanceRunner.Unlock = r.unlocks[last]
		var end: bool = r.finished and at.t_s >= 0.0 and 1.0 - at.progress >= P10_FOREST_LEFT_MIN
		var fin: bool = r.finished and r.total_s - at.t_s <= P10_TO_END_MAX_S
		if not (end and fin) and outliers.size() < SWEEP_OUTLIERS.get(name, 0):
			outliers.append(sd as int)
		ok_end = ok_end and (end or outliers.has(sd as int))
		ok_finale = ok_finale and (fin or outliers.has(sd as int))
		if name == "aktiv":
			ok_total = (
				ok_total and r.total_s >= ACTIVE_TOTAL_MIN_S and r.total_s <= ACTIVE_TOTAL_MAX_S
			)
		else:
			ok_total = ok_total and r.total_s >= SLOW_TOTAL_MIN_S
		ok_window = (
			ok_window and at.progress >= P10_PROGRESS_MIN and at.progress <= P10_PROGRESS_MAX
		)
		cap_hi = maxf(cap_hi, r.max_capital)
		lo = minf(lo, at.progress)
		hi = maxf(hi, at.progress)
		t_lo = minf(t_lo, r.total_s)
		t_hi = maxf(t_hi, r.total_s)
		var saw_s: float = r.tool_buy_s.get(saw_id, -1.0)
		saw_lo = minf(saw_lo, saw_s / r.total_s if saw_s >= 0.0 and r.total_s > 0.0 else -1.0)
	var tag: String = "%d Seeds" % seeds.size()
	if name == "aktiv":
		_assert(
			name,
			(
				"Streuung (%s): %s frühestens bei %.0f %% der Spielzeit"
				% [tag, saw_id, saw_lo * 100.0]
			),
			saw_lo >= CHAINSAW_MIN_SHARE,
			saw_lo,
			">= %.0f %%" % (CHAINSAW_MIN_SHARE * 100.0)
		)
	_assert(
		name,
		(
			"Streuung (%s): Ende erreicht, bei P10 >= %.0f %% Wald übrig"
			% [tag, P10_FOREST_LEFT_MIN * 100.0]
		),
		ok_end,
		0.0,
		"alle"
	)
	_assert(name, "Streuung (%s): P10 bis Ende <= 10 min" % tag, ok_finale, 0.0, "alle")
	var odd: String = "Streuung (%s): Ausreißer ohne Ende/Finale: Seed %s" % [tag, str(outliers)]
	_warn(name, odd, outliers.is_empty(), outliers.size())
	_assert(
		name,
		"Streuung (%s): Gesamtzeit %s bis %s" % [tag, _hms(t_lo), _hms(t_hi)],
		ok_total,
		t_lo,
		"2–4 h" if name == "aktiv" else ">= 1:30:00"
	)
	_assert(
		name,
		"Streuung (%s): Kapital max %s" % [tag, _sci(cap_hi)],
		cap_hi <= CAPITAL_MAX,
		cap_hi,
		"<= %s" % _sci(CAPITAL_MAX)
	)
	var text: String = (
		"Streuung (%s): Fortschritt bei P10 %.1f–%.1f %%" % [tag, lo * 100.0, hi * 100.0]
	)
	if name in PROGRESS_WINDOW_PROFILES:
		_assert(name, text, ok_window, hi, "2–10 %")
	else:
		_warn(name, text + " (außerhalb 2–10 %)", ok_window, hi)


## Mittelwert der CSV-Spalte [param column] je Stufen-Phase P1..P(last) (ohne das Finale
## nach P10).
func _phase_means(r: BalanceRunner.Result, last: int, column: int) -> PackedFloat64Array:
	var out: PackedFloat64Array = []
	for k: int in last:
		var a: float = r.unlock_s(k)
		var b: float = r.unlock_s(k + 1)
		var total: float = 0.0
		var n: int = 0
		for row: PackedFloat64Array in r.rows:
			if row[0] >= a and row[0] < b:
				total += row[column]
				n += 1
		out.append(total / n if n > 0 else 0.0)
	return out


## F1, F2, F7 aus den Daten ([BalanceFactory]; dieselben Rechnungen prüft test_defs_factory.gd).
func _check_factory_static(defs: Defs) -> void:
	for c: Dictionary in BalanceFactory.static_checks(defs, F1_MIN_CAP, F2_WS, F7_MAX_SHARE):
		var text: String = c["text"]
		var ok: bool = c["ok"]
		var value: float = c["value"]
		var limit: String = c["limit"]
		_assert("daten", text, ok, value, limit)


## F3/F4, F5, F8 für Profile mit Werk.
func _check_factory(r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	var u: float = r.u_top_weighted / r.u_top_time if r.u_top_time > 0.0 else 0.0
	if p == "aktiv":
		_assert(
			p,
			"F3 Auslastung der neuesten Stufe ab P2 %.3f" % u,
			u >= F3_MIN_U,
			u,
			">= %.2f" % F3_MIN_U
		)
		var share: float = (
			r.factory_spend_before_p10 / r.spend_before_p10 if r.spend_before_p10 > 0.0 else 0.0
		)
		_assert(
			p,
			(
				"F5 Werksausgaben %.1f %% aller Ausgaben bis P10 (%s von %s; ganzes Spiel %.1f %%)"
				% [
					share * 100.0,
					_sci(r.factory_spend_before_p10),
					_sci(r.spend_before_p10),
					r.factory_spend / maxf(r.total_spend, 1.0) * 100.0
				]
			),
			share >= F5_MIN_SHARE and share <= F5_MAX_SHARE,
			share,
			"%.0f–%.0f %%" % [F5_MIN_SHARE * 100.0, F5_MAX_SHARE * 100.0]
		)
		_assert(
			p,
			"F8 längste Drosselung am Stück %.0f s" % r.max_throttle_s,
			r.max_throttle_s <= F8_MAX_THROTTLE_S,
			r.max_throttle_s,
			"<= %.0f s" % F8_MAX_THROTTLE_S
		)
		_assert(
			p,
			"F9 Abholservice gekauft nach %s" % _hms(r.log_service_s),
			r.log_service_s >= 0.0 and r.log_service_s <= F9_MAX_S,
			r.log_service_s,
			"<= %.0f min" % (F9_MAX_S / MIN)
		)
		var hauls: PackedStringArray = []
		for id: String in r.haul_buy_s:
			hauls.append("%s %s" % [id, _hms(r.haul_buy_s[id])])
		print(
			(
				"SIM %s: Handholz %s Stämme beim Händler, Erlös %s; %s"
				% [p, _sci(_last(r, "hand_delivered")), _sci(r.hand_earned), ", ".join(hauls)]
			)
		)
	else:
		_warn(
			p,
			"F4 Auslastung der neuesten Stufe ab P2 %.3f unter %.2f" % [u, F4_MIN_U],
			u >= F4_MIN_U,
			u
		)
	var builds: PackedStringArray = []
	for id: String in r.build_s:
		builds.append("%s %s" % [id.trim_prefix(Factory.MODEL_PREFIX), _hms(r.build_s[id])])
	print("SIM %s: Musterwerke %s" % [p, ", ".join(builds)])


## F6: Der „werkmuffel“ baut nie; nach 40 h ist er nicht fertig, hat mindestens P6 und kauft
## weiter (kein Stillstand).
func _check_werkmuffel(defs: Defs, r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	var tier: int = -1
	for i: int in defs.producers.size():
		if r.unlock_s(i) >= 0.0:
			tier = i
	_assert(
		p,
		"F6 kein Spielende vor 40 h (gespielt %s, P%d erreicht)" % [_hms(r.total_s), tier + 1],
		not r.finished and r.total_s >= F6_MIN_S,
		r.total_s,
		"> %s" % _hms(F6_MIN_S)
	)
	_assert(
		p,
		"F6 mindestens P%d freigeschaltet (P%d)" % [F6_MIN_TIER + 1, tier + 1],
		tier >= F6_MIN_TIER,
		float(tier + 1),
		">= P%d" % (F6_MIN_TIER + 1)
	)
	_assert(
		p,
		"F6 kauft weiter: längste Zeit ohne Kauf %s" % _hms(r.max_purchase_gap_s),
		r.max_purchase_gap_s <= F6_MAX_GAP_S,
		r.max_purchase_gap_s,
		"<= %s" % _hms(F6_MAX_GAP_S)
	)
	_assert(p, "F6 baut nie", r.factory_spend == 0.0, r.factory_spend, "0 $")


func _check_slow(r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	_assert(
		p,
		"Nicht schneller als 1,5 h: %s" % _hms(r.total_s),
		r.total_s >= SLOW_TOTAL_MIN_S,
		r.total_s,
		">= 1:30:00"
	)
	_assert(
		p,
		"Längste Zeit ohne Kauf vor P10 %.1f min" % (r.max_purchase_gap_s / MIN),
		r.max_purchase_gap_s <= STUCK_GAP_MAX_S,
		r.max_purchase_gap_s,
		"<= 60 min"
	)


func _assert(profile: String, text: String, ok: bool, value: float, limit: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
	print("SIM %s %-11s %s (Soll %s)" % ["OK  " if ok else "FAIL", profile, text, limit])
	_summary.append(
		'%s,%s,"%s",%s,"%s"' % [profile, "ok" if ok else "fail", text, str(value), limit]
	)


func _warn(profile: String, text: String, ok: bool, value: float) -> void:
	if ok:
		return
	_warns += 1
	print("SIM WARN %-11s %s" % [profile, text])
	_summary.append('%s,warn,"%s",%s,""' % [profile, text, str(value)])


# --- Ausgabe ------------------------------------------------------------------------------


func _report(defs: Defs, r: BalanceRunner.Result, seconds: float) -> void:
	var tiers: PackedStringArray = []
	for u: BalanceRunner.Unlock in r.unlocks:
		tiers.append("%s %s" % [u.producer_id.to_upper(), _hms(u.t_s) if u.t_s >= 0.0 else "-"])
	print(
		(
			"SIM %s: %s nach %s, %d Käufe, %d Klicks, %d Prüfer-Klicks, %d Widerstände bezahlt (%.1f s)"
			% [
				r.profile,
				"Ende" if r.finished else "ABBRUCH",
				_hms(r.total_s),
				r.purchases,
				r.clicks,
				r.inspector_clicks,
				r.resistances_paid,
				seconds,
			]
		)
	)
	print("SIM %s: Stufen %s" % [r.profile, ", ".join(tiers)])
	var p10_s: float = r.unlock_s(defs.producers.size() - 1)
	if p10_s >= 0.0 and r.finished:
		print(
			(
				"SIM %s: Nanobot-Finale %s, %d Klicks zum Übertakten, %d Notabschaltungen"
				% [r.profile, _hms(r.total_s - p10_s), r.finale_clicks, r.finale_shutdowns]
			)
		)
	var chosen: PackedStringArray = []
	for c: Defs.ChoiceDef in defs.choices:
		chosen.append("%s=%s" % [c.id, r.choices.get(c.id, "-")])
	print("SIM %s: Entscheidungen %s" % [r.profile, ", ".join(chosen)])


func _write_curves(out_dir: String, r: BalanceRunner.Result) -> void:
	var lines: PackedStringArray = [",".join(BalanceRunner.CSV_HEADER)]
	for row: PackedFloat64Array in r.rows:
		var cells: PackedStringArray = []
		for v: float in row:
			cells.append(str(v))
		lines.append(",".join(cells))
	_write_text(out_dir.path_join("curves_%s.csv" % r.profile), lines)


func _write_unlocks(out_dir: String, defs: Defs, results: Array[BalanceRunner.Result]) -> void:
	var lines: PackedStringArray = [
		"profile,tier,producer,t_s,trees_per_s,income_per_s,price_per_tree,progress,capital,total_s"
	]
	for r: BalanceRunner.Result in results:
		for u: BalanceRunner.Unlock in r.unlocks:
			(
				lines
				. append(
					(
						"%s,%d,%s,%s,%s,%s,%s,%s,%s,%s"
						% [
							r.profile,
							u.tier + 1,
							defs.producers[u.tier].id,
							str(u.t_s),
							str(u.trees_per_s),
							str(u.income_per_s),
							str(u.price_per_tree),
							str(u.progress),
							str(u.capital),
							str(r.total_s),
						]
					)
				)
			)
	_write_text(out_dir.path_join("unlocks.csv"), lines)


func _write_landmarks(out_dir: String, defs: Defs, results: Array[BalanceRunner.Result]) -> void:
	var lines: PackedStringArray = ["profile,landmark,trees,t_s"]
	for r: BalanceRunner.Result in results:
		for i: int in r.landmark_times.size():
			var lm: Defs.LandmarkDef = defs.landmarks[i]
			var t: String = str(r.landmark_times[i])
			lines.append("%s,%s,%s,%s" % [r.profile, lm.id, str(lm.trees), t])
	_write_text(out_dir.path_join("landmarks.csv"), lines)


func _write_text(path: String, lines: PackedStringArray) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("SIM FAIL konnte %s nicht schreiben" % path)
		_fails += 1
		return
	f.store_string("\n".join(lines) + "\n")
	f.close()


func _hms(seconds: float) -> String:
	if seconds < 0.0:
		return "-"
	var s: int = int(seconds)
	@warning_ignore("integer_division")
	return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]


## Letzter Wert der CSV-Spalte [param column] (Name aus [constant BalanceRunner.CSV_HEADER]).
func _last(r: BalanceRunner.Result, column: String) -> float:
	var c: int = BalanceRunner.CSV_HEADER.find(column)
	return r.rows[r.rows.size() - 1][c] if c >= 0 and not r.rows.is_empty() else 0.0


func _sci(v: float) -> String:
	if not (v > 0.0 and is_finite(v)):
		return str(v)
	var e: int = int(floorf(log(v) / log(10.0) + 1e-9))
	return "%.2fe%d" % [v / pow(10.0, e), e]


func _parse_args() -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--") and a.contains("="):
			var kv: PackedStringArray = a.substr(2).split("=", true, 1)
			out[kv[0]] = kv[1]
		elif a.begins_with("--"):
			out[a.substr(2)] = ""
	return out
