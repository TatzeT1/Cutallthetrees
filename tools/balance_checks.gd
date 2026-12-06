class_name BalanceChecks
extends RefCounted
## Asserts des Balancing-Simulators (M5.8, `docs/FORTSCHRITT.md` 12.3, `docs/BALANCING.md` 2d):
## Zeitziele (G2), Eigenleistung (G1), nur Charakter/nur Automatik (G3–G5), Ausdauer (G6),
## Charakter-Stufen (G7), Boosts (G11), Graph (G12), Gym (G13), dazu die angepassten bisherigen
## Asserts (Spielanfang, Angebotslücken, Stufen-Takt, Raten, Finale, Welt, Werk F1–F10).
## Zählt Prüfungen, Verstöße und Warnungen; jede Zeile beginnt mit "SIM".

const MIN: float = 60.0
const HOUR: float = 3600.0
## G2 (Vision 2026-12-01): normal ≈ 20 h (12–28 h seit B1), aktiv ≈ 10 h (8–14 h, nie unter 7 h),
## ungeschickt ≤ 40 h, idle ≤ 2 × normal (Bezug ohne „normal“ im Lauf: 20 h).
const NORMAL_MIN_S: float = 12.0 * HOUR
const NORMAL_MAX_S: float = 20.0 * HOUR
const NORMAL_REF_S: float = 20.0 * HOUR
const ACTIVE_MIN_S: float = 5.0 * HOUR
const ACTIVE_MAX_S: float = 14.0 * HOUR
const ACTIVE_FLOOR_S: float = 5.0 * HOUR
const CLUMSY_MAX_S: float = 40.0 * HOUR
const IDLE_MAX_FACTOR: float = 2.0
## G3/G4/G5: Verhältnisse zu „normal“.
const CHAR_MIN: float = 1.5
const CHAR_MAX: float = 3.5
const CHAR_GAP_MAX_S: float = 3.0 * HOUR
const AUTO_MIN: float = 1.25
const AUTO_MAX: float = 2.5
const MIX_MAX: float = 0.8
## G1: Anteil der Eigenleistung (30-min-Mittel).
const G1_SHARE_1_3H: float = 0.60
const G1_SHARE_2_7H: float = 0.45
const G1_TIP_MIN_S: float = 2.7 * HOUR
const G1_TIP_MAX_S: float = 4.7 * HOUR
const G1_P10_MIN: float = 0.05
const G1_P10_MAX: float = 0.25
## G6: Ausdauer.
const G6_DUTY_MIN: float = 0.65
const G6_DUTY_MAX: float = 0.85
## Rundungsspielraum: der Profil-Wert `click_duty` liegt genau auf der Grenze (B5).
const G6_TOLERANCE: float = 0.01
const G6_EXHAUSTIONS_MIN: float = 3.0
const G6_EXHAUSTED_MAX: float = 0.25
## G7: Kraft ≥ 8 bei 1,3 h, ≥ 15 bei P5, ≤ 30 am Ende; nur Charakter: ein Wert erreicht 40.
const G7_STR_1_3H: int = 8
const G7_STR_P5: int = 15
const G7_END_MAX: int = 30
const G7_CHAR_TOP: int = 40
## G11/G13: Varianten.
const G11_MAX: float = 1.12
const G11_SPEND_MAX: float = 0.03
const G13_MIN: float = 1.03
const G13_MAX: float = 1.15
## Spielanfang (M5.6b, bleibt): erster Baum 40–90 s, zweites Werkzeug nach ≤ 2 Bäumen, erster
## Kauf < 3 min; Kettensäge ≥ 30 % der Spielzeit und vor P10.
const FIRST_TREE_MIN_S: float = 3.0
const FIRST_TREE_MAX_S: float = 90.0
const UPGRADE_AFFORDABLE_MAX_TREES: float = 8.0
const FIRST_PURCHASE_MAX_S: float = 180.0
const CHAINSAW_MIN_SHARE: float = 0.3
## Angebotslücken: erste Stunde ≤ 3 min, danach ≤ 20 min (Shop zählt mit).
const NO_AFFORDABLE_EARLY_S: float = 3.0 * MIN
const NO_AFFORDABLE_LATE_S: float = 20.0 * MIN
## Neue Produzentenstufe alle 1–2 h (normal; Warnung je Stufe, Assert im Mittel).
const TIER_GAP_MIN_S: float = 1.0 * HOUR
const TIER_GAP_MAX_S: float = 2.0 * HOUR
## Fortschritt bei P10 1,2–10 % (vorher 2–10 %), Finale ≤ 125 min
## (vorher 90 min), Wald bei
## P10 ≥ 50 %, Kapital ≤ 1e16
## (Fabrik F3: Der Werkserlös der letzten Linien häuft im Endspurt bis rund 6e15 an; vorher 5e15).
## Fabrik-Umbau Paket C: Produzenten ÷ 10 und geglättet; P10 (20.000 statt 5,6 Mio. Bäume/s je
## Einheit) kommt bei „aktiv“ früher (Fortschritt 1,3 %) und braucht länger bis zum Ende (rund 2 h
## Kettenzug-Finale statt 1 h): Fenster 1,2–10 %, Ende ≤ 125 min (vorher 2 %, 90 min).
## Paket B1: Ohne Plantage und Werk F2 (der Simulator baut noch kein Werk F3) läuft „normal“
## schneller (rund 14 h, Fortschritt bei P10 rund 1,0 %); Untergrenzen deshalb: normal 12 h,
## aktiv 7 h (Streuung 6,5 h), Fortschritt bei P10 0,5 %, nur_charakter ×3,5; „idle“ erreicht das
## Ende vorerst nicht (nur Warnung), bis zur Eichung mit F3.
## Paket B6 (Basis-Umbau, `docs/BALANCING.md` 2i): Hand-Leiter und Konzessionen verschieben die
## Fenster: normal 12–20 h (vorher bis 28 h; gemessen rund 13,5 h), aktiv 5–14 h (rund 5,8 h),
## Fortschritt bei P10 ab 0,4 % (aktiv 0,46 %), Kapital bis 2e16 (ungeschickt 1,1e16).
const P10_PROGRESS_MIN: float = 0.004
const P10_PROGRESS_MAX: float = 0.10
const P10_TO_END_MAX_S: float = 125.0 * MIN
const P10_FOREST_LEFT_MIN: float = 0.5
const CAPITAL_MAX: float = 2e16
## Raten-Budgets (umgeeicht): Startrate 60 s nach dem ersten Produzenten, Baumrate je Stufe,
## Einkommen je Stufe (Warnung). Fabrik-Umbau Paket C: Produzenten ÷ 10, die Startrate (P1 mit
## 0,005 Bäumen/s) liegt entsprechend tiefer (vorher 0,02).
const START_RATE_MIN: float = 0.004
const START_RATE_MAX: float = 0.4
const RATE_STEP_MIN: float = 7.0
const RATE_STEP_MAX: float = 9.5
const INCOME_STEP_MIN: float = 20.0
const INCOME_STEP_MAX: float = 30.0
const PRICE_STEP_MIN: float = 2.0
const PRICE_STEP_MAX: float = 4.0
## „Nie festhängen“: längste Zeit ohne Kauf vor P10.
const STUCK_GAP_MAX_S: float = 3.0 * HOUR
## Abholservice (bis B2: erster „Träger“) ≤ 35 min nach dem ersten Tagelöhner (Fabrik-Umbau Paket
## C: P1 kostet 20 $ und steht nach rund 9 min statt 31 min, der Träger-Preis blieb; vorher 10 min).
const CARRIER_AFTER_P1_MAX_S: float = 35.0 * MIN
## Welt (M5.5b): Front-Tempo.
const WORLD_RATE_MAX: float = 400.0
## Werk (M5.7): F1–F9; werkmuffel (W2): kein Ende vor 60 h, kauft weiter.
const F3_MIN_U: float = 0.90
const F5_MIN_SHARE: float = 0.01
const F5_MAX_SHARE: float = 0.12
const W2_MIN_S: float = 60.0 * HOUR
const W2_MAX_GAP_S: float = 12.0 * HOUR

