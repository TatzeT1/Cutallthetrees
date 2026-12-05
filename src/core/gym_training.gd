class_name GymTraining
extends RefCounted
## Gym-Training für Anzeige und Prüfung (Minigames, User-Wunsch 2026-12-05; vorher M5.10 Teil B4,
## `docs/FORTSCHRITT.md` 3.3). Reine Logik ohne Nodes.
##
## Warte-Training gibt es nicht mehr: XP kommt nur aus Runden eines Minigames
## ([GymTimingGame], [GymTargetsGame]). Eine Runde liefert eine Liste von Treffer-Güten
## ([constant GRADE_MISS] … [constant GRADE_PERFECT]); daraus entsteht die Wertung 0…1
## ([method rating]), daraus der Faktor ([method factor]) und die XP ([method round_gain]):
## Gerät-xp (je s) × `gym_game.round_xp_s` × Faktor, mal Fitnessuhr, Personal Trainer und ab der
## Plateau-Stufe nur halb. Dazu kommt Ausdauer-XP für die „Anstrengung“ des Geräts (`sp_s`, wie
## früher je verbrauchtem SP, ohne Plateau). Keine SP-Kosten, keine Abklingzeit. Der Core wendet das
## Ergebnis über den Befehl `gym_result` an ([method Character.gym_result]).

## Güte eines Versuchs: daneben, Treffer, Treffer in der Mitte.
const GRADE_MISS: int = 0
const GRADE_HIT: int = 1
const GRADE_PERFECT: int = 2
## Längste Treffer-Liste (Textlänge der Befehlsargumente, `GameCommand.MAX_TEXT`).
const MAX_GRADES: int = 64


## Wertung 0…1 aus der Treffer-Liste [param grades]: Punkte je Güte (`gym_game.points`) geteilt
## durch [param target] (Zahl der Punkte-Versuche, die eine volle Runde hätte), begrenzt auf 0…1.
## Unbekannte Werte zählen als Fehlschlag.
static func rating(gg: GymGameDef, grades: PackedInt32Array, target: float) -> float:
	var sum: float = 0.0
	for gr: int in grades:
		match gr:
			GRADE_PERFECT:
				sum += gg.pts_perfect
			GRADE_HIT:
				sum += gg.pts_hit
			_:
				sum += gg.pts_miss
	return clampf(sum / maxf(target, 1.0), 0.0, 1.0)


## Faktor der Runde-XP aus der Wertung: linear von `min` (Wertung 0) über `mid` (Wertung
## [constant GymGameDef.MID_RATING]) bis `max` (Wertung 1). Nie 0.
static func factor(gg: GymGameDef, rate: float) -> float:
	var r: float = clampf(rate, 0.0, 1.0)
	var mid: float = GymGameDef.MID_RATING
	if r <= mid:
		return lerpf(gg.factor_min, gg.factor_mid, r / mid)
	return lerpf(gg.factor_mid, gg.factor_max, (r - mid) / (1.0 - mid))


## Stempel-Stufe 0 (schwächste) … [constant GymGameDef.TIER_COUNT] − 1 zur Wertung.
static func tier(gg: GymGameDef, rate: float) -> int:
	var t: int = 0
	for edge: float in gg.tiers:
		if rate >= edge:
			t += 1
	return t


## Treffer-Liste als Text für den Befehl (Befehlsargumente sind nur Zahlen und Text): eine Ziffer
## je Versuch („2“ perfekt, „1“ Treffer, „0“ daneben), höchstens [constant MAX_GRADES].
static func encode(grades: PackedInt32Array) -> String:
	var out: String = ""
	for gr: int in grades:
		if out.length() >= MAX_GRADES:
			break
		out += str(clampi(gr, GRADE_MISS, GRADE_PERFECT))
	return out


## Gegenstück zu [method encode]; jedes andere Zeichen wird ein Fehlschlag, die Länge ist auf
## [constant MAX_GRADES] begrenzt.
static func decode(text: String) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for i: int in mini(text.length(), MAX_GRADES):
		var c: String = text[i]
		out.append(int(c) if c == "1" or c == "2" else GRADE_MISS)
	return out


## Wertung einer Treffer-Liste für Gerät [param g]: Punkte geteilt durch die Zahl der Versuche einer
## vollen Runde ([method target_of]).
static func rating_for(gg: GymGameDef, g: DefsProgress.GymDef, grades: PackedInt32Array) -> float:
	return rating(gg, grades, target_of(gg, g, grades.size()))


## Versuche einer vollen Runde: beim Timing-Klick die Wiederholungen (`reps`), beim Zielspiel alle
## Einträge der Liste ([param tries]: erschienene Ziele und Fehlklicks).
static func target_of(gg: GymGameDef, g: DefsProgress.GymDef, tries: int) -> float:
	match g.game:
		GymGameDef.GAME_TARGETS:
			return maxf(float(tries), 1.0)
		GymGameDef.GAME_RHYTHM:
			return float(GymRhythmGame.note_count(gg))
		GymGameDef.GAME_HOLD:
			return float(GymHoldGame.tick_count(gg))
		GymGameDef.GAME_COMBO:
			return float(gg.c_reps)
		GymGameDef.GAME_CIRCLE:
			return float(GymCircleGame.tick_count(gg))
	return float(gg.t_reps)


## Wert, für den das Gerät die meiste XP gibt ([constant DefsProgress.STAT_STR] …); bei
## Gleichstand der erste.
static func main_stat(g: DefsProgress.GymDef) -> int:
	var best: int = 0
	for i: int in DefsProgress.STAT_COUNT:
		if g.xp[i] > g.xp[best]:
			best = i
	return best


## XP je Wert für eine Runde am Gerät [param g] mit Wertung [param rate] aus dem Stand [param p]
## (Plateau nach Stufe vor der Runde). Das ist genau, was der Core gutschreibt.
static func round_gain(
	defs: Defs,
	g: DefsProgress.GymDef,
	p: PlayerState,
	m: Character.Mods,
	rate: float,
	with_effort: bool = true
) -> PackedFloat64Array:
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var gg: GymGameDef = defs.progress.gym_game
	var secs: float = gg.round_xp_s * factor(gg, rate)
	var xp_mult: float = maxf(m.f(DefsProgress.FX_XP_MULT), 0.0)
	var out: PackedFloat64Array = PackedFloat64Array()
	for i: int in DefsProgress.STAT_COUNT:
		var a: float = g.xp[i] * secs * xp_mult
		a *= maxf(m.f(DefsProgress.FX_GYM_XP_MULT), 0.0)
		if Character.level_of(cd, p.xp[i]) >= cd.gym_plateau_level:
			a *= cd.gym_plateau_mult
		out.append(a)
	# Anstrengung des Geräts zählt als Ausdauer-XP (wie früher je verbrauchtem SP), ohne Plateau.
	if with_effort:
		out[DefsProgress.STAT_STA] += cd.xp_per_sp * g.sp_s * secs * xp_mult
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
