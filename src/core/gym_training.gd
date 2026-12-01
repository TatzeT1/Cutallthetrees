class_name GymTraining
extends RefCounted
## Gym-Training für Anzeige und Prüfung (M5.10 Teil B4, `docs/FORTSCHRITT.md` 3.3). Reine Logik
## ohne Nodes; die Spielregeln selbst stehen in [Character] (`tick`, `set_gym`).
##
## Eine Übung läuft in Sätzen à [constant SET_S] s, solange der Spieler am Gerät bleibt und SP hat.
## Je Takt gibt das Gerät XP nach `balance.json` (`gym[].xp` je Sekunde, mal Fitnessuhr, Personal
## Trainer und ab der Plateau-Stufe nur halb) und kostet SP, die ihrerseits Ausdauer-XP bringen
## (`xp.per_sp`, ohne Plateau). [method xp_gain] rechnet dieselbe Formel wie der Core für eine
## Dauer, damit Tests und Anzeige nicht von ihm abweichen.

## Länge eines Satzes (s).
const SET_S: float = 30.0


## Nummer des Satzes (ab 1) nach [param elapsed] Sekunden am Gerät.
static func set_number(elapsed: float) -> int:
	return int(floorf(maxf(elapsed, 0.0) / SET_S)) + 1


## Sekunden im laufenden Satz (0 … [constant SET_S]).
static func set_elapsed(elapsed: float) -> float:
	return fmod(maxf(elapsed, 0.0), SET_S)


## Fortschritt im laufenden Satz 0…1.
static func set_fraction(elapsed: float) -> float:
	return set_elapsed(elapsed) / SET_S


## Wert, für den das Gerät die meiste XP gibt ([constant DefsProgress.STAT_STR] …); bei
## Gleichstand der erste.
static func main_stat(g: DefsProgress.GymDef) -> int:
	var best: int = 0
	for i: int in DefsProgress.STAT_COUNT:
		if g.xp[i] > g.xp[best]:
			best = i
	return best


## XP je Wert für [param seconds] am Gerät [param g] aus dem Stand [param p] (Takt für Takt wie
## [method Character.tick], also mit dem Plateau je Takt).
static func xp_gain(
	defs: Defs, g: DefsProgress.GymDef, p: PlayerState, m: Character.Mods, seconds: float
) -> PackedFloat64Array:
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var dt: float = 1.0 / Character.TICKS_PER_S
	var xp: PackedFloat64Array = p.xp.duplicate()
	var ticks: int = roundi(seconds * Character.TICKS_PER_S)
	var sp: int = Character.sp_milli(defs, p, m)
	var cost: int = maxi(int(roundf(g.sp_s * dt * Character.MILLI)), 1)
	for _t: int in ticks:
		if sp <= 0:
			break
		var used: int = mini(cost, sp)
		sp -= used
		xp[DefsProgress.STAT_STA] += (
			cd.xp_per_sp * used / Character.MILLI * maxf(m.f(DefsProgress.FX_XP_MULT), 0.0)
		)
		for i: int in DefsProgress.STAT_COUNT:
			var a: float = g.xp[i] * dt * maxf(m.f(DefsProgress.FX_XP_MULT), 0.0)
			a *= maxf(m.f(DefsProgress.FX_GYM_XP_MULT), 0.0)
			if Character.level_of(cd, xp[i]) >= cd.gym_plateau_level:
				a *= cd.gym_plateau_mult
			xp[i] += a
	var out: PackedFloat64Array = PackedFloat64Array()
	for i: int in DefsProgress.STAT_COUNT:
		out.append(xp[i] - p.xp[i])
	return out


## Fortschritt der XP-Leiste für [param stat]: Anteil an der Strecke zur nächsten Stufe (0…1;
## an der Obergrenze 1).
static func level_fraction(defs: Defs, p: PlayerState, stat: int, m: Character.Mods) -> float:
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var lv: int = Character.level_of(cd, p.xp[stat])
	if lv >= Character.cap(defs, m):
		return 1.0
	var lo: float = Character.xp_for_level(cd, lv)
	var hi: float = Character.xp_for_level(cd, lv + 1)
	return clampf((p.xp[stat] - lo) / maxf(hi - lo, 1e-9), 0.0, 1.0)
