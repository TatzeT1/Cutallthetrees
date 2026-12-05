class_name FellTiming
extends RefCounted
## Fäll-Zeiten und Drossel der sichtbaren Rodungsfront (Fix Fällen, 2026-12-05). Reine Logik.
##
## Grundsatz: **Jeder sichtbare Baum braucht einen Fäller am Stamm.** Jede Art hat eine harte
## Mindestzeit je Baum ([method min_work], Daten in `balance.json` `felling`); Upgrades erhöhen
## nur die Zahl fälliger Bäume in der Statistik, nie das Tempo einer Figur. Die sichtbare Front
## ([class Throttle]) folgt der Statistik höchstens mit der **Leistung der Crews** (Summe von
## 1 / Zeit je Baum); was darüber fällig ist, wartet als stehender Baum in der Warteschlange
## ([CrewFellQueue]). Die Statistik (Zähler, Wirtschaft) bleibt unberührt.

## Standard-Mindestzeiten (s Arbeit am Baum), falls die Daten keine liefern.
const DEFAULT_MIN_WORK_S: Dictionary[int, float] = {
	CrewPlan.Kind.TERMITE: 80.0,
	CrewPlan.Kind.WOODPECKER: 60.0,
	CrewPlan.Kind.SQUIRREL: 50.0,
	CrewPlan.Kind.BEAVER: 40.0,
	CrewPlan.Kind.LABORER: 30.0,
	CrewPlan.Kind.SAWYER: 12.0,
	CrewPlan.Kind.BULLDOZER: 25.0,
	CrewPlan.Kind.HARVESTER: 40.0,
	CrewPlan.Kind.CHAIN: 45.0,
}
## Kleinster Anteil des Frontrings, den die Crews abdecken (schützt vor Division durch ~0).
const MIN_ARC_SHARE: float = 0.02
## Zuschlag (s) für den Weg zum nächsten Baum und Höchstrückstand (s Crew-Arbeit).
const WALK_ALLOWANCE_S: float = 4.0
const MAX_LAG_S: float = 900.0
## Mindestrückstand (Weltbäume), bevor die Front nachspringt.
const MIN_LAG_TREES: float = 40.0
## Sichtweite (m) und halber Sichtkegel (rad), innerhalb derer der Spieler Bäume als „gesehen“
## erlebt: Dort wartet jeder Baum auf einen Fäller, nur außerhalb darf still verschwinden.
const SEEN_RANGE_M: float = 150.0
const SEEN_HALF_FOV: float = 1.2
## Näher als das (m) zählt alles als gesehen (Schulterblick).
const SEEN_NEAR_M: float = 8.0


## true, wenn ein Punkt [param p] (lokal) von der Kamera bei [param cam] mit Blickrichtung
## [param fwd] gesehen wird: nah, oder innerhalb von [param max_dist] und des Sichtkegels.
static func seen(
	cam: Vector3,
	fwd: Vector3,
	p: Vector3,
	max_dist: float = SEEN_RANGE_M,
	half_fov: float = SEEN_HALF_FOV
) -> bool:
	var d: Vector2 = Vector2(p.x - cam.x, p.z - cam.z)
	var dist: float = d.length()
	if dist <= SEEN_NEAR_M:
		return true
	if dist > max_dist:
		return false
	var f: Vector2 = Vector2(fwd.x, fwd.z)
	if f.length_squared() < 1e-8:
		return true
	return absf(f.angle_to(d)) <= half_fov


## Schlüssel der Art in den Daten (kleingeschriebener Name).
static func kind_key(kind: CrewPlan.Kind) -> String:
	return str(CrewPlan.Kind.keys()[int(kind)]).to_lower()


## Schlüssel aller Arten, die Bäume fällen und eine Mindestzeit haben.
static func claiming_keys() -> PackedStringArray:
	var out: PackedStringArray = []
	for k: int in DEFAULT_MIN_WORK_S.keys():
		out.append(kind_key(k as CrewPlan.Kind))
	return out


