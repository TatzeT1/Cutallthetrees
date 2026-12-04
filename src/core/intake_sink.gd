class_name IntakeSink
extends RefCounted
## Abnehmer der Abholer-Lieferung (M5.9 Paket D, `docs/FORTSCHRITT.md` 6.1 Punkt 4,
## `docs/HOLZWIRTSCHAFT.md` 4.3): Die Annahmen des Werks nehmen Stämme anteilig zum freien
## Platz, [method HaulSim.settle] bucht nur den Rest als Rohholz beim Händler. Die Basisklasse
## nimmt nichts an; [FactoryWorks] (live) und der Ersatz des Simulators überschreiben sie.


## true, wenn es überhaupt Annahmen gibt (sonst bucht [HaulSim] exakt wie vor dem Werk).
func active() -> bool:
	return false


## Liefert [param stems] Weltstämme mit dem Wert [param value] (Statistik-Bäume) an die
## Annahmen; gibt den angenommenen Anteil 0 … 1 zurück (der Rest geht an den Händler).
func offer(_stems: float, _value: float) -> float:
	return 0.0


## Wie [method offer], aber nur an die Annahme [param id] (HR-Tafel: ausdrücklich zugeteilte
## Abholer); gibt den angenommenen Anteil 0 … 1 zurück.
func offer_to(_id: int, _stems: float, _value: float) -> float:
	return 0.0
