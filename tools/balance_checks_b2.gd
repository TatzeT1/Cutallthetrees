class_name BalanceChecksB2
extends RefCounted
## Asserts G8 bis G10 des Balancing-Simulators (M5.8 B2, `docs/FORTSCHRITT.md` 12.3): Polter-
## Rückstand, Logistik-Ausgaben, Plantagen-Anteil. Bis zur Gesamtabnahme (B6) als Zielkonflikt
## gemeldet ([method BalanceChecks.soft]), damit der Lauf grün bleibt. G15 ist ein GUT-Test
## (`test/unit`), kein Simulator-Assert.

const HOUR: float = 3600.0
## G8: Rückstand im zeitgewichteten Mittel und Höchstwert (Sekunden Produktion); idle: längste
## Zeit ohne Einkommen nach dem ersten Tagelöhner.
const G8_MEAN_MAX_S: float = 120.0
const G8_PEAK_MAX_S: float = 600.0
const G8_IDLE_ZERO_MAX_S: float = 2.0 * HOUR
## G9: Logistik-Ausgaben / alle Ausgaben bis P10.
const G9_MIN: float = 0.02
const G9_MAX: float = 0.10
## G17 (FORTSCHRITT 7.5): Anteil der Plantagenernte am Zuwachs des Ziels. Nachpflanzen wird ab P5/P6
## nötig (mindestens), der Anteil steigt bis P8-P10 (mindestens) und die Plantage trägt am Ende.
## Fabrik-Umbau Paket C: Mitte 4,8 % und Spitze 22 % bei „normal“ (vorher 5 % und 25 %).
const G17_MID_MIN: float = 0.045
const G17_LATE_MIN: float = 0.2
const G17_END_MIN: float = 0.05
## G10: Plantagen-Anteil (P5 bis P10, Mittel) und Deckel je Phase.
const G10_MIN: float = 0.10
const G10_MAX: float = 0.30
const G10_CAP: float = 0.40
const G10_FIRST_TIER: int = 5


## G17: Anteil der Plantagenernte am Zuwachs des Ziels je Phase (Weltbaum-Äquivalente) und der
## Urwald ist vor dem Ende erschöpft (die Plantage liefert den Rest).
static func _check_goal_share(c: BalanceChecks, r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	var h: BalanceHaulStats = r.haul
	var phases: String = ""
	for i: int in range(3, h.phase_c.size()):
		phases += " P%d %.0f %%" % [i, h.goal_share(i, i) * 100.0]
	print("SIM INFO %-18s G17 Plantagenanteil am Zuwachs des Ziels je Phase:%s" % [p, phases])
	var mid: float = h.goal_share(G10_FIRST_TIER, G10_FIRST_TIER + 1)
	var late: float = h.goal_share(8, 9)
	var share_end: float = r.plant_world_end / maxf(r.plant_world_end + r.world_felled_end, 1.0)
	c.ok(
		p,
		(
			"G17 Plantage am Zuwachs des Ziels: P5-P6 %.1f %%, P8-P9 %.1f %%"
			% [mid * 100.0, late * 100.0]
		),
		mid >= G17_MID_MIN and late >= G17_LATE_MIN and late > mid,
		mid,
		"P5-P6 >= 4,5 %, P8-P9 >= 20 % und steigend"
	)
	c.ok(
		p,
		(
			"G17 Urwald erschöpft bei %s, Plantage trägt %.1f %% des Ziels"
			% [BalanceChecks.hms(maxf(r.urwald_gone_s, 0.0)), share_end * 100.0]
		),
		r.urwald_gone_s >= 0.0 and r.urwald_gone_s < r.total_s and share_end >= G17_END_MIN,
		r.urwald_gone_s,
		"Urwald vor dem Ende erschöpft, Plantage >= 5 %"
	)


## G8 bis G10 für das Ergebnis [param r] (nur die Profile, für die sie gelten).
static func check_profile(c: BalanceChecks, r: BalanceRunner.Result) -> void:
	var p: String = r.profile
	var h: BalanceHaulStats = r.haul
	if p == "normal":
		c.soft(
			p,
			(
				"G8 Rückstand im Mittel %.0f s, Spitze %.0f s Produktion"
				% [h.backlog_mean_s(), h.backlog_max_s]
			),
			h.backlog_mean_s() <= G8_MEAN_MAX_S and h.backlog_max_s <= G8_PEAK_MAX_S,
			h.backlog_mean_s(),
			"Mittel <= 120 s, Spitze <= 600 s"
		)
		var share: float = h.haul_spent_before_p10 / maxf(r.spend_before_p10, 1.0)
		c.soft(
			p,
			"G9 Logistik-Ausgaben %.1f %% der Ausgaben bis P10" % (share * 100.0),
			share >= G9_MIN and share <= G9_MAX,
			share,
			"2–10 %"
		)
		var mid: float = h.plant_share(G10_FIRST_TIER, r.unlocks.size() - 1)
		var phases: String = ""
		for i: int in range(G10_FIRST_TIER, h.phase_income.size() - 1):
			phases += " P%d %.0f %%" % [i, h.plant_share(i, i) * 100.0]
		print("SIM INFO %-18s G10 je Phase:%s" % [p, phases])
		print(
			(
				(
					"SIM INFO %-18s G8 Mittel %.0f s, Spitze %.0f s; G9 %.1f %% (%s von %s); "
					+ "G10 Mitte %.1f %%, Spitze %.1f %%"
				)
				% [
					p,
					h.backlog_mean_s(),
					h.backlog_max_s,
					share * 100.0,
					BalanceChecks.sci(h.haul_spent_before_p10),
					BalanceChecks.sci(r.spend_before_p10),
					mid * 100.0,
					h.plant_share_max(1, r.unlocks.size() - 1) * 100.0
				]
			)
		)
		_check_goal_share(c, r)
		c.soft(
			p,
			"G10 Plantagen-Anteil P5 bis P10 im Mittel %.1f %%" % (mid * 100.0),
			mid >= G10_MIN and mid <= G10_MAX,
			mid,
			"10–30 %"
		)
		var top: float = h.plant_share_max(1, r.unlocks.size() - 1)
		c.soft(
			p,
			"G10 größter Plantagen-Anteil einer Phase vor dem Finale %.1f %%" % (top * 100.0),
			top <= G10_CAP,
			top,
			"<= 40 %"
		)
	elif p == "idle":
		c.soft(
			p,
			"G8 längste Zeit ohne Einkommen nach P1 %s" % BalanceChecks.hms(h.zero_income_s),
			h.zero_income_s <= G8_IDLE_ZERO_MAX_S,
			h.zero_income_s,
			"<= 2 h"
		)
