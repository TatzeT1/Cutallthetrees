class_name FactoryPlanContext
extends RefCounted
## Rahmen der Rechnung von [FactoryPlan] (M5.9 Teil 1, Paket C).

## Gelieferte Weltstämme je Sekunde (D aus FK 6.2); Lose/s = D / lot_stems.
var intake_stems_s: float = 0.0
## Freigeschaltete Knoten-IDs des Pfads "Fabrik"; [member all_unlocked] schaltet alles frei.
var unlocked: PackedStringArray = []
var all_unlocked: bool = true
## Lkw-Routen je Verladestation (Teil-ID).
var routes: Dictionary[int, FactoryLogistics.Route] = {}
## Optional: schon gebautes Netz zu [param map].
var net: FactoryNet = null
## Nur für Tests der reinen Logistik: Strom ignorieren (φ = 1).
var ignore_power: bool = false


func is_unlocked(id: String) -> bool:
	return id == "" or all_unlocked or unlocked.has(id)


## Zahl der Diesel-Aggregate mit Volllast aus den freigeschalteten Lieferverträgen.
func diesel_aggregates(f: DefsFactory3.Factory3Def) -> int:
	var n: int = 0
	for i: int in f.diesel_contracts.size():
		if is_unlocked("diesel_%d" % (i + 1)):
			n = f.diesel_contracts[i]
	return n
