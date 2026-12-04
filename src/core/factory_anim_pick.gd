class_name FactoryAnimPick
extends RefCounted
## Auswahl der laufenden Maschinen, die in der Welt ihre Betriebsanimation zeigen (Paket K3,
## Ursache F6: „Sägewerk steht still, obwohl es läuft“). Reine Logik. Nur „Maschine läuft“ wird
## gezeigt: Status [constant FactorySim.ST_RUN] oder [constant FactorySim.ST_THROTTLED] (auch der
## Handbetrieb läuft mit halber Kraft). Alles andere (Annahme leer, Ausgabe voll, kein Strom) steht
## still. Höchstens [constant MAX_ANIM] Teile, die nächsten zuerst, nicht weiter als
## [constant RANGE_M].

const MAX_ANIM: int = 6
const RANGE_M: float = 50.0
## Tempo bei Drosselung ohne Angabe der Auslastung (Handbetrieb).
const HAND_SPEED: float = 0.5
const MIN_SPEED: float = 0.2


## true, wenn die Maschine im Zustand [param stat] arbeitet (laufend oder gedrosselt).
static func is_running(stat: int) -> bool:
	return stat == FactorySim.ST_RUN or stat == FactorySim.ST_THROTTLED


## Tempo der Animation: 1,0 bei voller Leistung, sonst Auslastung [param ph] / 1024 (nie unter
## [constant MIN_SPEED]); ohne Angabe ([param ph] < 0) bei Drosselung [constant HAND_SPEED].
static func speed(stat: int, ph: int = -1) -> float:
	if stat == FactorySim.ST_RUN:
		return 1.0
	if stat != FactorySim.ST_THROTTLED:
		return 0.0
	if ph < 0:
		return HAND_SPEED
	return clampf(float(ph) / 1024.0, MIN_SPEED, 1.0)


## true, wenn die Handkraft die Maschine antreibt (nicht das Stromnetz): bei Handbetrieb
## gilt die Maschine als „läuft“ – ihre Leuchte ist grün, nicht blau ([param net_ph]: Auslastung
## des Netzes, [param hand]: Handkraft, beide 1024 = volle Leistung).
static func by_hand(hand: int, net_ph: int) -> bool:
	return hand > 0 and hand >= net_ph


## Indizes der Kandidaten, die animiert werden: laufend, höchstens [param range_m] entfernt
## ([param dists]), höchstens [param max_n], die nächsten zuerst. [param animatable] (0/1) sagt, ob
## das Modell eine Betriebsanimation hat.
static func pick(
	stats: PackedInt32Array,
	dists: PackedFloat32Array,
	animatable: PackedByteArray,
	max_n: int = MAX_ANIM,
	range_m: float = RANGE_M
) -> PackedInt32Array:
	var cands: Array[int] = []
	for i: int in stats.size():
		if animatable[i] == 1 and is_running(stats[i]) and dists[i] <= range_m:
			cands.append(i)
	cands.sort_custom(func(a: int, b: int) -> bool: return dists[a] < dists[b])
	var out: PackedInt32Array = PackedInt32Array()
	for i: int in mini(cands.size(), max_n):
		out.append(cands[i])
	return out