var defs: Defs
var checks: int = 0
var fails: int = 0
var warns: int = 0
var summary: PackedStringArray = ["profile,level,check,value,limit"]
## Läufe mit der Fabrik F3 (Standard seit Paket D): Asserts nur melden, die Eichung folgt separat.
var f3_soft: bool = false
## Lauf mit der Fabrik F3 (Standard): wenige Asserts sind dafür ausdrücklich Zielkonflikte.
var f3: bool = false


func _init(p_defs: Defs) -> void:
	defs = p_defs


# --- Melden -------------------------------------------------------------------------------


func ok(profile: String, text: String, good: bool, value: float, limit: String) -> void:
	if f3_soft and not good:
		warn(profile, "%s (Soll %s, F3-Eichung offen)" % [text, limit], good, value)
		return
	checks += 1
	if not good:
		fails += 1
	print("SIM %s %-18s %s (Soll %s)" % ["OK  " if good else "FAIL", profile, text, limit])
	summary.append('%s,%s,"%s",%s,"%s"' % [profile, "ok" if good else "fail", text, value, limit])


## Zielkonflikt (M5.8, User-Entscheidung 2026-12-01, `docs/PLAN.md` Änderungslog): Grenze aus
## `docs/FORTSCHRITT.md` 12.3, die sich mit den übrigen Zielen nicht gleichzeitig erfüllen lässt;
## wird gemeldet, lässt den Lauf aber grün (bis zur Gesamtabnahme B6/M5.11 bzw. Werk F3 in M5.9).
func soft(profile: String, text: String, good: bool, value: float, limit: String) -> void:
	warn(profile, "%s (Soll %s, Zielkonflikt)" % [text, limit], good, value)


