class_name FrontThrottle
extends RefCounted
## Sichtbare Rodungsfront hinter der Statistik (Fix Fällen): Solange Fäller (Hand- und
## Maschinenstufe) arbeiten, rückt sie höchstens mit deren Leistung vor, der Rest wartet als
## stehender Baum ([FellTiming.Throttle]). Ohne Crews, bei Sprung, Ende oder in den Massenstufen
## (Feuer, Ketten – dort fällt kein Einzelner) folgt sie der Statistik sofort.

## false: Front folgt immer der Statistik (Tests der Fall-Welle, Debug).
var enabled: bool = true
## Zuletzt gerechnete Rang-Rate (Bäume/s) der Front: Crew-Leistung geteilt durch Ringanteil.
var rank_rate: float = 0.0
var _throttle: FellTiming.Throttle = FellTiming.Throttle.new()
var _at: float = 0.0


## Sichtbarer Stand (Rang in Weltbäumen) zur Statistik [param f_sim] bei Weltrate [param rate],
## Rodungsradius [param rho]; die Uhr ist die Zeit der Crews.
func front(crews: CrewView, f_sim: float, rate: float, rho: float, jumped: bool) -> float:
	var clock: float = crews._time
	var dt: float = clampf(clock - _at, 0.0, 1.0)
	_at = clock
	var mass: bool = CrewPlan.band_for(CrewPlan.front_speed(rate, rho)) >= CrewPlan.Band.FIRE
	var cap: float = CrewPending.capacity(crews)
	if not enabled or jumped or mass or not (cap > 0.0) or crews.sites.is_empty():
		return _throttle.snap(f_sim)
	var share: float = FellTiming.arc_share(
		crews.sites.size(), CrewPlan.SITE_SPACING, CrewPending.ZONE_R, rho
	)
	rank_rate = cap / share
	var def: DefsFelling.FellingDef = crews.pending.felling
	var lag_s: float = def.max_lag_s if def != null else FellTiming.MAX_LAG_S
	var view_fwd: Vector3 = crews.pending.view_fwd
	return _throttle.step(f_sim, dt, rank_rate, lag_s, not watched(crews, view_fwd))


## true, wenn der Spieler eine Einsatzstelle sieht (nah und im Sichtkegel): Dort darf die Front
## nie still nachspringen, die Bäume warten auf ihre Fäller.
static func watched(crews: CrewView, view_fwd: Vector3) -> bool:
	for site: Vector2 in crews.sites:
		var p: Vector3 = crews._local(site.x, 0.0, site.y)
		if FellTiming.seen(
			crews._cam, view_fwd, p, FellTiming.SEEN_RANGE_M + CrewPlan.CLAIM_RADIUS
		):
			return true
	return false
