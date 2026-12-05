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
## Zuschlag (s) für den Weg zum nächsten Baum und Höchstrückstand (s Crew-Arbeit).
const WALK_ALLOWANCE_S: float = 4.0
const MAX_LAG_S: float = 900.0
## Mindestrückstand (Weltbäume), bevor die Front nachspringt.
const MIN_LAG_TREES: float = 40.0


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
	func step(target: float, dt: float, cap: float, max_lag_s: float = MAX_LAG_S) -> float:
		if is_nan(shown) or target < shown or is_inf(target):
			return snap(target)
		var gap: float = target - shown
		if gap <= 0.0:
			return shown
		var adv: float = maxf(cap, 0.0) * maxf(dt, 0.0)
		shown = minf(shown + adv, target)
		var limit: float = maxf(maxf(cap, 0.0) * max_lag_s, MIN_LAG_TREES)
		if target - shown > limit:
			shown = target - limit
			skipped += 1
		return shown

	## Rückstand (Weltbäume) hinter der Statistik.
	func lag(target: float) -> float:
		return maxf(target - shown, 0.0) if not is_nan(shown) else 0.0
