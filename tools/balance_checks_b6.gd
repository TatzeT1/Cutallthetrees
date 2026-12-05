class_name BalanceChecksB6
extends RefCounted
## Struktur-Asserts nach dem Basis-Umbau (Paket B6, `docs/PLAN_BASIS.md` 1.3): erstes Brett,
## erste Automatisierung, Anzahl Konzessionen, keine Lücke im Profil „aktiv“, kein Schnellfeuer
## an den Hand-Stationen, werkmuffel gegen normal. Grundlage ist der Hand-Leiter-Bot
## ([BalanceLadder], echte Kern-Befehle) und die Erneuerungen im Hauptlauf ([BalanceRunner]).
## Feintuning der Werte macht der User; hier gelten Startfenster.

const MIN: float = 60.0
## Erstes Brett verkauft (Zahnstocher bis Klappe): normal höchstens 8 min.
const FIRST_BOARD_MAX_S: float = 8.0 * MIN
const FIRST_BOARD_CLUMSY_MAX_S: float = 15.0 * MIN
## Erste Automatisierung (Sägestraße bezahlt und umgerüstet): normal 35–60 min.
const AUTO_MIN_S: float = 35.0 * MIN
const AUTO_MAX_S: float = 60.0 * MIN
const AUTO_ACTIVE_MIN_S: float = 25.0 * MIN
const AUTO_CLUMSY_MAX_S: float = 90.0 * MIN
## Konzessionen im Leitprofil: 6–9.
const CONC_MIN: int = 6
const CONC_MAX: int = 9
## Profil „aktiv“: keine Lücke ohne Kauf oder Aufgabe über 3 min.
const GAP_ACTIVE_MAX_S: float = 3.0 * MIN
## werkmuffel mindestens so viel mal „normal“.
const MUFFEL_MIN_FACTOR: float = 3.0


## Asserts je Profil.
static func check_profile(c: BalanceChecks, r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	var l: BalanceLadder.Result = r.ladder
	if l == null:
		return
	var hms: Callable = BalanceChecks.hms
	if p == "normal":
		c.ok(
			p,
			"B6 erstes Brett nach %s" % hms.call(l.first_board_s),
			l.first_board_s > 0.0 and l.first_board_s <= FIRST_BOARD_MAX_S,
			l.first_board_s,
			"<= 8 min"
		)
		c.ok(
			p,
			"B6 erste Automatisierung nach %s" % hms.call(l.auto_s),
			l.auto_s >= AUTO_MIN_S and l.auto_s <= AUTO_MAX_S,
			l.auto_s,
			"35–60 min"
		)
		c.ok(
			p,
			"B6 Konzessionen %d" % (r.renewals + 1),
			r.renewals + 1 >= CONC_MIN and r.renewals + 1 <= CONC_MAX,
			float(r.renewals + 1),
			"6–9"
		)
	elif p == "aktiv":
		c.ok(
			p,
			"B6 erstes Brett nach %s" % hms.call(l.first_board_s),
			l.first_board_s > 0.0 and l.first_board_s <= FIRST_BOARD_MAX_S,
			l.first_board_s,
			"<= 8 min"
		)
		c.ok(
			p,
			"B6 erste Automatisierung nach %s" % hms.call(l.auto_s),
			l.auto_s >= AUTO_ACTIVE_MIN_S and l.auto_s <= AUTO_MAX_S,
			l.auto_s,
			"25–60 min"
		)
		c.ok(
			p,
			"B6 längste Lücke ohne Kauf/Aufgabe %.0f s" % l.max_gap_s,
			l.max_gap_s <= GAP_ACTIVE_MAX_S,
			l.max_gap_s,
			"<= 3 min"
		)
	elif p == "ungeschickt":
		c.ok(
			p,
			"B6 erstes Brett nach %s" % hms.call(l.first_board_s),
			l.first_board_s > 0.0 and l.first_board_s <= FIRST_BOARD_CLUMSY_MAX_S,
			l.first_board_s,
			"<= 15 min"
		)
		c.ok(
			p,
			"B6 erste Automatisierung nach %s" % hms.call(l.auto_s),
			l.auto_s > 0.0 and l.auto_s <= AUTO_CLUMSY_MAX_S,
			l.auto_s,
			"<= 90 min"
		)
	var fast: int = l.reasons.get(HandStations.TOO_FAST, 0) as int
	c.ok(
		p,
		"B6 Hand-Leiter %d Gänge, %d zu schnell (Kern prüft die Mindestdauer)" % [l.gangs, fast],
		l.gangs > 0 and fast == 0,
		float(fast),
		"> 0 Gänge, 0 zu schnell"
	)
	print(
		(
			"SIM INFO %-18s B6 Leiter: Brett %s, Säge %s, Klappe %s, Linie %s, Automatisierung %s, "
			+ (
				"%d Gänge (%d perfekt), %d Werkzeuge, %d Crews"
				% [
					p,
					hms.call(l.first_board_s),
					hms.call(l.saw_bought_s),
					hms.call(l.hatch_bought_s),
					hms.call(l.line_bought_s),
					hms.call(l.auto_s),
					l.gangs,
					l.perfect,
					l.tools_bought,
					l.crews
				]
			)
		)
	)


## Profil-übergreifend: werkmuffel gegen normal (ohne „normal“ im Lauf gilt der Bezug 20 h).
static func check_cross(c: BalanceChecks, res: Dictionary[String, BalanceRunner.Result]) -> void:
	if not res.has("werkmuffel"):
		return
	var m: BalanceRunner.Result = res["werkmuffel"]
	var ref: float = BalanceChecks.NORMAL_REF_S
	if res.has("normal") and res["normal"].finished:
		ref = res["normal"].total_s
	var f: float = (m.total_s if m.finished else INF) / maxf(ref, 1.0)
	c.ok("werkmuffel", "B6 werkmuffel ×%.1f von normal" % f, f >= MUFFEL_MIN_FACTOR, f, ">= ×3")
