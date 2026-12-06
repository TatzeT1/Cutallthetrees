class_name BalanceHaulStats
extends RefCounted
## Zähler eines Simulator-Laufs zu Abholern (M5.8 B2, Ergebnis-Feld `haul`); gefüllt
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
## Einkommen je Phase (Index = Zahl der gekauften Stufen).
var phase_income: PackedFloat64Array = []
var phase_s: PackedFloat64Array = []
## Stichproben: `[t_s, Abholer je Art...]`.
var counts: Array[PackedFloat64Array] = []
## Zeitpunkt des ersten Kaufs je Art.
var first_buy_s: Dictionary[String, float] = {}
## Stückzahl des nächsten Abholer-Kaufs (Stapel).
var batch: Dictionary[String, int] = {}
var tick_acc: float = 0.0
var last_total: float = 0.0
var next_count_s: float = 0.0


## Mittlerer Rückstand in Sekunden Produktion.
func backlog_mean_s() -> float:
	return backlog_s_weighted / maxf(backlog_time_s, 1.0)
