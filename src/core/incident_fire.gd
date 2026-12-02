class_name IncidentFire
extends RefCounted
## Waldbrand (M6 Teil 2): was ein Brand im Radius verbrennt. Rein ganzzahlig im Radius (cm), keine
## Zufallsaufrufe: ein Brand vernichtet jede Sekunde alle Hand-Polter und Plantagen-Lose, deren
## Mitte im Radius liegt. Reine Logik.

## Ein Los zählt, wenn seine Chunk-Mitte nicht weiter als Radius plus dieser Anteil der Chunk-Kante
## vom Brand liegt (der Brand erfasst den Rand des Chunks).
const CHUNK_REACH: float = 0.35


## Verbrennt im Radius des Brandes [param n]; gibt (Polter, Bäume) dieser Sekunde zurück und
## führt die Zähler des Brandes nach.
static func burn(state: GameState, n: IncidentState.Incident) -> Vector2i:
	var piles: int = 0
	var trees: int = 0
	var r2: int = n.r_cm * n.r_cm
	var hp: Array = state.progress.piles.hand_piles
	for i: int in range(hp.size() - 1, -1, -1):
		var e: Array = hp[i]
		var dx: int = (e[1] as int) - n.x_cm
		var dz: int = (e[2] as int) - n.z_cm
		if dx * dx + dz * dz <= r2:
			hp.remove_at(i)
			piles += 1
	var plant: Plantation = state.progress.plantation
	var reach: int = n.r_cm + roundi(ForestCells.CHUNK_SIZE * 100.0 * CHUNK_REACH)
	var lots: Array = plant.lots
	for i: int in range(lots.size() - 1, -1, -1):
		var lot: Array = lots[i]
		if (lot[0] as int) == Plantation.AGG_CX:
			continue
		var c: Vector2 = IncidentTarget.chunk_center(Vector2i(lot[0] as int, lot[1] as int))
		var dx: int = roundi(c.x * 100.0) - n.x_cm
		var dz: int = roundi(c.y * 100.0) - n.z_cm
		if dx * dx + dz * dz <= reach * reach:
			trees += Plantation.bits_count(str(lot[4]))
			lots.remove_at(i)
	if trees > 0:
		plant.invalidate_stock()
	n.burned_piles += piles
	n.burned_trees += trees
	return Vector2i(piles, trees)
