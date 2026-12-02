class_name BalanceChecksW
extends RefCounted
## Simulator-Asserts der Fabrik F3 (M5.9 Teil 1, Paket C; `docs/HOLZWIRTSCHAFT.md` 11.4): W1–W4,
## W9–W11 für Läufe mit `--factory3`. Alle zunächst als Warnung ([method BalanceChecks.soft]),
## bis Paket D die Item-Simulation und die Bau-Befehle integriert. W2 (werkmuffel) steht in
## [BalanceChecks]; W5–W8 und W12 sind Tests der Item-Simulation (Paket B).

## W1: Werksanteil ab Palmöl (Linie 3) und ab Biomasse (Linie 5), jeweils nach 40 min.
const W1_PALM: float = 0.5
const W1_BIO: float = 0.8
const W1_DELAY_S: float = 2400.0
## W3: Werksausgaben / alle Ausgaben bis P10 (aktiv).
const W3_MIN: float = 0.03
const W3_MAX: float = 0.12
## W4: Bauzeit-Anteil an der Spielzeit (normal).
const W4_MIN: float = 0.25
const W4_MAX: float = 0.5
## W9: Rohholz-Überlauf ab CO₂ (aktiv).
const W9_MAX: float = 0.2
## W10: Lager (Lkw-Ausfuhr) höchstens so lange voll am Stück.
const W10_MAX_S: float = 300.0
## W11: Abstand zwischen zwei Bauaufgaben (normal).
const W11_MAX_S: float = 3600.0


## Prüft die F3-Kennzahlen von [param r] (leer ohne `--factory3`).
static func check(c: BalanceChecks, r: BalanceRunner.Result) -> void:
	if r.f3.is_empty():
		return
	var p: String = r.profile
	if p == "normal":
		_w1(c, r)
		_w4(c, r)
		_w11(c, r)
	if p == "aktiv":
		_w3(c, r)
		_w9(c, r)
		_w10(c, r)


static func _w1(c: BalanceChecks, r: BalanceRunner.Result) -> void:
	var worst_palm: float = 1.0
	var worst_bio: float = 1.0
	var levels: PackedFloat64Array = r.f3.get("level_s", PackedFloat64Array())
	for w: PackedFloat64Array in r.f3.get("share_log", []):
		var lvl: int = int(w[1])
		if lvl >= 3 and lvl < levels.size() and w[0] >= levels[3] + W1_DELAY_S + 1800.0:
			worst_palm = minf(worst_palm, w[2])
		if lvl >= 5 and lvl < levels.size() and w[0] >= levels[5] + W1_DELAY_S + 1800.0:
			worst_bio = minf(worst_bio, w[2])
	c.soft(
		r.profile,
		"W1 Werksanteil ab Palmöl + 40 min %.0f %%" % (worst_palm * 100.0),
		worst_palm >= W1_PALM,
		worst_palm,
		">= 50 %"
	)
	c.soft(
		r.profile,
		"W1 Werksanteil ab Biomasse + 40 min %.0f %%" % (worst_bio * 100.0),
		worst_bio >= W1_BIO,
		worst_bio,
		">= 80 %"
	)


static func _w3(c: BalanceChecks, r: BalanceRunner.Result) -> void:
	var share: float = r.factory_spend_before_p10 / maxf(r.spend_before_p10, 1.0)
	c.soft(
		r.profile,
		"W3 Werksausgaben %.1f %% aller Ausgaben bis P10" % (share * 100.0),
		share >= W3_MIN and share <= W3_MAX,
		share,
		"3–12 %"
	)


static func _w4(c: BalanceChecks, r: BalanceRunner.Result) -> void:
	var share: float = _num(r, "build_total_s") / maxf(r.total_s, 1.0)
	c.soft(
		r.profile,
		"W4 Bauzeit-Anteil %.1f %% der Spielzeit" % (share * 100.0),
		share >= W4_MIN and share <= W4_MAX,
		share,
		"25–50 %"
	)


static func _w9(c: BalanceChecks, r: BalanceRunner.Result) -> void:
	var share: float = _num(r, "overflow_share")
	c.soft(
		r.profile,
		"W9 Rohholz-Überlauf ab CO2 %.1f %%" % (share * 100.0),
		share <= W9_MAX,
		share,
		"<= 20 %"
	)


static func _w10(c: BalanceChecks, r: BalanceRunner.Result) -> void:
	var s: float = _num(r, "max_van_short_s")
	c.soft(r.profile, "W10 Lager voll am Stück %.0f s" % s, s <= W10_MAX_S, s, "<= 5 min")


static func _w11(c: BalanceChecks, r: BalanceRunner.Result) -> void:
	var times: PackedFloat64Array = r.f3.get("build_times", PackedFloat64Array())
	var gap: float = 0.0
	var prev: float = 0.0
	for t: float in times:
		gap = maxf(gap, t - prev)
		prev = t
	var last_producer: float = r.unlock_s(c.defs.producers.size() - 1)
	var late: bool = (
		last_producer >= 0.0 and not times.is_empty() and times[times.size() - 1] > last_producer
	)
	c.soft(
		r.profile,
		"W11 größter Abstand der Bauaufgaben %s" % BalanceChecks.hms(gap),
		gap <= W11_MAX_S,
		gap,
		"<= 60 min"
	)
	c.soft(r.profile, "W11 keine Bauaufgabe im Finale", not late, 1.0 if late else 0.0, "keine")


static func _num(r: BalanceRunner.Result, key: String) -> float:
	var v: float = r.f3.get(key, 0.0)
	return v
