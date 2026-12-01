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
## G10: Plantagen-Anteil (P5 bis P10, Mittel) und Deckel je Phase.
const G10_MIN: float = 0.10
const G10_MAX: float = 0.30
const G10_CAP: float = 0.40
const G10_FIRST_TIER: int = 5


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
