class_name IncidentFire
extends RefCounted
## Waldbrand (M6 Teil 2): was ein Brand im Radius verbrennt. Rein ganzzahlig im Radius (cm), keine
## Zufallsaufrufe: ein Brand vernichtet jede Sekunde alle Hand-Polter, deren Mitte im Radius
## liegt. Reine Logik.


## Verbrennt im Radius des Brandes [param n]; gibt die Zahl der Polter dieser Sekunde zurück und
## führt die Zähler des Brandes nach.
static func burn(state: GameState, n: IncidentState.Incident) -> int:
	var piles: int = 0
	var r2: int = n.r_cm * n.r_cm
	var hp: Array = state.progress.piles.hand_piles
	for i: int in range(hp.size() - 1, -1, -1):
		var e: Array = hp[i]
		var dx: int = (e[1] as int) - n.x_cm
		var dz: int = (e[2] as int) - n.z_cm
		if dx * dx + dz * dz <= r2:
			hp.remove_at(i)
			piles += 1
	n.burned_piles += piles
	return piles
