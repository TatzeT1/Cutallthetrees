class_name BalanceStaff
extends RefCounted
## Assert G16 des Balancing-Simulators (M6 Teil 3, `docs/FORTSCHRITT.md` 18.5, `docs/PLAN.md`
## Abnahme M6): Verlust durch Störungen ohne Personal 5–15 %, mit passendem Personal höchstens 3 %.
## Zwei Teile: die DATEN ([member DefsStaff.StaffDef.loss_share] und die Abschläge `cut` der
## Aufgaben,
## [StaffEffects.expected_loss_pm]) und der EREIGNIS-LAUF ([method check_events], M6 Teil 2): die
## Störungen des Gegenwinds laufen an einem echten Werk, der Verlust wird gemessen. Personal ist nur
## eine Optimierung: kein Profil weist zu, die Ergebnisse der übrigen Asserts bleiben unberührt
## (der Planungsrechner der Profile kennt keine Störungen, sie wirken nur live).

## Grundverlust ohne Personal (Promille des Werks-Durchsatzes): Untergrenze und Obergrenze.
const BASE_MIN_PM: int = 50
const BASE_MAX_PM: int = 150
## Mit passendem Personal höchstens 3 %.
const COVERED_MAX_PM: int = 30
## Größter Zuschlag einer Zuweisung auf die Leistung (Optimierung, nie Pflicht).
const BONUS_MAX: float = 0.20
const COVER: Array[String] = ["guard", "narrative", "habitat", "maintain"]
## Werks-Rollen, die diese Aufgaben ausführen (Werkschutz, PR, Wildtier-Management, Instandhaltung).
const COVER_ROLES: Array[String] = ["security", "pr", "wildlife", "maintenance"]


static func check_static(c: BalanceChecks) -> void:
	var defs: Defs = c.defs
	if not defs.staff.enabled:
		return
	var share: float = 0.0
	for inc: String in defs.staff.loss_share:
		share += defs.staff.loss_share[inc]
	c.ok(
		"daten",
		"G16 Verlustanteile der Störungsarten ergeben %.2f" % share,
		absf(share - 1.0) < 1.0e-9,
		share,
		"= 1"
	)
	var worst: int = StaffEffects.expected_loss_pm(defs, BASE_MAX_PM, COVER)
	c.ok(
		"daten",
		"G16 mit Personal %.1f %% bei 15 %% Grundverlust (ohne Personal 5–15 %%)" % (worst / 10.0),
		worst <= COVERED_MAX_PM,
		float(worst),
		"<= 3 %"
	)
	var bare: int = StaffEffects.expected_loss_pm(defs, BASE_MIN_PM, [])
	c.ok(
		"daten",
		"G16 ohne Personal %.1f %% bei 5 %% Grundverlust" % (bare / 10.0),
		bare == BASE_MIN_PM,
		float(bare),
		"= Grundverlust"
	)
	# Kein einzelner Dienst genügt allein: Personal ist ein Zusammenspiel, kein Einzelknopf.
	var alone_ok: bool = true
	for t: String in COVER:
		var one: Array[String] = [t]
		if StaffEffects.expected_loss_pm(defs, BASE_MAX_PM, one) <= COVERED_MAX_PM:
			alone_ok = false
	c.ok(
		"daten",
		"G16 kein Dienst allein senkt den Verlust auf 3 %",
		alone_ok,
		0.0,
		"alle vier nötig"
	)
	var top: float = 0.0
	for t: DefsStaff.TaskDef in defs.staff.tasks:
		top = maxf(top, t.bonus)
	c.ok(
		"daten",
		"G16 größter Zuweisungs-Zuschlag +%.0f %%" % (top * 100.0),
		top <= BONUS_MAX,
		top,
		"<= +20 % (Optimierung, nie Pflicht)"
	)
	check_events(c)


## Ereignis-Lauf: der gemessene Verlust der Störungen des Gegenwinds ([BalanceIncidents]) an einem
## laufenden Werk, ohne Personal 5–15 %, mit passendem Personal höchstens 3 %.
static func check_events(c: BalanceChecks) -> void:
	var defs: Defs = c.defs
	if not defs.incidents.enabled:
		return
	var bare: int = 0
	var covered: int = 0
	var first: BalanceIncidents.Result = null
	var roles: Array[String] = []
	roles.assign(COVER_ROLES)
	for seed_v: int in BalanceIncidents.SEEDS:
		var r0: BalanceIncidents.Result = BalanceIncidents.run(defs, seed_v, [])
		var r1: BalanceIncidents.Result = BalanceIncidents.run(defs, seed_v, roles)
		bare += r0.loss_pm
		covered += r1.loss_pm
		if first == null:
			first = r0
		print(
			(
				"SIM INFO %-18s G16 Seed %d: ohne Personal %.1f %% (%d), mit Personal %.1f %% (%d, %d verh.)"
				% [
					"events",
					seed_v,
					r0.loss_pm / 10.0,
					r0.started,
					r1.loss_pm / 10.0,
					r1.started,
					r1.prevented
				]
			)
		)
	var n: int = BalanceIncidents.SEEDS.size()
	bare = FactoryNodes.idiv(bare, n)
	covered = FactoryNodes.idiv(covered, n)
	var shape: String = "%d Teile, Größenfaktor %.2f" % [first.parts, first.scale_pm / 1000.0]
	c.ok(
		"events",
		"G16 Ereignis-Lauf ohne Personal %.1f %% Verlust (%s)" % [bare / 10.0, shape],
		bare >= BASE_MIN_PM and bare <= BASE_MAX_PM,
		float(bare),
		"5–15 %"
	)
	c.ok(
		"events",
		"G16 Ereignis-Lauf mit Personal %.1f %% Verlust" % (covered / 10.0),
		covered <= COVERED_MAX_PM,
		float(covered),
		"<= 3 %"
	)
