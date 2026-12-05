class_name FrontThrottle
extends RefCounted
## Sichtbare Rodungsfront hinter der Statistik (Fix Fällen): Solange Fäller (Hand- und
## Maschinenstufe) arbeiten, rückt sie höchstens mit deren Leistung vor, der Rest wartet als
## stehender Baum ([FellTiming.Throttle]). Ohne Crews, bei Sprung, Ende oder in den Massenstufen
## (Feuer, Ketten – dort fällt kein Einzelner) folgt sie der Statistik sofort.

## false: Front folgt immer der Statistik (Tests der Fall-Welle, Debug).
var enabled: bool = true
var _throttle: FellTiming.Throttle = FellTiming.Throttle.new()
var _at: float = 0.0


## Sichtbarer Stand (Rang in Weltbäumen) zur Statistik [param f_sim] bei Weltrate [param rate],
## Rodungsradius [param rho] und Uhr [param clock] (s).
func front(
	crews: CrewView, f_sim: float, rate: float, rho: float, jumped: bool, clock: float
) -> float:
	var dt: float = clampf(clock - _at, 0.0, 1.0)
	_at = clock
	var mass: bool = CrewPlan.band_for(CrewPlan.front_speed(rate, rho)) >= CrewPlan.Band.FIRE
	var cap: float = CrewPending.capacity(crews)
	if not enabled or jumped or mass or not (cap > 0.0) or crews.sites.is_empty():
		return _throttle.snap(f_sim)
	var def: DefsFelling.FellingDef = crews.pending.felling
	var lag_s: float = def.max_lag_s if def != null else FellTiming.MAX_LAG_S
	return _throttle.step(f_sim, dt, cap, lag_s)
