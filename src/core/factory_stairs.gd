class_name FactoryStairs
extends RefCounted
## Etagentreppe (`stairs_tall`, M5.11 Teil 3): zwei gegenläufige Läufe auf 4 × 4 m, zusammen
## 5 m Höhe. Maße im Modellrahmen (Front = −z, Ursprung Mitte der Grundfläche, Fuß unten);
## [FactoryFloors] baut daraus die begehbaren Flächen, [FactoryStairsMesh] das Modell.
## Lauf links (x −2 … 0) steigt von der Front (z −2) nach hinten bis zum Podest, Lauf rechts
## (x 0 … 2) zurück nach vorn und endet bündig mit der nächsten Ebene (5 m).

## Höhe eines Laufs (m): halbe Etage.
const FLIGHT_RISE: float = 2.5
## Lauf von z = RUN_START (vorn) bis RUN_END (Podest-Kante); der Rest bis z = 2 ist Podest.
const RUN_START: float = -2.0
const RUN_END: float = 1.6
## Stufen je Lauf.
const STEPS: int = 12


## Steigung des Laufs je Meter.
static func slope() -> float:
	return FLIGHT_RISE / (RUN_END - RUN_START)