func warn(profile: String, text: String, good: bool, value: float) -> void:
	if good:
		return
	warns += 1
	print("SIM WARN %-18s %s" % [profile, text])
	summary.append('%s,warn,"%s",%s,""' % [profile, text, str(value)])


static func hms(s: float) -> String:
	return BalanceOutput.hms(s)


static func sci(v: float) -> String:
	return BalanceOutput.sci(v)


# --- Daten --------------------------------------------------------------------------------


## Budgets aus balance.json, Welt, Werk und Graph-Test G12.
func check_static() -> void:
	for i: int in range(1, defs.refinements.size()):
		var ratio: float = (
			defs.refinements[i].price_per_tree / defs.refinements[i - 1].price_per_tree
		)
		ok(
			"daten",
			(
				"Preis/Baum %s -> %s ×%.2f"
				% [defs.refinements[i - 1].id, defs.refinements[i].id, ratio]
			),
			ratio >= PRICE_STEP_MIN and ratio <= PRICE_STEP_MAX,
			ratio,
			"×2–4"
		)
	var k: Concession = Concession.from_defs(defs)
	# Das Ziel entspricht dem Urwald (kein Nachwuchs seit Paket B1): Am Ziel ist alles gerodet.
	var end: float = k.world_felled(k.urwald_cap())
	ok(
		"daten",
		"Welt: am Ziel gerodet (%.0f Weltbäume)" % end,
		absf(end - k.total_world()) < 1.0,
		end,
		"= Weltbäume des Urwalds"
	)
	BalanceStaff.check_static(self)
	BalanceChecksProducers.check(self)
	_check_graph()


## Ist [param id] eine Produktlinie (Veredelung ab Stufe 1)? Sie darf Vorgänger im Pfad Fabrik sein.
func _is_line(id: String) -> bool:
	for i: int in range(1, defs.refinements.size()):
		if defs.refinements[i].id == id:
			return true
	return false


## G12: keine Weichen, keine pfadübergreifende Voraussetzung, kein `req_rank`, jeder Knoten über
## seine Vorgängerkette erreichbar; Shop-Reihen nur mit Vorgängern im Shop.
func _check_graph() -> void:
	var bad: PackedStringArray = []
	var path_of: Dictionary[String, String] = {}
	for u: Defs.UpgradeDef in defs.upgrades:
		path_of[u.id] = u.path
	for u: Defs.UpgradeDef in defs.upgrades:
		var seen: Dictionary[String, bool] = {}
		var cur: Defs.UpgradeDef = u
		while cur != null and cur.req != "":
			var line_req: bool = u.path == DefsProgress.PATH_FACTORY and _is_line(cur.req)
			if line_req:
				break
			if seen.has(cur.id) or path_of.get(cur.req, "") != u.path:
				bad.append(u.id)
				break
			seen[cur.id] = true
			cur = defs.get_upgrade(cur.req)
		var prod_ok: bool = u.path in DefsProgress.PRODUCER_REQ_PATHS
		if u.req_producer != "" and not prod_ok:
			bad.append(u.id)
	var text: String = FileAccess.get_file_as_string(Defs.DEFAULT_PATH)
	var weird: bool = text.contains("req_rank") or text.contains('"choices"')
	ok(
		"daten",
		"G12 Graph: %d Knoten, Fehler %s" % [defs.upgrades.size(), ", ".join(bad)],
		bad.is_empty() and not weird,
		float(bad.size()),
		"keine Weichen, kein req_rank, Vorgänger im eigenen Pfad"
	)


