class_name BalanceHaulStats
extends RefCounted
## Zähler eines Simulator-Laufs zu Abholern und Plantage (M5.8 B2, Ergebnis-Feld `haul`); gefüllt
## von [BalanceLogistics]. Reine Daten ohne Abhängigkeit vom Runner.

## Zeitgewichteter Rückstand in Sekunden Produktion und sein Höchstwert.
var backlog_s_weighted: float = 0.0
var backlog_time_s: float = 0.0
var backlog_max_s: float = 0.0
## Ausgaben für Abholer-Einheiten und Logistik-Knoten (gesamt, bis P10).
var haul_spent: float = 0.0
var haul_spent_before_p10: float = 0.0
var hires: int = 0
## Längste Zeit ohne Einkommen nach dem ersten Produzenten (idle, G8).
var zero_income_s: float = 0.0
var zero_run_s: float = 0.0
## Einkommen und Plantagen-Ertrag je Phase (Index = Zahl der gekauften Stufen, G10).
var phase_income: PackedFloat64Array = []
var phase_plant: PackedFloat64Array = []
var phase_s: PackedFloat64Array = []
## Zuwachs des Gesamtstands C und der Plantagenernte (Weltbaum-Äquivalente) je Phase: Anteil der
## Plantage am Zuwachs des Ziels (FORTSCHRITT 7.5, G17).
var phase_c: PackedFloat64Array = []
var phase_cp: PackedFloat64Array = []
var last_c: float = 0.0
var last_cp: float = 0.0
## Stichproben: `[t_s, Abholer je Art..., Forst-Personal je Art...]`.
var counts: Array[PackedFloat64Array] = []
## Zeitpunkt des ersten Kaufs je Art.
var first_buy_s: Dictionary[String, float] = {}
## Stückzahl des nächsten Forst-Kaufs (Stapel, siehe [BalanceForestry]).
var batch: Dictionary[String, int] = {}
var tick_acc: float = 0.0
var last_total: float = 0.0
var last_plant: float = 0.0
var row_plant: float = 0.0
var row_t: float = 0.0
var next_count_s: float = 0.0


## Mittlerer Rückstand in Sekunden Produktion.
func backlog_mean_s() -> float:
	return backlog_s_weighted / maxf(backlog_time_s, 1.0)


## Anteil der Plantage am Einkommen über die Phasen [param from_tier] bis [param to_tier].
func plant_share(from_tier: int, to_tier: int) -> float:
	var inc: float = 0.0
	var pl: float = 0.0
	for i: int in range(from_tier, mini(to_tier + 1, phase_income.size())):
		inc += phase_income[i]
		pl += phase_plant[i]
	return pl / maxf(inc, 1e-12)


## Anteil der Plantagenernte am Zuwachs des Ziels über die Phasen [param from_tier] bis
## [param to_tier] (Weltbaum-Äquivalente).
func goal_share(from_tier: int, to_tier: int) -> float:
	var c: float = 0.0
	var cp: float = 0.0
	for i: int in range(from_tier, mini(to_tier + 1, phase_c.size())):
		c += phase_c[i]
		cp += phase_cp[i]
	return cp / maxf(c, 1e-12)


## Größter Plantagenanteil einer Phase von [param from_tier] bis [param to_tier] (ab 5 min).
func plant_share_max(from_tier: int, to_tier: int) -> float:
	var m: float = 0.0
	for i: int in range(from_tier, mini(to_tier + 1, phase_income.size())):
		if phase_s[i] >= 300.0 and phase_income[i] > 0.0:
			m = maxf(m, phase_plant[i] / phase_income[i])
	return m
