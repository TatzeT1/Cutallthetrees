class_name BalanceChecksProducers
extends RefCounted
## Simulator-Asserts der Produzenten-Leiter (Fabrik-Umbau Paket C, B6; `docs/PLAN_FABRIK_UMBAU.md`
## 4.1): kein Raten-Sprung über ×10 zwischen zwei Stufen, Bäume je Dollar streng fallend und
## „Stufe weit vor der Zeit“ (Debug-Geld-Szenario des Playtests: eine P9-Einheit mit 1e15 $ darf
## die Konzession nicht in unter 10 Minuten räumen). Statische Prüfungen auf den Daten.

## Größter erlaubter Sprung der Basisrate von einer Stufe zur nächsten.
const MAX_JUMP: float = 10.0
## „Stufe weit vor der Zeit“: Kapital, Zeit bis zur geräumten Konzession, Stand der Statistik
## (Statistik-Bäume, wie im Playtest beim Kauf von P9) und die Stufe, bis zu der je eine Einheit
## gekauft wird.
const EARLY_CAPITAL: float = 1.0e15
const EARLY_MIN_CLEAR_S: float = 600.0
const EARLY_FELLED: float = 7.0e4
const EARLY_TOP_TIER: String = "p9"


static func check(c: BalanceChecks) -> void:
	var d: Defs = c.defs
	for i: int in range(1, d.producers.size()):
		var a: Defs.ProducerDef = d.producers[i - 1]
		var b: Defs.ProducerDef = d.producers[i]
		if b.replication_doubling_s == 0.0:
			var jump: float = b.base_rate / a.base_rate
			c.ok(
				"daten",
				"Rate %s -> %s ×%.2f" % [a.id, b.id, jump],
				jump <= MAX_JUMP * (1.0 + 1e-9),
				jump,
				"Sprung <= ×10"
			)
		var per_a: float = a.base_rate / a.base_cost
		var per_b: float = b.base_rate / b.base_cost
		c.ok(
			"daten",
			(
				"Bäume/s je $ %s -> %s: %s -> %s"
				% [a.id, b.id, BalanceChecks.sci(per_a), BalanceChecks.sci(per_b)]
			),
			per_b < per_a,
			per_b,
			"streng fallend"
		)
	_check_early_tier(c)


## Eine Stufe weit vor der Zeit: je eine Einheit bis [constant EARLY_TOP_TIER] mit
## [constant EARLY_CAPITAL] ohne Upgrades räumt die Konzession nicht in < 10 min.
static func _check_early_tier(c: BalanceChecks) -> void:
	var d: Defs = c.defs
	var eco: Economy = Economy.new(d)
	var st: GameState = GameState.new_game(d)
	st.capital = EARLY_CAPITAL
	st.felled = EARLY_FELLED
	for p: Defs.ProducerDef in d.producers:
		if not eco.buy_producer(st, p.id, 1):
			c.ok("daten", "Stufe weit vor der Zeit: %s nicht kaufbar" % p.id, false, 0.0, "kaufbar")
			return
		if p.id == EARLY_TOP_TIER:
			break
	var conc: Concession = eco.concession(st)
	var w_rate: float = conc.world_rate(eco.trees_per_second(st), st.felled)
	var clear_s: float = conc.total_world() / maxf(w_rate, 1e-9)
	c.ok(
		"daten",
		(
			"Stufe weit vor der Zeit: je 1 bis %s bei F=%s räumt die Welt in %.0f s"
			% [EARLY_TOP_TIER, BalanceChecks.sci(EARLY_FELLED), clear_s]
		),
		clear_s >= EARLY_MIN_CLEAR_S,
		clear_s,
		">= 10 min"
	)
