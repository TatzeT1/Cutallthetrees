class_name BodyReadout
extends RefCounted
## Anzeigewerte des Körpers für das HUD (M5.10 Teil B3): Ausdauer, Charakter-Stufe, Titel und
## was Sprint und Tragen gerade kosten. Reine Logik, liest nur den Spielstand.

## Ausdauer (SP) und Maximum.
var sp: float = 0.0
var sp_max: float = 1.0
## Charakter-Stufe ([method Character.overall]) und Name-Key des Titels (Konzernstufe).
var level: int = 1
var title_key: String = ""
var exhausted: bool = false
## Kosten (SP/s) von Sprint bzw. Tragen jetzt (0 = fällt nicht an) und ihre Summe.
var sprint_cost: float = 0.0
var carry_cost: float = 0.0
## Stämme auf der Trage.
var carried: int = 0


## Wert-Anteil der Ausdauer 0..1.
func fraction() -> float:
	return clampf(sp / maxf(sp_max, 0.001), 0.0, 1.0)


## SP/s, die der Körper gerade verbraucht (Sprint und Tragen).
func drain() -> float:
	return sprint_cost + carry_cost


## Wenig Ausdauer (für die Warnfarbe und den Rand-Effekt).
func is_low(defs: Defs) -> bool:
	return exhausted or fraction() <= defs.progress.character.exhausted_until


## Stärke des Erschöpfungs-Rands 0..1: voll bei Erschöpfung, sonst ab 35 % Ausdauer ansteigend.
func vignette() -> float:
	if exhausted:
		return 1.0
	return clampf((0.35 - fraction()) / 0.35, 0.0, 1.0) * 0.6


## Werte für [param p]; [param sprinting] = Sprint-Taste gehalten und in Bewegung.
static func of(defs: Defs, state: GameState, p: PlayerState, sprinting: bool) -> BodyReadout:
	var r: BodyReadout = BodyReadout.new()
	if p == null or not defs.progress.enabled:
		return r
	var m: Character.Mods = Character.mods(defs, state, p)
	var cd: DefsProgress.CharacterDef = defs.progress.character
	r.sp = Character.sp(defs, p, m)
	r.sp_max = Character.sp_max(defs, p, m)
	r.level = Character.overall(defs, p, m)
	r.title_key = Company.name_key(defs, Company.rank(defs, state))
	r.exhausted = p.exhausted
	r.carried = p.logs.size()
	if p.vehicle == "":
		if sprinting and Character.can_sprint(p):
			r.sprint_cost = Character.sprint_cost(defs, p, m)
		if not p.logs.is_empty():
			var per: float = cd.cart_sp_s if m.cart else cd.carry_sp_s
			r.carry_cost = per * p.logs.size() * maxf(m.f(DefsProgress.FX_CARRY_COST_MULT), 0.0)
	return r
