class_name BalanceIntake
extends IntakeSink
## Ersatz der Annahmen für den Simulator (M5.9 Paket D): Der Simulator rechnet das Werk
## analytisch ([BalanceFactory3], Bedarfsrechner und Planungsrechner) statt mit der Item-Simulation.
## Diese Klasse nimmt die Lieferung der Abholer über denselben Weg an wie [FactoryWorks] live
## ([method HaulSim.settle] ruft [method offer]): ein Puffer in Weltstämmen (Annahmen mal 200 Lose
## mal 12 Stämme) mit dem Wert der Stämme in Statistik-Bäumen; das Werk verbraucht den Puffer mit
## seiner Los-Kapazität ([method drain]), die Annahme füllt sich auch ohne laufendes Werk (offline)
## bis zur Grenze, der Rest geht an den Händler.

## Pufferkapazität in Weltstämmen (0 = noch keine Annahme).
var cap_stems: float = 0.0
## Füllstand in Weltstämmen und sein Wert in Statistik-Bäumen.
var level: float = 0.0
var value: float = 0.0
## true, sobald das Werk steht (vorher kein Zulauf, alles geht an den Händler).
var on: bool = false


func active() -> bool:
	return on and cap_stems > 0.0


func offer(stems: float, val: float) -> float:
	if not stems > 0.0:
		return 0.0
	var take: float = minf(stems, maxf(cap_stems - level, 0.0))
	if take <= 0.0:
		return 0.0
	var f: float = take / stems
	level += take
	value += val * f
	return f


## Das Werk verbraucht bis zu [param stems_per_s] · [param dt] Stämme aus dem Puffer; gibt den
## Wert (Statistik-Bäume) der verbrauchten Stämme zurück.
func drain(stems_per_s: float, dt: float) -> float:
	if level <= 1e-9 or not stems_per_s > 0.0:
		return 0.0
	var c: float = minf(level, stems_per_s * dt)
	var v: float = value * c / level
	level -= c
	value = maxf(value - v, 0.0)
	if level <= 1e-9:
		level = 0.0
		value = 0.0
	return v


## Füllstand 0 … 1.
func fill() -> float:
	return level / cap_stems if cap_stems > 0.0 else 0.0