static func default_min_work(kind: CrewPlan.Kind) -> float:
	return DEFAULT_MIN_WORK_S.get(int(kind), 30.0)


## Mindestzeit (s) der Arbeit am Baum für [param kind] mit den Daten [param def] (null = Standard).
static func min_work(kind: CrewPlan.Kind, def: DefsFelling.FellingDef = null) -> float:
	return def.min_work(kind) if def != null else default_min_work(kind)


## Zeit (s), die eine Figur der Art [param kind] je Baum insgesamt braucht (Weg, Einrichten,
## Arbeit, Fallen sehen, Verschnaufen).
static func seconds_per_tree(
	kind: CrewPlan.Kind, def: DefsFelling.FellingDef = null, walk_s: float = -1.0
) -> float:
	var p: CrewTask.Params = CrewTask.params_for(kind, min_work(kind, def))
	var walk: float = (
		walk_s if walk_s >= 0.0 else (def.walk_allowance_s if def != null else WALK_ALLOWANCE_S)
	)
	return walk + p.setup_s + float(p.min_cycles) * p.cycle_s + CrewTask.FELL_S + p.rest_s


## Anteil des Frontrings (Radius [param rho] m), den [param sites] Einsatzstellen im Abstand
## [param spacing] m mit Sichtkreis [param zone_r] m abdecken. Die Rang-Front muss um 1 / Anteil
## schneller vorrücken, damit an den Stellen so viele Bäume fällig werden, wie die Crews fällen.
static func arc_share(sites: int, spacing: float, zone_r: float, rho: float) -> float:
	if sites <= 0 or not (rho > 0.0) or is_inf(rho):
		return 1.0
	var arc: float = float(sites - 1) * spacing + 2.0 * zone_r
	return clampf(arc / (TAU * rho), MIN_ARC_SHARE, 1.0)


## Leistung (Bäume/s) der Einheiten [param kinds] (Art je Einheit; Arten ohne Fällen zählen nicht).
static func capacity(kinds: Array[int], def: DefsFelling.FellingDef = null) -> float:
	var total: float = 0.0
	for k: int in kinds:
		if not DEFAULT_MIN_WORK_S.has(k):
			continue
		total += 1.0 / seconds_per_tree(k as CrewPlan.Kind, def)
	return total


## Sichtbare Front: folgt dem Stand der Statistik [param target] höchstens mit der Leistung.
class Throttle:
	extends RefCounted
	## Sichtbarer Stand (Rang in Weltbäumen); NAN = noch nicht gesetzt.
	var shown: float = NAN
	## Zähler (Tests, Diagnose): Sprünge wegen Höchstrückstand.
	var skipped: int = 0

	## Setzt den Stand sofort (Laden, Sprung, Crews weg).
	func snap(target: float) -> float:
		shown = target
		return shown

	## Schritt um [param dt] s: [param target] = Stand der Statistik, [param cap] = Leistung der
	## Crews (Bäume/s), [param max_lag_s] = Höchstrückstand in Sekunden Crew-Arbeit.
	## Gibt den neuen sichtbaren Stand zurück (nie über [param target], nie rückwärts).
	## [param allow_skip]: false, solange der Spieler die Front sieht (dann nie nachspringen).
	func step(
		target: float, dt: float, cap: float, max_lag_s: float = MAX_LAG_S, allow_skip: bool = true
	) -> float:
		if is_nan(shown) or target < shown or is_inf(target):
			return snap(target)
		var gap: float = target - shown
		if gap <= 0.0:
			return shown
		var adv: float = maxf(cap, 0.0) * maxf(dt, 0.0)
		shown = minf(shown + adv, target)
		var limit: float = maxf(maxf(cap, 0.0) * max_lag_s, MIN_LAG_TREES)
		if allow_skip and target - shown > limit:
			shown = target - limit
			skipped += 1
		return shown

	## Rückstand (Weltbäume) hinter der Statistik.
	func lag(target: float) -> float:
		return maxf(target - shown, 0.0) if not is_nan(shown) else 0.0