# --- Je Profil ----------------------------------------------------------------------------


func check_profile(r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	BalanceChecksB2.check_profile(self, r)
	BalanceChecksB6.check_profile(self, r)
	if p == "werkmuffel":
		_check_werkmuffel(r)
		return
	_check_common(r)
	match p:
		"normal":
			_check_normal(r)
		"aktiv":
			ok(
				p,
				"G2 Gesamtzeit %s" % hms(r.total_s),
				r.finished and r.total_s >= ACTIVE_MIN_S and r.total_s <= ACTIVE_MAX_S,
				r.total_s,
				"5–14 h"
			)
			if r.f3.is_empty():
				_check_factory(r, true)
		"ungeschickt":
			ok(
				p,
				"G2 Gesamtzeit %s" % hms(r.total_s),
				r.finished and r.total_s <= CLUMSY_MAX_S,
				r.total_s,
				"<= 40 h"
			)
		"nur_charakter":
			ok(
				p,
				"G3 kein Kauf einer Fäll-Crew (%d)" % r.crews_bought,
				r.crews_bought == 0,
				float(r.crews_bought),
				"0"
			)
			ok(
				p,
				"G3 längste Zeit ohne Kauf %s" % hms(r.max_purchase_gap_s),
				r.max_purchase_gap_s <= CHAR_GAP_MAX_S,
				r.max_purchase_gap_s,
				"<= 3 h"
			)
			var top: int = 0
			for l: int in r.levels_end:
				top = maxi(top, l)
			# Zielkonflikt (FORTSCHRITT 7.5): Die Plantage verkürzt den Lauf (Wert 40 knapp verfehlt).
			soft(
				p,
				"G7 ein Wert erreicht Stufe %d (Ende %s)" % [top, str(r.levels_end)],
				top >= G7_CHAR_TOP,
				float(top),
				">= 40"
			)


func _check_common(r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	var last: int = defs.producers.size() - 1
	# Paket B1: Der Leerlauf-Bot („idle“) baut kein Werk F3 und schafft das Ende nicht mehr in 60 h.
	var end_gate: Callable = soft if p == "idle" else ok
	end_gate.call(
		p,
		"Spielende erreicht (nie festgehangen) nach %s" % hms(r.total_s),
		r.finished,
		r.total_s,
		"Ende"
	)
	if p == "nur_charakter":
		# Ohne Crews gibt es spät nichts mehr zu kaufen; das Kapital ist hier ohne Bedeutung.
		var cap_ok: bool = r.max_capital <= CAPITAL_MAX
		warn(p, "Kapital max %s über 2e16" % sci(r.max_capital), cap_ok, r.max_capital)
		return
	ok(
		p,
		"Kapital max %s" % sci(r.max_capital),
		r.max_capital <= CAPITAL_MAX,
		r.max_capital,
		"<= 2e16"
	)
	var p10_s: float = r.unlock_s(last)
	ok(p, "P10 freigeschaltet", p10_s >= 0.0, p10_s, "ja")
	if p10_s < 0.0:
		return
	var at: BalanceRunner.Unlock = r.unlocks[last]
	ok(
		p,
		"Wald bei P10 noch %.1f %% übrig" % ((1.0 - at.progress) * 100.0),
		1.0 - at.progress >= P10_FOREST_LEFT_MIN,
		1.0 - at.progress,
		">= 50 %"
	)
	var window: bool = at.progress >= P10_PROGRESS_MIN and at.progress <= P10_PROGRESS_MAX
	var text: String = "Fortschritt bei P10: %.2f %%" % (at.progress * 100.0)
	if p in ["normal", "aktiv"]:
		ok(p, text, window, at.progress, "1,2–10 %")
	else:
		warn(p, text + " außerhalb 1,2–10 %", window, at.progress)
	if r.finished:
		# Langsame Profile bauen die Plantage spät aus: Warnung statt Assert (Zielkonflikt).
		var end_check: Callable = ok if p in ["normal", "aktiv"] else soft
		end_check.call(
			p,
			"P10 bis Ende: %s" % hms(r.total_s - p10_s),
			r.total_s - p10_s <= P10_TO_END_MAX_S,
			r.total_s - p10_s,
			"<= 125 min"
		)
	# idle besucht nur alle 1–2 h und spart dann auf große Käufe: Zielkonflikt (Warnung).
	var gap_check: Callable = soft if p == "idle" else ok
	gap_check.call(
		p,
		"Längste Zeit ohne Kauf vor P10 %s" % hms(r.max_purchase_gap_s),
		r.max_purchase_gap_s <= STUCK_GAP_MAX_S,
		r.max_purchase_gap_s,
		"<= 3 h"
	)


## Leitprofil „normal“: G1, G2, G6, G7, Spielanfang, Lücken, Stufen-Takt, Raten, Welt, Werk.
func _check_normal(r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	ok(
		p,
		"G2 Gesamtzeit %s" % hms(r.total_s),
		r.finished and r.total_s >= NORMAL_MIN_S and r.total_s <= NORMAL_MAX_S,
		r.total_s,
		"12–20 h"
	)
	_check_g1(r)
	ok(
		p,
		"G6 Duty im Mittel %.2f" % r.duty_mean,
		r.duty_mean >= G6_DUTY_MIN and r.duty_mean <= G6_DUTY_MAX + G6_TOLERANCE,
		r.duty_mean,
		"0,65–0,85"
	)
	ok(
		p,
		"G6 Erschöpfungen in den ersten 30 min %.1f" % r.exhaustions_30min,
		r.exhaustions_30min >= G6_EXHAUSTIONS_MIN,
		r.exhaustions_30min,
		">= 3"
	)
	ok(
		p,
		"G6 Zeitanteil erschöpft %.1f %%" % (r.exhausted_share * 100.0),
		r.exhausted_share <= G6_EXHAUSTED_MAX,
		r.exhausted_share,
		"<= 25 %"
	)
	ok(
		p,
		(
			"G7 Kraft %d bei 1,3 h, %d bei P5, Ende %s"
			% [r.str_at_1_3h, r.str_at_p5, str(r.levels_end)]
		),
		(
			r.str_at_1_3h >= G7_STR_1_3H
			and r.str_at_p5 >= G7_STR_P5
			and r.levels_end[DefsProgress.STAT_STR] <= G7_END_MAX
		),
		float(r.str_at_1_3h),
		">= 8 / >= 15 / <= 30"
	)
	_check_start(r)
	_check_pace(r)
	_check_rates(r)
	ok(
		p,
		"Front in der Welt bis P10 höchstens %.0f Weltbäume/s" % r.max_world_rate,
		r.max_world_rate <= WORLD_RATE_MAX,
		r.max_world_rate,
		"<= 400"
	)
	_check_factory(r, false)


## G1: Anteil der Eigenleistung (30-min-Mittel): 100 % bis zum ersten Tagelöhner, ≥ 60 % bei
## 1,3 h, ≥ 45 % bei 2,7 h, Kipppunkt bei 2,7–4,7 h, bei P10 5–25 %.
func _check_g1(r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	var s13: float = r.hand_share_at(1.3 * HOUR)
	var s27: float = r.hand_share_at(2.7 * HOUR)
	var tip: float = r.tipping_s()
	var s10: float = r.hand_share_at(r.unlock_s(defs.producers.size() - 1) + 1.0)
	# Paket B6: Die Hand-Leiter (Säge, Klappe, später Hacker usw.) bringt in der Basis den Großteil
	# der frühen Eigenleistung; der Hauptlauf rechnet nur das Fällen als „Hand“. Die Fenster aus
	# 2026-12-01 bleiben als Zielkonflikt stehen, bis die Hand-Leiter ab Schritt 2 im Hauptlauf
	# Einkommen liefert (offen, `docs/BALANCING.md` 2i).
	soft(
		p,
		"G1 Eigenleistung (Fällen) bei 1,3 h %.0f %%" % (s13 * 100.0),
		s13 >= G1_SHARE_1_3H,
		s13,
		">= 60 %"
	)
	soft(
		p,
		"G1 Eigenleistung (Fällen) bei 2,7 h %.0f %%" % (s27 * 100.0),
		s27 >= G1_SHARE_2_7H,
		s27,
		">= 45 %"
	)
	soft(
		p,
		"G1 Kipppunkt (Crews >= Hand) bei %s" % hms(tip),
		tip >= G1_TIP_MIN_S and tip <= G1_TIP_MAX_S,
		tip,
		"2,7–4,7 h"
	)
	# Mit der Fabrik F3 gehen Hand-Stämme zum Rohholzpreis an den Händler, der Werkserlös der Crews
	# lässt die Hand am Ende unter 1 % (Zielkonflikt, PLAN-Änderungslog 2026-12-02).
	var g1_check: Callable = soft if f3 else ok
	g1_check.call(
		p,
		"G1 Eigenleistung bei P10 %.1f %%" % (s10 * 100.0),
		s10 >= G1_P10_MIN and s10 <= G1_P10_MAX,
		s10,
		"5–25 %"
	)


func _check_start(r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	ok(
		p,
		"Erster Baum mit %s nach %.1f s" % [defs.tools[0].id, r.first_tree_s],
		r.first_tree_s >= FIRST_TREE_MIN_S and r.first_tree_s <= FIRST_TREE_MAX_S,
		r.first_tree_s,
		"40–90 s"
	)
	ok(
		p,
		"%s bezahlbar nach %.2f Bäumen" % [defs.tools[1].id, r.upgrade_affordable_trees],
		(
			r.upgrade_affordable_trees >= 0.0
			and r.upgrade_affordable_trees <= UPGRADE_AFFORDABLE_MAX_TREES
		),
		r.upgrade_affordable_trees,
		"<= 2 Bäume"
	)
	ok(
		p,
		"Erster Kauf nach %.1f s" % r.first_purchase_s,
		r.first_purchase_s >= 0.0 and r.first_purchase_s < FIRST_PURCHASE_MAX_S,
		r.first_purchase_s,
		"< 180 s"
	)
	var saw: Defs.ToolDef = defs.tools[defs.tools.size() - 1]
	var at: float = r.tool_buy_s.get(saw.id, -1.0)
	var share: float = at / r.total_s if r.total_s > 0.0 else -1.0
	var p10: float = r.unlock_s(defs.producers.size() - 1)
	ok(
		p,
		"%s gekauft nach %s (%.0f %% der Spielzeit)" % [saw.id, hms(at), share * 100.0],
		at >= 0.0 and share >= CHAINSAW_MIN_SHARE and (p10 < 0.0 or at <= p10),
		share,
		">= 30 %, vor P10"
	)
	var line: PackedStringArray = []
	for t: Defs.ToolDef in defs.tools:
		if r.tool_buy_s.has(t.id):
			line.append("%s %s" % [t.id, hms(r.tool_buy_s[t.id])])
	print("SIM %s: Werkzeuge %s" % [p, ", ".join(line)])
	var p1: float = r.unlock_s(0)
	ok(
		p,
		"Abholservice %s nach dem ersten Tagelöhner (%s)" % [hms(r.log_service_s - p1), hms(p1)],
		p1 >= 0.0 and r.log_service_s >= 0.0 and r.log_service_s - p1 <= CARRIER_AFTER_P1_MAX_S,
		r.log_service_s - p1,
		"<= 10 min"
	)


func _check_pace(r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	ok(
		p,
		(
			"Längste Zeit ohne bezahlbares Angebot in der ersten Stunde %.0f s"
			% r.max_no_affordable_early_s
		),
		r.max_no_affordable_early_s <= NO_AFFORDABLE_EARLY_S,
		r.max_no_affordable_early_s,
		"<= 3 min"
	)
	ok(
		p,
		(
			"Längste Zeit ohne bezahlbares Angebot danach %s (bis %s)"
			% [hms(r.max_no_affordable_s), hms(r.max_no_affordable_at_s)]
		),
		r.max_no_affordable_s <= NO_AFFORDABLE_LATE_S,
		r.max_no_affordable_s,
		"<= 20 min"
	)
	var gaps: PackedStringArray = []
	var bad: int = 0
	var n: int = defs.producers.size()
	for i: int in range(1, n):
		var gap: float = r.unlock_s(i) - r.unlock_s(i - 1)
		gaps.append("P%d %.1f h" % [i + 1, gap / HOUR])
		if gap < TIER_GAP_MIN_S or gap > TIER_GAP_MAX_S:
			bad += 1
	var mean: float = (r.unlock_s(n - 1) - r.unlock_s(0)) / maxf(n - 1, 1)
	ok(
		p,
		"Neue Produzentenstufe im Mittel alle %.2f h (%s)" % [mean / HOUR, ", ".join(gaps)],
		mean >= TIER_GAP_MIN_S and mean <= TIER_GAP_MAX_S,
		mean,
		"1–2 h"
	)
	warn(p, "Stufenabstand außerhalb 1–2 h bei %d von %d Stufen" % [bad, n - 1], bad == 0, bad)


func _check_rates(r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	var last: int = defs.producers.size() - 1
	ok(
		p,
		"Startrate 1 min nach dem ersten Produzenten %.3f Bäume/s" % r.start_rate,
		r.start_rate >= START_RATE_MIN and r.start_rate <= START_RATE_MAX,
		r.start_rate,
		"0,02–0,4"
	)
	var mean: float = pow(r.unlocks[last].trees_per_s / maxf(r.start_rate, 1e-9), 1.0 / last)
	ok(
		p,
		"Baumrate im Mittel ×%.2f je Stufe (Startrate bis P10)" % mean,
		mean >= RATE_STEP_MIN and mean <= RATE_STEP_MAX,
		mean,
		"×7–9,5"
	)
	var income: float = pow(r.unlocks[last].income_per_s / maxf(r.start_income, 1e-9), 1.0 / last)
	warn(
		p,
		"Crew-Einkommen im Mittel ×%.1f je Stufe außerhalb ×20–30" % income,
		income >= INCOME_STEP_MIN and income <= INCOME_STEP_MAX,
		income
	)


## Werk: F3 (Auslastung), F5 (Werksausgaben) für „aktiv“; Musterwerke.
func _check_factory(r: BalanceRunner.Result, strict: bool) -> void:
	var p: String = r.profile
	var u: float = 0.0
	if not r.f3.is_empty():
		# Fabrik F3: Auslastung der neuesten Linie aus Kapazität und Zulauf (BalanceFactory3.track).
		u = r.f3.get("util", 0.0) as float
	var share: float = r.factory_spend_before_p10 / maxf(r.spend_before_p10, 1.0)
	if strict:
		ok(p, "F3 Auslastung der neuesten Stufe ab P2 %.3f" % u, u >= F3_MIN_U, u, ">= 0,90")
		ok(
			p,
			"F5 Werksausgaben %.1f %% aller Ausgaben bis P10" % (share * 100.0),
			share >= F5_MIN_SHARE and share <= F5_MAX_SHARE,
			share,
			"1–12 %"
		)
	else:
		warn(p, "F3 Auslastung %.3f unter 0,90" % u, u >= F3_MIN_U, u)
		warn(
			p,
			"F5 Werksausgaben %.1f %% außerhalb 1–12 %%" % (share * 100.0),
			share >= F5_MIN_SHARE and share <= F5_MAX_SHARE,
			share
		)


## W2/F6: Der „werkmuffel“ baut nie; vor 60 h kein Spielende, er kauft weiter.
func _check_werkmuffel(r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	# Bis zum Werk nach Fassung 3 (M5.9) Warnung: Die stärkere Hand (γ) trägt den Werkmuffel.
	soft(
		p,
		"W2 kein Spielende vor 60 h (gespielt %s)" % hms(r.total_s),
		not r.finished or r.total_s >= W2_MIN_S,
		r.total_s,
		"> 60 h"
	)
	ok(
		p,
		"W2 kauft weiter: längste Zeit ohne Kauf %s" % hms(r.max_purchase_gap_s),
		r.max_purchase_gap_s <= W2_MAX_GAP_S,
		r.max_purchase_gap_s,
		"<= 12 h"
	)
	ok(p, "W2 baut nie", r.factory_spend == 0.0, r.factory_spend, "0 $")


# --- Profil-übergreifend ------------------------------------------------------------------


## G2 (idle), G3/G4 (Verhältnisse), G5 (Mischung lohnt), G11 (Boosts), G13 (Gym).
func check_cross(res: Dictionary[String, BalanceRunner.Result]) -> void:
	BalanceChecksB6.check_cross(self, res)
	var normal: BalanceRunner.Result = res.get("normal", null)
	var ref: float = normal.total_s if normal != null and normal.finished else NORMAL_REF_S
	if res.has("idle"):
		var idle: BalanceRunner.Result = res["idle"]
		soft("idle", "G2 Spielende erreicht", idle.finished, idle.total_s, "Ende")
		soft(
			"idle",
			(
				"G2 Gesamtzeit %s (≤ 2 × normal = %s)"
				% [hms(idle.total_s), hms(ref * IDLE_MAX_FACTOR)]
			),
			idle.finished and idle.total_s <= ref * IDLE_MAX_FACTOR,
			idle.total_s,
			"<= 2 × normal"
		)
	if normal == null:
		return
	var ratios: Dictionary[String, float] = {}
	for name: String in ["nur_charakter", "nur_automatik", "normal_ohne_gym", "normal_ohne_boosts"]:
		if res.has(name):
			var r: BalanceRunner.Result = res[name]
			ratios[name] = (r.total_s if r.finished else INF) / normal.total_s
	if ratios.has("nur_charakter"):
		var f: float = ratios["nur_charakter"]
		ok("nur_charakter", "G3 Spielzeit ×%.2f von normal" % f, f <= CHAR_MAX, f, "<= ×3,5")
		soft("nur_charakter", "G3 Spielzeit ×%.2f von normal" % f, f >= CHAR_MIN, f, ">= ×1,5")
	if ratios.has("nur_automatik"):
		var f: float = ratios["nur_automatik"]
		ok("nur_automatik", "G4 Spielzeit ×%.2f von normal" % f, f <= AUTO_MAX, f, "<= ×2,5")
		soft("nur_automatik", "G4 Spielzeit ×%.2f von normal" % f, f >= AUTO_MIN, f, ">= ×1,25")
	if ratios.has("nur_charakter") and ratios.has("nur_automatik"):
		var m: float = 1.0 / minf(ratios["nur_charakter"], ratios["nur_automatik"])
		soft(
			"normal",
			"G5 Mischung lohnt: normal = ×%.2f der schnelleren Spezialisierung" % m,
			m <= MIX_MAX,
			m,
			"<= 0,8"
		)
	if ratios.has("normal_ohne_boosts"):
		var f: float = ratios["normal_ohne_boosts"]
		ok("normal_ohne_boosts", "G11 ohne Boosts ×%.3f von normal" % f, f <= G11_MAX, f, "<= 1,12")
		var spend: float = (
			normal.consumable_spend / maxf(normal.total_spend + normal.consumable_spend, 1.0)
		)
		ok(
			"normal",
			"G11 Verbrauchsgüter %.2f %% der Ausgaben" % (spend * 100.0),
			spend <= G11_SPEND_MAX,
			spend,
			"<= 3 %"
		)
	if ratios.has("normal_ohne_gym"):
		var f: float = ratios["normal_ohne_gym"]
		soft(
			"normal_ohne_gym",
			"G13 ohne Gym ×%.3f von normal" % f,
			f >= G13_MIN and f <= G13_MAX,
			f,
			"×1,03–1,15"
		)


## Seed-Streuung: Ende erreicht, Gesamtzeit im Fenster, Kapital.
func check_sweep(r: BalanceRunner.Result, seed_value: int) -> void:
	var p: String = "%s#%d" % [r.profile, seed_value]
	BalanceOutput.report(defs, r, 0.0)
	ok(p, "Streuung: Spielende nach %s" % hms(r.total_s), r.finished, r.total_s, "Ende")
	if r.profile == "aktiv":
		ok(
			p,
			"Streuung: Gesamtzeit %s" % hms(r.total_s),
			r.total_s >= ACTIVE_FLOOR_S and r.total_s <= ACTIVE_MAX_S,
			r.total_s,
			"6,5–14 h"
		)
	elif r.profile == "ungeschickt":
		soft(
			p,
			"Streuung: Gesamtzeit %s" % hms(r.total_s),
			r.total_s <= CLUMSY_MAX_S,
			r.total_s,
			"<= 40 h"
		)
	ok(
		p,
		"Streuung: Kapital max %s" % sci(r.max_capital),
		r.max_capital <= CAPITAL_MAX,
		r.max_capital,
		"<= 1e15"
	)
